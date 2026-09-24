#!/usr/bin/env bash
# tests/cases/preview-body-height.sh — coverage for `preview_body_height`
# (scripts/lib.sh), added for the UI defect fix (owner-reported,
# 2026-09-23): the preview body was showing content from far earlier in a
# pane's history because scripts/preview.sh never bounded how much of the
# preview window the body itself was allowed to use. This function is the
# pure arithmetic behind that bound — TOTAL_LINES minus INFO_HEIGHT minus
# the one line the boundary rule always takes — pulled out specifically so
# this suite can exercise it directly, since scripts/preview.sh itself
# calls tmux and cannot be exercised here (research.md R10).
#
# Reads no file and never invokes tmux, fzf or git.

# MAGNITUDE GUARD (code review, 2026-09-23; T039's own reasoning in
# scripts/lib.sh's format_duration, carried across to this function): the
# digit-only guards above check character class, not magnitude, so an
# all-digit value simply too large for bash's own integer arithmetic used
# to still pass them. 18 digits is the boundary both this function and
# format_duration now share (comfortably inside bash's 64-bit signed
# range, max 19 digits) — 18 digits must still be accepted and produce a
# real arithmetic result, 19 digits and up must degrade to 0 the same way
# any other unusable TOTAL_LINES/INFO_HEIGHT already does.
_pbh_limit_18_digits='999999999999999999'
_pbh_over_limit_19_digits='1000000000000000000'

expected() {
    printf 'normal\t%s\n' 42
    printf 'exact_fit\t%s\n' 0
    printf 'too_short\t%s\n' 0
    printf 'zero_info\t%s\n' 1
    printf 'non_numeric_total\t%s\n' 0
    printf 'non_numeric_info\t%s\n' 0
    printf 'empty_total\t%s\n' 0
    printf 'empty_info\t%s\n' 0
    printf 'negative_total\t%s\n' 0

    printf 'total_at_18_digit_limit\t%s\n' 999999999999999991
    printf 'total_over_19_digit_limit\t%s\n' 0
    printf 'info_at_18_digit_limit\t%s\n' 0
    printf 'info_over_19_digit_limit\t%s\n' 0
}

actual() {
    # A generously sized preview (50 lines) with the information block at
    # its full 7 lines: 50 - 7 - 1 (rule) = 42 lines left for the body.
    printf 'normal\t%s\n' "$(preview_body_height 50 7)"

    # Exactly enough room for the information block and the rule, nothing
    # left over: 8 - 7 - 1 = 0, not a negative number.
    printf 'exact_fit\t%s\n' "$(preview_body_height 8 7)"

    # A preview region too short to even fit the information block and the
    # rule: 5 - 7 - 1 would be -3, floored at 0 rather than going negative.
    printf 'too_short\t%s\n' "$(preview_body_height 5 7)"

    # An information block trimmed to nothing still reserves the rule's own
    # line: 2 - 0 - 1 = 1.
    printf 'zero_info\t%s\n' "$(preview_body_height 2 0)"

    # Tolerant-input degradation, matching render_display's own WIDTH
    # convention (contracts/interfaces.md section 1): unusable input
    # degrades to 0 rather than erroring.
    printf 'non_numeric_total\t%s\n' "$(preview_body_height 'abc' 7)"
    printf 'non_numeric_info\t%s\n' "$(preview_body_height 50 'abc')"
    printf 'empty_total\t%s\n' "$(preview_body_height '' 7)"
    printf 'empty_info\t%s\n' "$(preview_body_height 50 '')"
    printf 'negative_total\t%s\n' "$(preview_body_height -5 7)"

    # TOTAL_LINES right at the accepted 18-digit limit still produces a
    # real result: 999999999999999999 - 7 - 1 = 999999999999999991.
    printf 'total_at_18_digit_limit\t%s\n' \
        "$(preview_body_height "$_pbh_limit_18_digits" 7)"
    # TOTAL_LINES one digit past the limit degrades to 0, regardless of the
    # value's own magnitude relative to INFO_HEIGHT.
    printf 'total_over_19_digit_limit\t%s\n' \
        "$(preview_body_height "$_pbh_over_limit_19_digits" 7)"
    # Same guard, INFO_HEIGHT side: at the limit, still a valid (if
    # nonsensical for a real terminal) computation, not a rejection —
    # 50 - 999999999999999999 - 1 is deeply negative, floored at 0 by the
    # existing floor, not by the digit guard.
    printf 'info_at_18_digit_limit\t%s\n' \
        "$(preview_body_height 50 "$_pbh_limit_18_digits")"
    printf 'info_over_19_digit_limit\t%s\n' \
        "$(preview_body_height 50 "$_pbh_over_limit_19_digits")"
}
