#!/usr/bin/env bash
# RED (inline reply box, case 3): Alt+R on an idle, marked row switches the query line into reply mode
# (colon-form change-prompt as the last action) and writes the state file; no outcome line yet.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    local fp; fp=$(pane_fingerprint <"$repo_root/tests/fixtures/claude-idle-prompt.txt")
    rm_exp 'disable-search+clear-query+change-prompt:Reply to myproj> ' 0 present
    printf 'pane=%%1\nfp=%s\nprompt=[Reply to myproj> ]\nquery=[ga]\n' "$fp"
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_summary
    rm_state
}
