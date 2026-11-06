#!/usr/bin/env bash
# RED test: width fitting of the project label (the row's main label). Glyph
# first, then the project, elided at its end with elide_end exactly as the
# session name used to be, down to nothing, the row truncated/padded to the
# exact width. Visible width is exact at every width. Path is a plain
# (non-git) dir name so no git lookup or branch is involved: project = last
# path component. The session name never appears.
#
# 2026-11 (owner-approved edit, sidebar row format change): the old assertions
# fitted the session name first and a dimmed label into the leftover room;
# now the project takes the session's place and its priority. The exact-width
# and end-elision checks are kept, re-expressed for the project label.

_plw_esc=$(printf '\033')
_plw_strip() { printf '%s' "$1" | sed "s/${_plw_esc}\[[0-9;]*m//g"; }
_plw_session='alpha'
_plw_label='project-name-long'
_plw_path="/nonexistent-tmuxai-test-root/$_plw_label"

_plw_row() { # PATH
    printf '%%60\tworking\tclaude\t%s\t1:agent\t1\ttitle\t%s\n' "$_plw_session" "$1"
}
_plw_disp() { # WIDTH PATH
    _plw_row "$2" | NO_COLOR='' render_display "$1" | awk -F'\t' '{print $2}'
}

expected() {
    local w
    printf 'wide_shows_full_project\tyes\n'
    printf 'mid_width_project_elided_at_end\tyes\n'
    for w in $(seq 1 45); do printf 'width_%s\tok\n' "$w"; done
}

actual() {
    unset NO_COLOR
    local w d ds ok want glyph room full

    glyph=$(_tmuxai_status_glyph_plain working)

    d=$(_plw_strip "$(_plw_disp 60 "$_plw_path")")
    case "$d" in "$glyph $_plw_label"*) printf 'wide_shows_full_project\tyes\n' ;; *) printf 'wide_shows_full_project\tno (%s)\n' "$d" ;; esac

    # width 12: 10 cells for the project, which needs 17 -> keeps the
    # leading characters and ends in the ellipsis.
    d=$(_plw_strip "$(_plw_disp 12 "$_plw_path")")
    d=$(printf '%s' "$d" | sed 's/[[:space:]]*$//')
    if [ "$d" = "$glyph project-n…" ]; then
        printf 'mid_width_project_elided_at_end\tyes\n'
    else
        printf 'mid_width_project_elided_at_end\tno (%s)\n' "$d"
    fi

    for w in $(seq 1 45); do
        d=$(_plw_disp "$w" "$_plw_path")
        ds=$(_plw_strip "$d")
        ok=ok
        [ "${#ds}" -eq "$w" ] || ok="bad-visible-width"
        # glyph, one separating space, then the project fitted into what is
        # left, elided at its end; the whole row cut/padded to the width.
        room=$((w - 2))
        [ "$room" -lt 0 ] && room=0
        full="$glyph $(elide_end "$_plw_label" "$room")"
        # pad by display cells (characters), not bytes: the glyph is multi-byte
        want="${full:0:w}"
        while [ "${#want}" -lt "$w" ]; do want="$want "; done
        [ "$ds" = "$want" ] || ok="bad-row(got:[$ds] want:[$want])"
        case "$ds" in *"$_plw_session"*) ok="bad-session-shown" ;; esac
        printf 'width_%s\t%s\n' "$w" "$ok"
    done
}
