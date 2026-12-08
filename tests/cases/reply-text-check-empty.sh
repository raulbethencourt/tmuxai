#!/usr/bin/env bash
# RED (spec 006, case 23): reply_text_check prints `empty` for an empty or
# whitespace-only (spaces) text.

_rtc_rows() { # NAME TEXT ... -> NAME<TAB>verdict
    while [ "$#" -ge 2 ]; do
        printf '%s\t%s\n' "$1" "$(reply_text_check "$2" 2>&1)"
        shift 2
    done
}

expected() {
    printf '%s\tempty\n' empty one_space many_spaces
}
actual() {
    _rtc_rows \
        empty '' \
        one_space ' ' \
        many_spaces '     '
}
