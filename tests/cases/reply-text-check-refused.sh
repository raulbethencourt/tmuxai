#!/usr/bin/env bash
# RED (spec 006, case 24): reply_text_check prints `refused` for control
# characters (real bytes, not backslash text), a risky first character, an @
# starting a later word, and a trailing backslash or semicolon.

_rtc_rows() { # NAME TEXT ... -> NAME<TAB>verdict
    while [ "$#" -ge 2 ]; do
        printf '%s\t%s\n' "$1" "$(reply_text_check "$2" 2>&1)"
        shift 2
    done
}

_rtc_names='esc tab newline del u0085 bare_slash bare_slash_spaces slash_then_later_at slash_trailing_semicolon slash_trailing_backslash first_bang spaces_then_bang first_hash first_question first_amp first_at later_word_at trailing_backslash trailing_semicolon trailing_semicolon_spaces'

expected() {
    local n
    for n in $_rtc_names; do printf '%s\trefused\n' "$n"; done
}
actual() {
    _rtc_rows \
        esc $'ab\ecd' \
        tab $'ab\tcd' \
        newline $'ab\ncd' \
        del $'ab\x7fcd' \
        u0085 $'ab\xc2\x85cd' \
        bare_slash '/' \
        bare_slash_spaces '  /  ' \
        slash_then_later_at '/compact see @file' \
        slash_trailing_semicolon '/foo;' \
        slash_trailing_backslash '/foo\' \
        first_bang '!ls' \
        spaces_then_bang "   !ls" \
        first_hash '#note' \
        first_question '?help' \
        first_amp '&go' \
        first_at '@file' \
        later_word_at 'see @file.txt' \
        trailing_backslash 'done\' \
        trailing_semicolon 'done;' \
        trailing_semicolon_spaces 'done;  '
}
