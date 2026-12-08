#!/usr/bin/env bash
# RED (spec 006, case 22/24 multibyte): reply_text_check judges characters, not
# bytes. Valid UTF-8 whose continuation bytes fall in 0x80-0x9F (É C3 89,
# Ç C3 87, À C3 80, Ā C4 80) is `ok`; U+0085 (C2 85) stays `refused`. Same
# verdicts under LC_ALL=C and C.utf8.

_rtcm_run() { # LOCALE TEXT
    LC_ALL="$1" reply_text_check "$2" 2>&1
}
_rtcm_rows() { # per locale: name<TAB>verdict via $1 (a verdict-producing command)
    local loc
    for loc in C C.utf8; do
        printf '%s\tecole\t%s\n' "$loc" "$(_rtcm_run "$loc" $'\xc3\x89cole')"
        printf '%s\tca_va\t%s\n' "$loc" "$(_rtcm_run "$loc" $'\xc3\x87a va')"
        printf '%s\ta_demain\t%s\n' "$loc" "$(_rtcm_run "$loc" $'\xc3\x80 demain')"
        printf '%s\tc4_80\t%s\n' "$loc" "$(_rtcm_run "$loc" $'x \xc4\x80 y')"
        printf '%s\tu0085\t%s\n' "$loc" "$(_rtcm_run "$loc" $'ab\xc2\x85cd')"
    done
}

expected() {
    local loc
    for loc in C C.utf8; do
        printf '%s\tecole\tok\n%s\tca_va\tok\n%s\ta_demain\tok\n%s\tc4_80\tok\n%s\tu0085\trefused\n' \
            "$loc" "$loc" "$loc" "$loc" "$loc"
    done
}
actual() { _rtcm_rows; }
