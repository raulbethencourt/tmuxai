#!/usr/bin/env bash
# RED (spec 006): reply_text_check fails closed on malformed UTF-8. A lone
# continuation byte (0x85, 0x80), a truncated lead (C3 at the end), an overlong
# encoding (C0 AF) and an invalid byte (FF) are `refused`, mid-text, under both
# LC_ALL=C and C.utf8. Control row: valid multibyte text stays `ok`.

_rtcb_run() { # LOCALE TEXT
    LC_ALL="$1" reply_text_check "$2" 2>&1
}
_rtcb_rows() {
    local loc
    for loc in C C.utf8; do
        printf '%s\tlone_85\t%s\n' "$loc" "$(_rtcb_run "$loc" $'ab\x85cd')"
        printf '%s\tlone_80\t%s\n' "$loc" "$(_rtcb_run "$loc" $'ab\x80cd')"
        printf '%s\ttruncated_c3\t%s\n' "$loc" "$(_rtcb_run "$loc" $'ab\xc3')"
        printf '%s\toverlong_c0af\t%s\n' "$loc" "$(_rtcb_run "$loc" $'ab\xc0\xafcd')"
        printf '%s\tbyte_ff\t%s\n' "$loc" "$(_rtcb_run "$loc" $'ab\xffcd')"
        printf '%s\tvalid_ca_va\t%s\n' "$loc" "$(_rtcb_run "$loc" $'\xc3\x87a va')"
    done
}

expected() {
    local loc
    for loc in C C.utf8; do
        printf '%s\tlone_85\trefused\n%s\tlone_80\trefused\n%s\ttruncated_c3\trefused\n%s\toverlong_c0af\trefused\n%s\tbyte_ff\trefused\n%s\tvalid_ca_va\tok\n' \
            "$loc" "$loc" "$loc" "$loc" "$loc" "$loc"
    done
}
actual() { _rtcb_rows; }
