#!/usr/bin/env bash
# RED (spec 006, case 22): reply_text_check prints `ok` for plain text,
# including an @ inside a word, a mid-text `;` and accented text.

_rtc_rows() { # NAME TEXT ... -> NAME<TAB>verdict
    while [ "$#" -ge 2 ]; do
        printf '%s\t%s\n' "$1" "$(reply_text_check "$2" 2>&1)"
        shift 2
    done
}

expected() {
    printf '%s\tok\n' hello at_inside_word semicolon_inside accented spaces_around
}
actual() {
    _rtc_rows \
        hello 'hello' \
        at_inside_word 'mail a@b.c' \
        semicolon_inside 'fix it; then test' \
        accented 'élève à Noël, ça va' \
        spaces_around '  hello  '
}
