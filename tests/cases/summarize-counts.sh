#!/usr/bin/env bash
# tests/cases/summarize-counts.sh — T031: `summarize_counts` against
# contracts/interfaces.md section 3 and data-model.md's "Sample Record" /
# cache file section (specs/002-popup-visual-redesign/tasks.md T031,
# specs/002-popup-visual-redesign/spec.md FR-014, User Story 5).
#
# Contract asserted here (not yet implemented, defined by this test):
#
#   summarize_counts
#     Reads zero or more eight-field rows on standard input — pane_ref,
#     state, agent, session, window, pane, title, path, the same shape
#     order_rows/render_row already produce (contracts/interfaces.md
#     section 3) — Agent Instance rows only. A Spacer Row (which would have
#     carried no state to count) could once reach this function when
#     group_rows still inserted one between Session Groups; group_rows is
#     removed with no replacement producer (specs/003-three-pane-layout/
#     tasks.md T049), so every row this function is ever handed today is an
#     Agent Instance row. Writes exactly one line,
#     `#counts\t<n_working>\t<n_waiting>`, to standard output: the count of
#     rows whose state field (column 2) is exactly "working", and the count
#     whose state field is exactly "waiting", respectively. Rows in the
#     "done" state are neither: they are excluded from both counts, not
#     folded into either one.
#
# What this test checks, deliberately as properties derived from the
# fixture's own row counts rather than a hand-copied literal pasted twice:
#   - a mix of all three states produces the correct working/waiting counts,
#     with done rows counted in neither;
#   - the classification is keyed on the state FIELD (column 2), never on
#     substring-matching a row's free-text title or path: this fixture
#     deliberately includes a row whose title or path contains the word of
#     a state other than its own (a working row titled with the word
#     "waiting", a waiting row whose path contains the word "working", a
#     done row whose title contains the word "waiting") — a careless
#     implementation that greps a state's name anywhere in the row, rather
#     than reading column 2 specifically, would miscount these. This is the
#     same class of bug this project has already been bitten by once
#     elsewhere: a signature matching prose instead of structure
#     (scripts/lib.sh's waiting_match design note, R9);
#   - a set of rows containing no agents in one particular state (all
#     working and done, zero waiting; separately, all done, zero working
#     and zero waiting) still produces a correct, present zero for that
#     state rather than a blank field or an error;
#   - empty input produces `#counts\t0\t0`, not a blank line, not an error,
#     and not a missing line.
#
# Rows are hand-built with neutral session names and placeholder titles and
# paths, no real project or client names. Invokes no tmux or fzf, per
# specs/001-agent-status-popup/research.md R10.

# Mixed-state fixture with decoy rows: each decoy's free-text title or path
# contains the literal word of a DIFFERENT state than its own state field,
# to catch a substring-match implementation rather than a field read.
_row_working_plain=$'%1\tworking\tclaude\talpha\t1:main\t1\tbuild the thing\t/work/alpha'
_row_working_decoy=$'%2\tworking\tclaude\talpha\t1:main\t2\tstill waiting on nothing\t/work/alpha'
_row_waiting_plain=$'%3\twaiting\tpi\tbravo\t1:main\t1\tconfirm the plan\t/work/bravo'
_row_waiting_decoy=$'%4\twaiting\tpi\tbravo\t1:main\t2\treview task\t/work/still-working-tree'
_row_done_plain=$'%5\tdone\topencode\tcharlie\t1:main\t1\tcleanup\t/work/charlie'
_row_done_decoy=$'%6\tdone\topencode\tcharlie\t1:main\t2\twaiting room mockup\t/work/charlie'

_mixed_input=$(printf '%s\n' \
    "$_row_working_plain" "$_row_working_decoy" \
    "$_row_waiting_plain" "$_row_waiting_decoy" \
    "$_row_done_plain" "$_row_done_decoy")
_mixed_expected_working=2
_mixed_expected_waiting=2

# No waiting agents at all (working and done only): waiting must still read
# as a present zero, not a blank or an error.
_row_only_working=$'%10\tworking\tclaude\tsolo\t1:main\t1\ttask a\t/work/solo'
_row_only_done=$'%11\tdone\tclaude\tsolo\t1:main\t2\ttask b\t/work/solo'
_no_waiting_input=$(printf '%s\n' "$_row_only_working" "$_row_only_done")
_no_waiting_expected_working=1
_no_waiting_expected_waiting=0

# All done, zero agents in either counted state.
_row_all_done_1=$'%20\tdone\tpi\tlonely\t1:main\t1\ttask x\t/work/lonely'
_row_all_done_2=$'%21\tdone\tpi\tlonely\t2:work\t1\ttask y\t/work/lonely'
_all_done_input=$(printf '%s\n' "$_row_all_done_1" "$_row_all_done_2")
_all_done_expected_working=0
_all_done_expected_waiting=0

expected() {
    printf 'mixed\t%s\n' \
        "$(printf '#counts\t%s\t%s' "$_mixed_expected_working" "$_mixed_expected_waiting")"
    printf 'no_waiting\t%s\n' \
        "$(printf '#counts\t%s\t%s' "$_no_waiting_expected_working" "$_no_waiting_expected_waiting")"
    printf 'all_done\t%s\n' \
        "$(printf '#counts\t%s\t%s' "$_all_done_expected_working" "$_all_done_expected_waiting")"
    printf 'empty\t%s\n' '#counts	0	0'
    printf 'mixed_line_count\t%s\n' 1
    printf 'empty_line_count\t%s\n' 1
}

actual() {
    local out

    out=$(printf '%s\n' "$_mixed_input" | summarize_counts)
    printf 'mixed\t%s\n' "$out"

    out=$(printf '%s\n' "$_no_waiting_input" | summarize_counts)
    printf 'no_waiting\t%s\n' "$out"

    out=$(printf '%s\n' "$_all_done_input" | summarize_counts)
    printf 'all_done\t%s\n' "$out"

    out=$(printf '' | summarize_counts)
    printf 'empty\t%s\n' "$out"

    # Exactly one line is written, regardless of how many input rows there
    # were, since the cache file's contract (contracts/interfaces.md
    # section 4) requires this to be the file's first line and nothing
    # more.
    out=$(printf '%s\n' "$_mixed_input" | summarize_counts)
    printf 'mixed_line_count\t%s\n' "$(printf '%s\n' "$out" | grep -c .)"

    out=$(printf '' | summarize_counts)
    printf 'empty_line_count\t%s\n' "$(printf '%s\n' "$out" | grep -c .)"
}
