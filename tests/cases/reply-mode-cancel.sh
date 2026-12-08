#!/usr/bin/env bash
# RED (inline reply box, case 13): Esc and Ctrl-C in reply mode cancel the reply: one cancel line, nothing sent,
# leave actions restore the query, state file gone; the popup stays open (no abort). A following Enter in
# normal mode is accept.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    local k
    for k in esc ctrl-c; do
        echo "== $k"
        rm_exp "$(rm_leave ga)" 0 none "$RM_CANCEL"
        echo '[accept]'
    done
}

actual() {
    local k
    for k in esc ctrl-c; do
        rm_setup || return 1
        rm_start ga
        rm_clear_calls
        rm_key "$k" 'typed text' "$RM_REPLY"
        echo "== $k"
        rm_summary
        rm_key enter ga "$RM_NORMAL"
        rm_stdout
    done
}
