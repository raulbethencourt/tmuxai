#!/usr/bin/env bash
# RED test: under a non-UTF-8 locale (LC_ALL=C) the ellipsis is three cells.
# At every width from 1 to 40 the visible width must still equal the
# requested width exactly, and the row must be the glyph, a space and the
# project (last path component, no git here) fitted with elide_end into the
# remaining room (so with a three-character "..." ellipsis); the session name
# never appears.
#
# 2026-11 (owner-approved edit, sidebar row format change): the project label
# replaces the session name as the elided text; the old "label dropped when it
# cannot fit, row identical to the empty-path row" check no longer applies
# because the project is now the main label and an empty path simply has none.

_pln_esc=$(printf '\033')
_pln_strip() { printf '%s' "$1" | sed "s/${_pln_esc}\[[0-9;]*m//g"; }
_pln_path='/nonexistent-tmuxai-test-root/project-name-long'

_pln_disp() { # WIDTH PATH
    printf '%%60\tworking\tclaude\tab\t1:agent\t1\ttitle\t%s\n' "$2" \
        | LC_ALL=C render_display "$1" | awk -F'\t' '{print $2}'
}

expected() {
    local w
    for w in $(seq 1 40); do printf 'width_%s\tok\n' "$w"; done
}

actual() {
    unset NO_COLOR
    export LC_ALL=C
    local w d ds ok glyph room full want
    glyph=$(_tmuxai_status_glyph_plain working)
    for w in $(seq 1 40); do
        d=$(_pln_disp "$w" "$_pln_path")
        ds=$(_pln_strip "$d")
        ok=ok
        [ "${#ds}" -eq "$w" ] || ok="bad-visible-width-${#ds}"
        room=$((w - 2))
        [ "$room" -lt 0 ] && room=0
        full="$glyph $(elide_end "project-name-long" "$room")"
        printf -v want '%-*s' "$w" "${full:0:w}"
        [ "$ds" = "$want" ] || ok="$ok;bad-row(got:[$ds] want:[$want])"
        printf 'width_%s\t%s\n' "$w" "$ok"
    done
}
