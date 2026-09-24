#!/usr/bin/env bash
# tests/cases/filter-valid-rows-shape-check.sh — pins filter_valid_rows's own
# shape check (scripts/lib.sh): a raw line that does not carry exactly seven
# tab bytes is dropped, before any of its individual fields are even looked
# at. A NEW file, following this suite's own established rule that existing
# test files are immutable without the owner's sign-off — none was sought
# here, and none of the existing filter_valid_rows suites
# (tests/cases/drop-invalid-rows.sh, tests/cases/filter-valid-rows-hostile-
# titles.sh, tests/cases/filter-valid-rows-empty-field-shift.sh) constructs a
# row with the wrong tab count in the first place, so none of them exercises
# this check at all — they predate it and were never extended to cover it.
#
# Contract asserted here (scripts/lib.sh, filter_valid_rows's own comment):
# a raw candidate line whose tab count is not exactly seven is dropped
# outright — no output line at all for it — regardless of whether its
# individual fields would otherwise have been valid (present pane_ref,
# recognised agent, alive). This runs before, and independently of, the
# existing field-level checks drop-invalid-rows.sh already covers.
#
# Two malformed shapes below, both otherwise built from the same valid
# fields drop-invalid-rows.sh's own control row uses:
#   - row_extra_tab: one extra tab byte (an eight-tab, nine-field line) —
#     the shape a forged fragment padded past the real field count would
#     take, or simply a title that happens to contain a raw tab byte;
#   - row_missing_tab: one fewer tab byte (a six-tab, seven-field line) —
#     a field dropped entirely, the shape a truncated or corrupted line
#     would take.
# A third, well-formed row (seven tabs, otherwise identical in shape) is
# included in the same batch and must survive untouched, proving the check
# drops only the malformed lines and leaves every other row in the same
# input completely unaffected.
#
# PROVEN TO HAVE TEETH (code review, 2026-09-23): with filter_valid_rows's
# own shape-check line (`[ "$_tmuxai_tab_count" -eq 7 ] || continue`)
# temporarily removed, this case's own malformed-row assertions
# (extra_tab_dropped, missing_tab_dropped) were confirmed to FAIL — both
# malformed rows survived and were emitted, because every other field-level
# check they satisfy (non-empty pane_ref, recognised agent, dead="0") still
# passed. Restoring the check made this case pass again, and the full suite
# was re-run clean both times except for that expected failure. This is the
# same proof-of-teeth exercise the shape check's own original review
# performed on a throwaway copy — except this time, unlike then, a real test
# case in this suite actually failed when the check was removed.
#
# Reads no file and never invokes tmux, per
# specs/001-agent-status-popup/research.md R10.

# Well-formed control row: seven tabs, eight fields, otherwise valid. Must
# survive alongside the two malformed rows below.
_row_valid=$'%60\t0\tclaude\tsession-d\t1:agent\t1\ttask epsilon\t/home/user/work/epsilon'

# Malformed: one extra tab byte inside what would otherwise be the title
# field, producing nine fields / eight tabs. Every individual field-level
# check (non-empty pane_ref, recognised agent, dead="0") would otherwise
# pass — only the shape check can catch this. Must be dropped.
_row_extra_tab=$'%61\t0\tclaude\tsession-d\t1:agent\t1\ttask\tzeta\t/home/user/work/zeta'

# Malformed: the pane field is missing entirely, producing seven fields /
# six tabs. Every remaining field-level check would otherwise pass — only
# the shape check can catch this. Must be dropped.
_row_missing_tab=$'%62\t0\tclaude\tsession-d\t1:agent\ttask theta\t/home/user/work/theta'

expected() {
    printf 'valid_survives\t%s\n' 'yes'
    printf 'extra_tab_dropped\t%s\n' 'yes'
    printf 'missing_tab_dropped\t%s\n' 'yes'
    printf 'survivor_count\t%s\n' 1
}

actual() {
    local input result

    input=$(printf '%s\n' \
        "$_row_valid" "$_row_extra_tab" "$_row_missing_tab")
    result=$(printf '%s\n' "$input" | filter_valid_rows)

    if printf '%s\n' "$result" | grep -qF -- "$_row_valid"; then
        printf 'valid_survives\t%s\n' 'yes'
    else
        printf 'valid_survives\t%s\n' 'no'
    fi

    if printf '%s\n' "$result" | grep -qF '%61'; then
        printf 'extra_tab_dropped\t%s\n' 'no'
    else
        printf 'extra_tab_dropped\t%s\n' 'yes'
    fi

    if printf '%s\n' "$result" | grep -qF '%62'; then
        printf 'missing_tab_dropped\t%s\n' 'no'
    else
        printf 'missing_tab_dropped\t%s\n' 'yes'
    fi

    printf 'survivor_count\t%s\n' "$(printf '%s\n' "$result" | grep -c .)"
}
