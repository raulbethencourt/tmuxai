#!/usr/bin/env bash
# tests/cases/filter-valid-rows-empty-field-shift.sh — pins a confirmed
# data-corruption bug in filter_valid_rows, the function
# scripts/list-agents.sh actually calls to validate rows before display.
#
# Contract (see tests/cases/drop-invalid-rows.sh for the full field-order
# contract, copied from scripts/lib.sh's own comment above the function):
# filter_valid_rows reads one tab-separated candidate record per line on
# standard input, eight fields in order — pane_ref, dead, agent, session,
# window, pane, title, path — and, for every record that passes validation,
# writes that record to standard output with every field in its own
# position, unchanged.
#
# The bug: filter_valid_rows reads a row with
#   IFS=$'\t' read -r pane_ref dead agent session window pane title path
# Bash treats tab as "IFS whitespace" for splitting purposes regardless of
# what IFS is set to, so a run of consecutive tab separators collapses into
# one. Concretely, reproduced directly against `read` before ever touching
# filter_valid_rows:
#
#   $ IFS=$'\t' read -r a b c d e f g h <<< $'%1\t0\tclaude\tsess\t1:w\t1\t\t/home/user/path'
#   $ echo "g=[$g] h=[$h]"
#   g=[/home/user/path] h=[]
#
# The empty title field (g, position 7) is swallowed, the path
# (h, position 8) slides into title's slot, and path itself ends up empty.
# No error is reported. This is a real, user-visible bug: an agent pane
# with an empty title shows its filesystem path where a title should be,
# and loses its path entirely.
#
# Four rows below, all otherwise valid (present pane_ref, recognised agent,
# alive), so the only thing under test is whether fields survive in their
# correct positions — not whether validation itself works, which
# drop-invalid-rows.sh already covers:
#   - row_empty_title: title (field 7) is empty, path (field 8) follows it
#     non-empty — the case described in the bug report above.
#   - row_empty_mid: pane (field 6), a field in the middle of the row
#     rather than near the end, is empty.
#   - row_two_empty: window (field 5) AND title (field 7) are both empty —
#     two empty fields, where a collapsing split goes most wrong.
#   - row_no_empty: a control row with no empty fields at all, to prove any
#     fix does not break the ordinary case.
#
# Assertions extract individual fields positionally with awk -F'\t' and
# compare each to what that field should hold — not a whole-row string
# match, which could pass by coincidence here since a row whose fields have
# all shifted can still contain the same characters in the same order.
#
# Rows are hand-built inline, following drop-invalid-rows.sh's own pattern,
# using neutral synthetic session/path/title values, no real project or
# client names.
#
# Reads no file and never invokes tmux or fzf, per
# specs/001-agent-status-popup/research.md R10.

# Empty title (field 7), non-empty path (field 8) after it.
_row_empty_title=$'%50\t0\tclaude\tsession-c\t1:agent\t1\t\t/home/user/work/alpha'

# Empty field in the middle of the row: pane (field 6) is empty.
_row_empty_mid=$'%51\t0\tclaude\tsession-c\t1:agent\t\ttask-beta\t/home/user/work/beta'

# Two empty fields: window (field 5) and title (field 7).
_row_two_empty=$'%52\t0\tclaude\tsession-c\t\t2\t\t/home/user/work/gamma'

# Control row with no empty fields at all.
_row_no_empty=$'%53\t0\tclaude\tsession-c\t1:agent\t3\ttask-delta\t/home/user/work/delta'

expected() {
    printf 'survivor_count\t%s\n' 4

    printf 'empty_title_title\t%s\n' ''
    printf 'empty_title_path\t%s\n' '/home/user/work/alpha'

    printf 'empty_mid_pane\t%s\n' ''
    printf 'empty_mid_title\t%s\n' 'task-beta'
    printf 'empty_mid_path\t%s\n' '/home/user/work/beta'

    printf 'two_empty_window\t%s\n' ''
    printf 'two_empty_title\t%s\n' ''
    printf 'two_empty_path\t%s\n' '/home/user/work/gamma'

    printf 'no_empty_window\t%s\n' '1:agent'
    printf 'no_empty_pane\t%s\n' 3
    printf 'no_empty_title\t%s\n' 'task-delta'
    printf 'no_empty_path\t%s\n' '/home/user/work/delta'
}

actual() {
    local input result

    input=$(printf '%s\n' \
        "$_row_empty_title" "$_row_empty_mid" "$_row_two_empty" "$_row_no_empty")
    result=$(printf '%s\n' "$input" | filter_valid_rows)

    printf 'survivor_count\t%s\n' "$(printf '%s\n' "$result" | grep -c .)"

    printf 'empty_title_title\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%50" { print $7 }')"
    printf 'empty_title_path\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%50" { print $8 }')"

    printf 'empty_mid_pane\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%51" { print $6 }')"
    printf 'empty_mid_title\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%51" { print $7 }')"
    printf 'empty_mid_path\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%51" { print $8 }')"

    printf 'two_empty_window\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%52" { print $5 }')"
    printf 'two_empty_title\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%52" { print $7 }')"
    printf 'two_empty_path\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%52" { print $8 }')"

    printf 'no_empty_window\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%53" { print $5 }')"
    printf 'no_empty_pane\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%53" { print $6 }')"
    printf 'no_empty_title\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%53" { print $7 }')"
    printf 'no_empty_path\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%53" { print $8 }')"
}
