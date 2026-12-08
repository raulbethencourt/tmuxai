#!/usr/bin/env bash
# RED (inline reply box, case 8): Enter in reply mode sends the typed text to the pane locked at Alt+R, not the
# row the guard has moved to; exactly one "submitted" line; the state file is gone; leave actions restore the query.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    rm_exp "$(rm_leave ga)" 2 none 'reply submitted to myproj'
    printf '[send-keys] [-t] [%%1] [-l] [--] [hello]\n[send-keys] [-t] [%%1] [Enter]\n'
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_mark %2
    rm_clear_calls
    rm_send hello
    rm_summary
    as_sent
}
