#!/usr/bin/env bash
# RED (spec 006, case 21b): strip_status_glyph (titles on stdin) removes one
# leading non-ASCII UTF-8 character plus a space, whatever the locale, and
# leaves an ASCII-led title unchanged.

_ssg_run() { # LOCALE TITLE
    printf '%s\n' "$2" | LC_ALL="$1" strip_status_glyph 2>&1
}

expected() {
    local loc
    for loc in C C.utf8; do
        printf '%s\tbraille\t%s\n' "$loc" 'Fix the bug'
        printf '%s\tstar\t%s\n' "$loc" 'Claude Code'
        printf '%s\ttwo_glyphs_only_first\t%s\n' "$loc" '⠂ Fix'
        printf '%s\tascii_unchanged\t%s\n' "$loc" 'Fix the bug'
        printf '%s\tascii_with_inner_glyph\t%s\n' "$loc" 'a ⠂ b'
    done
}
actual() {
    local loc
    for loc in C C.utf8; do
        printf '%s\tbraille\t%s\n' "$loc" "$(_ssg_run "$loc" '⠂ Fix the bug')"
        printf '%s\tstar\t%s\n' "$loc" "$(_ssg_run "$loc" '✳ Claude Code')"
        printf '%s\ttwo_glyphs_only_first\t%s\n' "$loc" "$(_ssg_run "$loc" '⠂ ⠂ Fix')"
        printf '%s\tascii_unchanged\t%s\n' "$loc" "$(_ssg_run "$loc" 'Fix the bug')"
        printf '%s\tascii_with_inner_glyph\t%s\n' "$loc" "$(_ssg_run "$loc" 'a ⠂ b')"
    done
}
