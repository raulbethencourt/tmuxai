#!/usr/bin/env bash
# Pins: claude_stop_bg_state (claude-plugin/hook-lib.sh) robustness.
#  1. A payload cut by the 400000-byte cap inside the background_tasks array
#     (closing bracket beyond the cap) must not read as `none` unless the
#     whole array was seen: no running subagent before the cut -> `absent`;
#     a complete running subagent before the cut -> `running`.
#  2. A caller running with `set -o pipefail` must get the same answer when a
#     large pretty-printed payload is decided early (the early awk exit must
#     not turn into a failed pipeline), with nothing on stderr.
# Payloads are valid JSON generated here (text passed via printf, never awk -v);
# temp dir removed on exit, even on failure. Each call is bounded by timeout 2.
_cr_row() { printf '%s\t%s\n' "$1" "$2"; }

# _cr_fill <bytes>: that many 'a' characters, no newline.
_cr_fill() { head -c "$1" /dev/zero | tr '\0' 'a'; }

_cr_sub='{"id": "a1", "type": "subagent", "status": "running", "description": "work"}'

# _cr_shell <id> <command-file-or-empty>: one shell entry; big command read from file.
_cr_shell_big() {
    printf '{"id": "%s", "type": "shell", "status": "running", "description": "big", "command": "' "$1"
    cat "$2"
    printf '"}'
}

# _cr_run <file> <pipefail:0|1>: prints answer, TIMEOUT(rc=..), and any stderr.
_cr_run() {
    local out rc errf="$_cr_dir/err.$$"
    out=$(timeout 2 bash -c '
        [ "$3" = 1 ] && set -o pipefail
        source "$1/claude-plugin/hook-lib.sh"
        claude_stop_bg_state <"$2"' _ "$repo_root" "$_cr_dir/$1.json" "$2" 2>"$errf")
    rc=$?
    if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
        printf 'TIMEOUT(rc=%s)' "$rc"
    else
        printf '%s' "$out"
    fi
    [ -s "$errf" ] && printf ' STDERR(%s)' "$(head -c 200 "$errf" | tr '\n' ' ')"
    rm -f "$errf"
}

_cr_build() {
    _cr_dir=$(mktemp -d) || return 1
    trap 'rm -rf "$_cr_dir"' EXIT
    _cr_fill 450000 >"$_cr_dir/fill450k"

    # 1a: huge shell entry crosses the cap; running subagent only after the cut.
    { printf '{"session_id": "x", "background_tasks": ['
      _cr_shell_big b1 "$_cr_dir/fill450k"
      printf ', %s], "stop_hook_active": false}' "$_cr_sub"; } >"$_cr_dir/cut_no_sub.json"

    # 1b: small shell entry, then huge one; no subagent anywhere, cut inside array.
    { printf '{"background_tasks": [{"id": "s0", "type": "shell", "status": "completed"}, '
      _cr_shell_big b1 "$_cr_dir/fill450k"
      printf ']}'; } >"$_cr_dir/cut_after_small.json"

    # 1c: complete running subagent before the cut, then the huge entry.
    { printf '{"background_tasks": [%s, ' "$_cr_sub"
      _cr_shell_big b1 "$_cr_dir/fill450k"
      printf ']}'; } >"$_cr_dir/cut_sub_first.json"

    # 2: pretty-printed, running subagent first, >64 KB of entries after it.
    {
        printf '{\n  "session_id": "x",\n  "background_tasks": [\n'
        printf '    {\n      "id": "a1",\n      "type": "subagent",\n      "status": "running",\n      "description": "work"\n    }'
        local i
        for i in $(seq 1 1500); do
            printf ',\n    {\n      "id": "s%s",\n      "type": "shell",\n      "status": "completed",\n      "description": "padding entry number %s"\n    }' "$i" "$i"
        done
        printf '\n  ],\n  "stop_hook_active": false\n}\n'
    } >"$_cr_dir/pretty_big.json"
}

expected() {
    _cr_row cut_inside_array_no_subagent_seen absent
    _cr_row cut_inside_array_after_small_entry absent
    _cr_row cut_inside_array_subagent_before_cut running
    _cr_row pipefail_pretty_large_early_running running
    _cr_row nopipefail_pretty_large_early_running running
}

actual() {
    [ -f "$repo_root/claude-plugin/hook-lib.sh" ] || return 0
    _cr_build
    _cr_row cut_inside_array_no_subagent_seen "$(_cr_run cut_no_sub 0)"
    _cr_row cut_inside_array_after_small_entry "$(_cr_run cut_after_small 0)"
    _cr_row cut_inside_array_subagent_before_cut "$(_cr_run cut_sub_first 0)"
    _cr_row pipefail_pretty_large_early_running "$(_cr_run pretty_big 1)"
    _cr_row nopipefail_pretty_large_early_running "$(_cr_run pretty_big 0)"
}
