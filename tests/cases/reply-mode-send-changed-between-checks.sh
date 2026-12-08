#!/usr/bin/env bash
# RED (inline reply box, case 10): the screen changes between the two confirm-time checks (capture call 3):
# the second check catches it; nothing sent.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    rm_exp "$(rm_leave ga)" 0 none 'refused: myproj changed since the last refresh; nothing sent'
}

actual() {
    local a="$repo_root/tests/fixtures/claude-idle-prompt.txt" b="$repo_root/tests/fixtures/claude-idle-prompt-agents-footer.txt"
    rm_setup || return 1
    rm_start ga
    rm_capture_n 2 "$a"
    rm_capture_n 3 "$b"
    rm_clear_calls
    rm_send hello
    rm_summary
}
