#!/usr/bin/env bash
# RED test: row contract with the project label. Two tab-separated fields,
# pane_ref untouched, label dimmed (dim escape wraps the label, styling is
# closed, no severed escapes, exact visible width), NO_COLOR emits no
# escapes yet still shows the label, hostile path text (escape bytes) never
# reaches the output raw. Asserts properties, not exact escape bytes.
#
# 2026-11 (owner-approved edit, sidebar row format change): the project is now
# the row's MAIN label, so it is plain text, no longer wrapped by the dim
# escape (only the git branch is dimmed, covered by
# render-display-project-branch-row.sh); these paths are not in a git repo, so
# the only escapes left in the row are the glyph's. The session name is no
# longer displayed at all. Two-field shape, pane_ref, closed styling, severed
# escapes, exact widths, NO_COLOR and hostile-path checks are unchanged.

_plc_esc=$(printf '\033')
_plc_strip() { printf '%s' "$1" | sed "s/${_plc_esc}\[[0-9;]*m//g"; }
_plc_row() { printf '%%77\tworking\tclaude\tsessionxyz\t3:win\t2\ta title\t%s\n' "$1"; }
_plc_closed() {
    local codes code open=0
    codes=$(printf '%s' "$1" | grep -oE "${_plc_esc}\[[0-9;]*m")
    while IFS= read -r code; do
        [ -n "$code" ] || continue
        if [ "$code" = "${_plc_esc}[0m" ] || [ "$code" = "${_plc_esc}[m" ]; then open=0; else open=1; fi
    done <<<"$codes"
    [ "$open" -eq 0 ] && printf yes || printf no
}

expected() {
    printf 'line_count\t%s\n' 1
    printf 'field_count\t%s\n' 2
    printf 'pane_ref\t%s\n' '%77'
    printf 'label_visible\t%s\n' yes
    printf 'label_plain_not_dimmed\t%s\n' yes
    printf 'session_absent\t%s\n' yes
    printf 'styling_closed\t%s\n' yes
    printf 'no_severed_escape\t%s\n' yes
    printf 'visible_width\t%s\n' 50
    printf 'no_color_has_label\t%s\n' yes
    printf 'no_color_has_no_escape\t%s\n' yes
    printf 'no_color_visible_width\t%s\n' 50
    printf 'narrow_styling_closed\t%s\n' yes
    printf 'narrow_visible_width\t%s\n' 14
    printf 'hostile_path_no_raw_escape\t%s\n' yes
    printf 'title_window_pane_absent\t%s\n' yes
}

actual() {
    unset NO_COLOR
    local out line disp stripped w

    out=$(_plc_row "/nonexistent-tmuxai-test-root/lbl-project" | render_display 50)
    printf 'line_count\t%s\n' "$(printf '%s\n' "$out" | grep -c .)"
    line=$out
    printf 'field_count\t%s\n' "$(printf '%s' "$line" | awk -F'\t' '{print NF}')"
    printf 'pane_ref\t%s\n' "$(printf '%s' "$line" | awk -F'\t' '{print $1}')"
    disp=$(printf '%s' "$line" | awk -F'\t' '{print $2}')
    stripped=$(_plc_strip "$disp")
    case "$stripped" in *lbl-project*) printf 'label_visible\tyes\n' ;; *) printf 'label_visible\tno\n' ;; esac
    # Everything after the glyph's own styled prefix is the label text: it
    # must be plain (no escape byte) and must not be the session name.
    if [ "${disp#*"${_plc_esc}[0m"}" != "$disp" ] \
        && ! printf '%s' "${disp#*"${_plc_esc}[0m"}" | grep -qF "$_plc_esc"; then
        printf 'label_plain_not_dimmed\tyes\n'
    else
        printf 'label_plain_not_dimmed\tno\n'
    fi
    case "$stripped" in *sessionxyz*) printf 'session_absent\tno\n' ;; *) printf 'session_absent\tyes\n' ;; esac
    printf 'styling_closed\t%s\n' "$(_plc_closed "$disp")"
    if printf '%s' "$stripped" | grep -qF "$_plc_esc"; then printf 'no_severed_escape\tno\n'; else printf 'no_severed_escape\tyes\n'; fi
    printf 'visible_width\t%s\n' "${#stripped}"

    out=$(_plc_row "/nonexistent-tmuxai-test-root/lbl-project" | NO_COLOR=1 render_display 50)
    disp=$(printf '%s' "$out" | awk -F'\t' '{print $2}')
    case "$disp" in *lbl-project*) printf 'no_color_has_label\tyes\n' ;; *) printf 'no_color_has_label\tno\n' ;; esac
    if printf '%s' "$disp" | grep -qF "$_plc_esc"; then printf 'no_color_has_no_escape\tno\n'; else printf 'no_color_has_no_escape\tyes\n'; fi
    printf 'no_color_visible_width\t%s\n' "${#disp}"

    # Narrow width that cuts into the label: escapes must stay balanced.
    w=14
    out=$(_plc_row "/nonexistent-tmuxai-test-root/lbl-project" | render_display "$w")
    disp=$(printf '%s' "$out" | awk -F'\t' '{print $2}')
    printf 'narrow_styling_closed\t%s\n' "$(_plc_closed "$disp")"
    stripped=$(_plc_strip "$disp")
    printf 'narrow_visible_width\t%s\n' "${#stripped}"

    # Hostile path: embedded escape bytes must be neutralised, and the label
    # must still be shown (the hostile text is not echoed raw).
    out=$(_plc_row "/x/ev$(printf '\033[31m')il-proj" | render_display 50)
    disp=$(printf '%s' "$out" | awk -F'\t' '{print $2}')
    if printf '%s' "$disp" | grep -qF "${_plc_esc}[31m" || ! _plc_strip "$disp" | grep -q 'proj'; then
        printf 'hostile_path_no_raw_escape\tno\n'
    else
        printf 'hostile_path_no_raw_escape\tyes\n'
    fi

    disp=$(_plc_row "/nonexistent-tmuxai-test-root/lbl-project" | render_display 80 | awk -F'\t' '{print $2}')
    stripped=$(_plc_strip "$disp")
    case "$stripped" in *"a title"* | *"3:win"* | */nonexistent* ) printf 'title_window_pane_absent\tno\n' ;; *) printf 'title_window_pane_absent\tyes\n' ;; esac
}
