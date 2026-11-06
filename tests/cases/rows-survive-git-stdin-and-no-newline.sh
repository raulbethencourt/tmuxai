#!/usr/bin/env bash
# RED test: order_rows and render_display emit every input row.
#
#   1. Stdin theft: both functions read rows on stdin and run git per row path.
#      A repository whose .git/config sets include.path=/dev/stdin makes git
#      consume the remaining rows, so every row after the hostile pane used to
#      vanish. Rows are (good, hostile, good, good); each function alone, and
#      piped order_rows | render_display, must emit all four.
#   2. Last row: an input whose final row has no trailing newline must not lose
#      that row (order_rows dropped it: 6 in, 5 out).
#
# Real throwaway repositories with isolated git config, removed on exit even on
# failure. Observed only through the pane_ref column of the functions' output.

_rs_mkrepo() { # DIR BRANCH
    mkdir -p -- "$1"
    git init -q -b "$2" -- "$1" >/dev/null 2>&1
    git -C "$1" -c user.name=t -c user.email=t@example.invalid \
        commit -q --allow-empty -m init >/dev/null 2>&1
}

# _rs_row REF PATH — one eight-field inventory row, newline terminated.
_rs_row() {
    printf '%s\tworking\tclaude\ts\t1:a\t1\ttitle\t%s\n' "$1" "$2"
}

# _rs_refs — pane_ref column of stdin, sorted, space separated.
_rs_refs() { cut -f1 | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }

expected() {
    printf 'order_rows_alone\t%s\n' '%1 %2 %3 %4'
    printf 'render_display_alone\t%s\n' '%1 %2 %3 %4'
    printf 'piped\t%s\n' '%1 %2 %3 %4'
    printf 'order_rows_no_trailing_newline\t%s\n' '%1 %2 %3 %4 %5 %6'
    printf 'render_display_no_trailing_newline\t%s\n' '%1 %2 %3 %4 %5 %6'
}

actual() {
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    local tmp
    tmp=$(mktemp -d) || return 1
    # shellcheck disable=SC2064
    trap "rm -rf -- '$tmp'" EXIT

    local d
    for d in g1 g2 g3 g4 g5 g6; do _rs_mkrepo "$tmp/$d" "br-$d"; done
    _rs_mkrepo "$tmp/hostile" main
    printf '[include]\n\tpath = /dev/stdin\n' >>"$tmp/hostile/.git/config"

    local rows
    rows="$(_rs_row %1 "$tmp/g1")
$(_rs_row %2 "$tmp/hostile")
$(_rs_row %3 "$tmp/g2")
$(_rs_row %4 "$tmp/g3")"
    rows="$rows"$'\n'

    printf 'order_rows_alone\t%s\n' "$(printf '%s' "$rows" | order_rows | _rs_refs)"
    printf 'render_display_alone\t%s\n' "$(printf '%s' "$rows" | render_display 80 | _rs_refs)"
    printf 'piped\t%s\n' "$(printf '%s' "$rows" | order_rows | render_display 80 | _rs_refs)"

    local six
    six="$(_rs_row %1 "$tmp/g1")
$(_rs_row %2 "$tmp/g2")
$(_rs_row %3 "$tmp/g3")
$(_rs_row %4 "$tmp/g4")
$(_rs_row %5 "$tmp/g5")
$(_rs_row %6 "$tmp/g6")"
    six="${six%$'\n'}"
    # No trailing newline: printf '%s' of a $(...)-style value carries none.
    printf 'order_rows_no_trailing_newline\t%s\n' "$(printf '%s' "$six" | order_rows | _rs_refs)"
    printf 'render_display_no_trailing_newline\t%s\n' "$(printf '%s' "$six" | render_display 80 | _rs_refs)"

    rm -rf -- "$tmp"
    trap - EXIT
}
