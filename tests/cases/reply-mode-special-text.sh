#!/usr/bin/env bash
# RED (inline reply box, case 19): a saved query full of fzf-action punctuation comes back verbatim (leading and
# trailing space kept) at the end of the leave actions; reply text with quotes, parens and $ reaches send-keys as
# one literal argument.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    printf 'query=[ a)b+c,:x ]\n'
    rm_exp "$(rm_leave ' a)b+c,:x ')" 2 none 'reply submitted to myproj'
    printf "[send-keys] [-t] [%%1] [-l] [--] [it's (fine) \$HOME]\n[send-keys] [-t] [%%1] [Enter]\n"
}

actual() {
    rm_setup || return 1
    rm_start ' a)b+c,:x '
    rm_state | grep '^query='
    rm_clear_calls
    rm_send "it's (fine) \$HOME"
    rm_summary
    as_sent
}
