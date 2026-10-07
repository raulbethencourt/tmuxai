#!/usr/bin/env bash
# Pins: claude_stop_bg_state (claude-plugin/hook-lib.sh) stays correct and
# finishes inside the hook's 2 s budget on large real-world payloads, is not
# fooled by "]" inside strings, and ignores structure after the array.
# Payloads are generated here (temp dir removed on exit, even on failure).
_cz_row() { printf '%s\t%s\n' "$1" "$2"; }

# _cz_rep <text> <bytes>: <text> repeated up to roughly <bytes> bytes. The text
# goes through ENVIRON, not awk -v, so backslash escapes are kept verbatim and
# the generated payloads stay valid JSON.
_cz_rep() { _cz_t="$1" _cz_n="$2" awk 'BEGIN { t = ENVIRON["_cz_t"]; n = ENVIRON["_cz_n"] + 0; while (length(s) < n) s = s t; printf "%s", s }'; }

_cz_brace='if [ -n \"${x}\" ]; then { echo \"{\\\"k\\\": {${y}}}\"; } fi } {{ '
_cz_sub='{"id": "a1", "type": "subagent", "status": "running", "description": "work"}'
_cz_sh_small='{"id": "b1", "type": "shell", "status": "running", "description": "sleep 1", "command": "sleep 1"}'

# _cz_payload <name> <prefix-before-array> <array-body>
_cz_payload() {
    printf '{"session_id": "x", "last_assistant_message": "%s", "background_tasks": [%s], "stop_hook_active": false}' \
        "$2" "$3" >"$_cz_dir/$1.json"
}

_cz_run() {
    local out rc
    out=$(timeout 2 bash -c 'source "$1/claude-plugin/hook-lib.sh"; claude_stop_bg_state <"$2"' _ "$repo_root" "$_cz_dir/$1.json" 2>&1)
    rc=$?
    if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then printf 'TIMEOUT(rc=%s)' "$rc"; else printf '%s' "$out"; fi
}

_cz_build() {
    _cz_dir=$(mktemp -d) || return 1
    trap 'rm -rf "$_cz_dir"' EXIT
    local big80 big50
    big80=$(_cz_rep "$_cz_brace" 80000)
    big50=$(_cz_rep "$_cz_brace" 50000)
    _cz_payload bigmsg_sub "$big80" "$_cz_sh_small, $_cz_sub"
    _cz_payload bigmsg_none "$big80" "$_cz_sh_small"
    _cz_payload bigshell_sub "x" "{\"id\": \"b2\", \"type\": \"shell\", \"status\": \"running\", \"description\": \"$big50\", \"command\": \"$big50\"}, $_cz_sub"
    _cz_payload bigshell_none "x" "{\"id\": \"b2\", \"type\": \"shell\", \"status\": \"running\", \"description\": \"$big50\", \"command\": \"$big50\"}"
    _cz_payload bracket_sub "x" '{"id": "b3", "type": "shell", "status": "running", "description": "[ -f x ] && a[0]=1", "command": "if [[ $a ]]; then echo ${arr[1]}; fi"}, '"$_cz_sub"
    printf '{"background_tasks": [], "other": {"type": "subagent", "status": "running"}}' >"$_cz_dir/after_empty.json"
    printf '{"background_tasks": [%s], "other": {"type": "subagent", "status": "running"}}' "$_cz_sh_small" >"$_cz_dir/after_shell.json"
}

expected() {
    _cz_row big_message_subagent running
    _cz_row big_message_none none
    _cz_row big_shell_then_subagent running
    _cz_row big_shell_none none
    _cz_row bracket_in_string_then_subagent running
    _cz_row structure_after_empty_array none
    _cz_row structure_after_shell_array none
}

actual() {
    [ -f "$repo_root/claude-plugin/hook-lib.sh" ] || return 0
    _cz_build
    _cz_row big_message_subagent "$(_cz_run bigmsg_sub)"
    _cz_row big_message_none "$(_cz_run bigmsg_none)"
    _cz_row big_shell_then_subagent "$(_cz_run bigshell_sub)"
    _cz_row big_shell_none "$(_cz_run bigshell_none)"
    _cz_row bracket_in_string_then_subagent "$(_cz_run bracket_sub)"
    _cz_row structure_after_empty_array "$(_cz_run after_empty)"
    _cz_row structure_after_shell_array "$(_cz_run after_shell)"
}
