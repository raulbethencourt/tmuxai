#!/usr/bin/env bash
# RED (inline reply box, case 20): if a newline ever reaches FZF_QUERY, the whole reply is refused with the
# existing "characters Claude would not take" line (LF becomes CR before the pipe); nothing sent.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    rm_exp "$(rm_leave ga)" 0 none 'refused: the reply has characters Claude would not take as plain text (control keys, a leading / ! # ? & @, an @mention, or a trailing \ or ;)'
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_clear_calls
    rm_send $'line1\nline2'
    rm_summary
}
