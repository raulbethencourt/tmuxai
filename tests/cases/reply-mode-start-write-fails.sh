#!/usr/bin/env bash
# RED (inline reply box, case 7; critic N4): when the state file cannot be written, Alt+R prints nothing and shows
# exactly one cancel line (reply-check showed none). chmod 500 does not stop root: skipped as root.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    if [ "$(id -u)" = 0 ]; then echo 'skipped (root)'; return; fi
    rm_exp '' 0 none "$RM_CANCEL"
}

actual() {
    if [ "$(id -u)" = 0 ]; then echo 'skipped (root)'; return; fi
    rm_setup || return 1
    # restore the mode before the sandbox EXIT trap removes the dir, on every exit path
    trap 'chmod 700 "$AS_SB/state" 2>/dev/null; rm -rf "$AS_SB"' EXIT
    as_capture "$repo_root/tests/fixtures/claude-idle-prompt.txt"
    rm_mark %1
    chmod 500 "$AS_SB/state"
    rm_fzf alt-r ga "$RM_NORMAL"
    rm_run start %1 "$(pane_fingerprint <"$repo_root/tests/fixtures/claude-idle-prompt.txt")" /dev/pts/9
    chmod 700 "$AS_SB/state"
    rm_summary
}
