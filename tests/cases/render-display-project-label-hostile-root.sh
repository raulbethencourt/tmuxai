#!/usr/bin/env bash
# RED test: the project label is derived from git's own reported repository
# root, which is not sanitised. A clean-looking path that is a symlink into a
# repository whose root directory name carries a newline, a tab and an ESC
# byte must still yield exactly one output line, two fields, the original
# pane_ref, no raw escape byte beyond this library's own styling (glyph and
# dim label), and an exact visible width.

_plh_esc=$(printf '\033')
_plh_strip() { printf '%s' "$1" | sed "s/${_plh_esc}\[[0-9;]*m//g"; }

expected() {
    printf 'line_count\t1\n'
    printf 'field_count\t2\n'
    printf 'pane_ref\t%%61\n'
    printf 'no_stray_escape\tyes\n'
    printf 'visible_width\t60\n'
}

actual() {
    unset NO_COLOR
    local tmp repo link out line1 field disp stray
    tmp=$(mktemp -d) || return 1
    trap "rm -rf -- '$tmp'" EXIT
    repo="$tmp/$(printf 'evil\n\tname%s[31mX' "$_plh_esc")"
    mkdir -p -- "$repo" && git init -q -- "$repo" >/dev/null 2>&1
    link="$tmp/clean-link"
    ln -s -- "$repo" "$link"

    out=$(printf '%%61\tworking\tclaude\talpha\t1:agent\t1\ttitle\t%s\n' "$link" | render_display 60)
    line1=$(printf '%s\n' "$out" | head -n 1)
    field=$(printf '%s' "$line1" | cut -f2)

    printf 'line_count\t%s\n' "$(printf '%s\n' "$out" | grep -c '')"
    printf 'field_count\t%s\n' "$(printf '%s' "$line1" | awk -F'\t' '{print NF}')"
    printf 'pane_ref\t%s\n' "$(printf '%s' "$line1" | cut -f1)"

    # After removing complete SGR sequences, no ESC byte may remain.
    disp=$(_plh_strip "$field")
    if printf '%s' "$disp" | grep -qF -- "$_plh_esc"; then stray=no; else stray=yes; fi
    printf 'no_stray_escape\t%s\n' "$stray"
    printf 'visible_width\t%s\n' "${#disp}"

    rm -rf -- "$tmp"
}
