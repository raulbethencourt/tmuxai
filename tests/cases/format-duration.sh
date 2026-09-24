#!/usr/bin/env bash
# tests/cases/format-duration.sh — T012 (tasks.md, User Story 3): RED-phase
# test for `format_duration SECONDS`, which does not exist yet in
# scripts/lib.sh (contracts/interfaces.md section 3, R7). Written before the
# implementation (T015); expected to FAIL until that task lands.
#
# WORDING IS THIS TEST'S OWN TO FIX (contracts/interfaces.md section 3: "the
# exact wording and unit thresholds chosen are this test's own to fix, per
# ... any reasonable, testable scheme satisfies FR-008"). The scheme picked
# here, and asserted below:
#   - under a minute:            "<N>s"            e.g. "45s"
#   - a minute up to an hour:    "<M>m <SS>s"       minutes unpadded, seconds
#                                                    zero-padded to 2 digits,
#                                                    e.g. "1m 00s"
#   - an hour or more:           "<H>h <MM>m"       hours unpadded, minutes
#                                                    zero-padded to 2 digits,
#                                                    e.g. "2h 05m"
# This exact wording is load-bearing beyond this file alone:
# tests/cases/render-info.sh (T014) renders DURATION_SECONDS through this
# same function and asserts the identical strings below, per tasks.md's
# "the third function renders the duration through the first function, so
# the wording you fix in test one is the wording test three must expect" —
# the two files were written together specifically to agree on this.
#
# TOLERANT DEGRADATION: a negative, empty, or non-numeric SECONDS degrades to
# a fixed placeholder ("n/a", this test's own choice) rather than erroring —
# the same tolerant-input convention render_display's own WIDTH argument
# already established (contracts/interfaces.md section 1), applied here to
# format_duration's one argument. Zero is a legitimate value (0 seconds is a
# real duration, "0s"), not a fallback trigger — only negative/empty/
# non-numeric fall back to the placeholder. A call with the argument omitted
# entirely is exercised too, since that is what "empty" degrades to when no
# positional argument is passed at all.
#
# Reads no file and never invokes tmux, fzf or git, per research.md R10/R11.

expected() {
    printf 'zero\t%s\n' '0s'
    printf 'sub_minute\t%s\n' '45s'
    printf 'minute_boundary\t%s\n' '1m 00s'
    printf 'hour_plus\t%s\n' '2h 05m'

    printf 'negative_ok\t%s\n' 'yes'
    printf 'negative_value\t%s\n' 'n/a'

    printf 'empty_ok\t%s\n' 'yes'
    printf 'empty_value\t%s\n' 'n/a'

    printf 'nonnumeric_ok\t%s\n' 'yes'
    printf 'nonnumeric_value\t%s\n' 'n/a'

    printf 'absent_ok\t%s\n' 'yes'
    printf 'absent_value\t%s\n' 'n/a'
}

actual() {
    local rc

    printf 'zero\t%s\n' "$(format_duration 0)"
    printf 'sub_minute\t%s\n' "$(format_duration 45)"
    printf 'minute_boundary\t%s\n' "$(format_duration 60)"
    printf 'hour_plus\t%s\n' "$(format_duration 7500)"

    local negative_value
    negative_value=$(format_duration -5)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'negative_ok\t%s\n' 'yes'
    else
        printf 'negative_ok\t%s\n' 'no'
    fi
    printf 'negative_value\t%s\n' "$negative_value"

    local empty_value
    empty_value=$(format_duration '')
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'empty_ok\t%s\n' 'yes'
    else
        printf 'empty_ok\t%s\n' 'no'
    fi
    printf 'empty_value\t%s\n' "$empty_value"

    local nonnumeric_value
    nonnumeric_value=$(format_duration abc)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'nonnumeric_ok\t%s\n' 'yes'
    else
        printf 'nonnumeric_ok\t%s\n' 'no'
    fi
    printf 'nonnumeric_value\t%s\n' "$nonnumeric_value"

    local absent_value
    absent_value=$(format_duration)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'absent_ok\t%s\n' 'yes'
    else
        printf 'absent_ok\t%s\n' 'no'
    fi
    printf 'absent_value\t%s\n' "$absent_value"
}
