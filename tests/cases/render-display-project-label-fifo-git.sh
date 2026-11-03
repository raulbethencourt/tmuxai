#!/usr/bin/env bash
# RED test (denial of service): the project label is resolved by running git
# with no time limit. A .git directory (objects/, refs/) whose HEAD is a named
# pipe, or a real repository whose .git/config is a named pipe, makes git block
# forever opening it, hanging render_display and the whole list. For the pane
# directory itself and for a directory nested below the poisoned one,
# render_display must return promptly, with exactly one line, two fields, the
# original pane_ref, exact visible width, and a label falling back to the
# directory's own last component.
#
# The invocation is bounded by an outer timeout (own process group, killed
# with its git child on expiry); a timeout is reported as a failure value.

_plf_esc=$(printf '\033')
_plf_strip() { printf '%s' "$1" | sed "s/${_plf_esc}\[[0-9;]*m//g"; }

expected() {
    local v
    for v in head_direct head_ancestor config_direct config_ancestor; do
        printf '%s\tlines=1 fields=2 ref=%%61 width=60 label=ok\n' "$v"
    done
    printf 'leftover_git\tnone\n'
}

# _plf_run TMP DIR — render one row for DIR under a 5 s bound; prints a summary.
_plf_run() {
    local tmp="$1" dir="$2" out rc line1 disp
    out=$(printf '%%61\tworking\tclaude\talpha\t1:agent\t1\ttitle\t%s\n' "$dir" |
        timeout -k 1 5 bash -c 'source "$1"; unset NO_COLOR; render_display 60' _ \
            "$repo_root/scripts/lib.sh" 2>/dev/null)
    rc=$?
    if [ "$rc" -ne 0 ]; then
        [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] && { printf 'timeout\n'; return; }
        printf 'exit_%s\n' "$rc"; return
    fi
    line1=$(printf '%s\n' "$out" | head -n 1)
    disp=$(_plf_strip "$(printf '%s' "$line1" | cut -f2)")
    local label=bad
    case "$disp" in *"$(basename -- "$dir")"*) label=ok ;; esac
    printf 'lines=%s fields=%s ref=%s width=%s label=%s\n' \
        "$(printf '%s\n' "$out" | grep -c '')" \
        "$(printf '%s' "$line1" | awk -F'\t' '{print NF}')" \
        "$(printf '%s' "$line1" | cut -f1)" "${#disp}" "$label"
}

actual() {
    local tmp
    tmp=$(mktemp -d) || return 1
    # shellcheck disable=SC2064
    trap "pkill -KILL -f -- \"$tmp\" 2>/dev/null; rm -rf -- '$tmp'" EXIT

    # Poisoned HEAD: bare-minimum repository skeleton with a FIFO HEAD.
    mkdir -p "$tmp/h/.git/objects" "$tmp/h/.git/refs" "$tmp/h/sub/leafdir"
    mkfifo "$tmp/h/.git/HEAD"
    # Poisoned config: a real repository whose .git/config is then a FIFO.
    mkdir -p "$tmp/c/sub/leafdir"
    git init -q -- "$tmp/c" >/dev/null 2>&1
    rm -f -- "$tmp/c/.git/config"
    mkfifo "$tmp/c/.git/config"

    printf 'head_direct\t%s\n' "$(_plf_run "$tmp" "$tmp/h")"
    printf 'head_ancestor\t%s\n' "$(_plf_run "$tmp" "$tmp/h/sub/leafdir")"
    printf 'config_direct\t%s\n' "$(_plf_run "$tmp" "$tmp/c")"
    printf 'config_ancestor\t%s\n' "$(_plf_run "$tmp" "$tmp/c/sub/leafdir")"

    # No blocked git child may outlive the test.
    pkill -KILL -f -- "$tmp" 2>/dev/null
    sleep 0.2
    if pgrep -f -- "$tmp" >/dev/null 2>&1; then
        printf 'leftover_git\tpresent\n'
    else
        printf 'leftover_git\tnone\n'
    fi
    rm -rf -- "$tmp"
    trap - EXIT
}
