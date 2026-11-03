#!/usr/bin/env bash
# RED test: width priority for the project label. Glyph first, session name
# elided exactly as today, label only gets the width left after the session
# and a separator, elided at its end, dropped when it cannot fit. Where the
# session alone fills the row (or leaves no room for separator + label) the
# output must be byte-identical to a row with no path (today's output).
# Visible width is exact at every width. Path is a plain (non-git) dir name
# so no git lookup is involved: label = last path component.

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
    printf 'wide_shows_full_label\tyes\n'
    printf 'mid_width_label_elided_at_end\tyes\n'
    for w in $(seq 1 45); do printf 'width_%s\tok\n' "$w"; done
}

actual() {
    unset NO_COLOR
    local w d b ds bs rest trimmed ok tail_

    d=$(_plw_strip "$(_plw_disp 60 "$_plw_path")")
    case "$d" in *" $_plw_label"*) printf 'wide_shows_full_label\tyes\n' ;; *) printf 'wide_shows_full_label\tno\n' ;; esac

    # width 20: "G alpha" + separator leaves < 17 cells; label must be a
    # proper prefix of itself ending in an ellipsis, not the full label.
    d=$(_plw_strip "$(_plw_disp 20 "$_plw_path")")
    tail_=$(printf '%s' "$d" | sed 's/[[:space:]]*$//; s/^.*alpha[[:space:]]*//')
    case "$tail_" in
        *…) [ "${tail_%…}" != "$_plw_label" ] && case "$_plw_label" in "${tail_%…}"*) [ -n "${tail_%…}" ] ;; *) false ;; esac \
            && printf 'mid_width_label_elided_at_end\tyes\n' || printf 'mid_width_label_elided_at_end\tno\n' ;;
        *) printf 'mid_width_label_elided_at_end\tno\n' ;;
    esac

    for w in $(seq 1 45); do
        d=$(_plw_disp "$w" "$_plw_path")
        b=$(_plw_disp "$w" "")
        ds=$(_plw_strip "$d")
        bs=$(_plw_strip "$b")
        ok=ok
        [ "${#ds}" -eq "$w" ] || ok="bad-visible-width"
        if [ "$w" -le $((2 + ${#_plw_session} + 1)) ]; then
            # session fills the row, or no room for separator + label
            [ "$d" = "$b" ] || ok="bad-not-identical-to-today"
        else
            bt=$(printf '%s' "$bs" | sed 's/[[:space:]]*$//')
            case "$ds" in
                "$bt"*) ;;
                *) ok="bad-session-prefix-changed" ;;
            esac
            rest="${ds#"$bt"}"
            trimmed=$(printf '%s' "$rest" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
            if [ -n "$trimmed" ]; then
                [ "${rest# }" != "$rest" ] || ok="bad-no-separator"
                if [ "$trimmed" != "$_plw_label" ]; then
                    case "$trimmed" in
                        *…) case "$_plw_label" in "${trimmed%…}"*) ;; *) ok="bad-label-not-end-elided" ;; esac ;;
                        *) ok="bad-label-truncated-without-ellipsis" ;;
                    esac
                fi
            fi
            # wide enough for the whole label: it must be shown in full
            if [ "$w" -ge $((2 + ${#_plw_session} + 1 + ${#_plw_label})) ] && [ "$trimmed" != "$_plw_label" ]; then
                ok="bad-label-missing-when-it-fits"
            fi
            # clearly roomy but label absent entirely: dropped wrongly
            if [ "$w" -ge $((2 + ${#_plw_session} + 1 + 3)) ] && [ -z "$trimmed" ]; then
                ok="bad-label-dropped-though-room"
            fi
        fi
        printf 'width_%s\t%s\n' "$w" "$ok"
    done
}
