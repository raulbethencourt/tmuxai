#!/usr/bin/env bash
# RED (spec 007): reply_text_check prints `ok` for a slash command with or without arguments.

_rtc_rows() { # NAME TEXT ... -> NAME<TAB>verdict
    while [ "$#" -ge 2 ]; do
        printf '%s\t%s\n' "$1" "$(reply_text_check "$2" 2>&1)"
        shift 2
    done
}

expected() {
    printf '%s\tok\n' compact model_args clear compact_words spaces_then_slash
}
actual() {
    _rtc_rows \
        compact '/compact' \
        model_args '/model sonnet' \
        clear '/clear' \
        compact_words '/compact keep the test notes' \
        spaces_then_slash '   /clear'
}
