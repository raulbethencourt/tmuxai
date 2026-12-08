#!/usr/bin/env bash
# RED (inline reply box, case 9): the screen differs at Enter from the one captured at Alt+R: nothing sent,
# one "changed since the last refresh" line, leave actions, state file gone.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    rm_exp "$(rm_leave ga)" 0 none 'refused: myproj changed since the last refresh; nothing sent'
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_capture_n 2 "$repo_root/tests/fixtures/claude-idle-prompt-agents-footer.txt"
    rm_clear_calls
    rm_send hello
    rm_summary
}
