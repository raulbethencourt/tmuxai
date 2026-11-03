#!/usr/bin/env bash
# RED test: under a non-UTF-8 locale (LC_ALL=C) the ellipsis is three cells.
# At every width from 1 to 40 the visible width must still equal the
# requested width exactly, and where the label cannot fit the output must be
# byte-identical to the same row with an empty path.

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
    local w d b ds ok
    for w in $(seq 1 40); do
        d=$(_pln_disp "$w" "$_pln_path")
        b=$(_pln_disp "$w" "")
        ds=$(_pln_strip "$d")
        ok=ok
        [ "${#ds}" -eq "$w" ] || ok="bad-visible-width-${#ds}"
        # session 'ab' + glyph prefix(2) + separator: label needs >= 3 cells
        # for an ellipsis in C locale, so up to 2+2+1+2 = 7 it cannot fit
        if [ "$w" -le 7 ] && [ "$d" != "$b" ]; then
            ok="$ok;bad-not-identical-to-empty-path"
        fi
        printf 'width_%s\t%s\n' "$w" "$ok"
    done
}
