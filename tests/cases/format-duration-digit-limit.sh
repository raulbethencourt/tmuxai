#!/usr/bin/env bash
# tests/cases/format-duration-digit-limit.sh — automated coverage for the
# T039 (tasks.md, specs/003-three-pane-layout) digit-count guard inside
# `format_duration` (scripts/lib.sh), which currently has no automated test
# of its own. Constitution Principle IV requires automated coverage for
# exactly this category of function: pure, no tmux/fzf/git dependency.
#
# NEW FILE: tests/cases/format-duration.sh already exists and is immutable
# without the owner's explicit sign-off, which was not sought here, so this
# case lives alongside it rather than extending it. This file also does not
# touch tests/cases/unusable-arguments-degrade-silently.sh, which already
# exercises a 20-digit overflow value (well past the guard's own boundary,
# to confirm the fix silences the stderr diagnostics T039 first measured);
# this file's job is different and narrower: pin the guard's actual
# threshold honestly, at both edges, rather than a value deep on either
# side of it.
#
# Guard under test (scripts/lib.sh, format_duration, T039 comment): a
# SECONDS value longer than 18 digits is rejected before it ever reaches
# the function's arithmetic and degrades to the same "n/a" placeholder
# used for an empty/negative/non-numeric/absent argument — 18 digits is
# documented there as comfortably inside bash's 64-bit signed integer
# range (max 9223372036854775807, 19 digits), so it must NOT be rejected;
# 19 digits and up must be.
#
#   - 18 digits (right at the accepted limit): a real "<H>h <MM>m" duration
#     comes back, not the placeholder. Value used: 999999999999999999
#     (eighteen 9s) — hours = 999999999999999999 / 3600 =
#     277777777777777, minutes = (999999999999999999 % 3600) / 60 = 46,
#     giving "277777777777777h 46m" per the wording
#     tests/cases/format-duration.sh already fixed for this function.
#   - 19 digits (one past the limit): the smallest possible 19-digit value,
#     1000000000000000000, still degrades to "n/a" — the guard keys on
#     digit COUNT, not on how large the numeric value itself is.
#
# Reads no file and never invokes tmux, fzf or git, per research.md R10/R11.

_fd_limit_18_digits='999999999999999999'
_fd_over_limit_19_digits='1000000000000000000'

expected() {
    printf 'digit_count_18\t%s\n' 18
    printf 'digit_count_19\t%s\n' 19

    printf 'at_limit_value\t%s\n' '277777777777777h 46m'
    printf 'over_limit_value\t%s\n' 'n/a'
}

actual() {
    printf 'digit_count_18\t%s\n' "${#_fd_limit_18_digits}"
    printf 'digit_count_19\t%s\n' "${#_fd_over_limit_19_digits}"

    printf 'at_limit_value\t%s\n' "$(format_duration "$_fd_limit_18_digits")"
    printf 'over_limit_value\t%s\n' "$(format_duration "$_fd_over_limit_19_digits")"
}
