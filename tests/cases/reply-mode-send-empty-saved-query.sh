#!/usr/bin/env bash
# RED (inline reply box, case 12): with an empty query saved at Alt+R, the leave actions still end in an empty
# change-query: (always emitted).
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    rm_exp 'clear-query+enable-search+change-prompt(󰀘  )+change-query:' 2 none 'reply submitted to myproj'
}

actual() {
    rm_setup || return 1
    rm_start ''
    rm_clear_calls
    rm_send hello
    rm_summary
}
