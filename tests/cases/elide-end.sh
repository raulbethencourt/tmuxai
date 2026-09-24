#!/usr/bin/env bash
# tests/cases/elide-end.sh — T019 (tasks.md), Phase 5 User Story 3:
# `elide_end STR MAXLEN`'s contract (contracts/interfaces.md section 3,
# FR-013):
#
#   "writes STR unchanged if it already fits MAXLEN; otherwise writes
#   STR's leading MAXLEN-minus-ellipsis characters followed by a single
#   ellipsis character."
#
# This exists because a title's identifying words are almost always at its
# beginning — elide_middle's root-plus-leaf strategy would be the wrong
# choice here, since a title has no second identifying landmark worth
# preserving at its far end the way a path's final segment is.
#
# Unlike elide_middle, this formula is fully pinned by the contract (no
# free choice of split point), so a handful of cases below assert an exact
# expected string, computed independently here from the same prose formula
# ("leading MAXLEN-minus-ellipsis characters" + the locale-appropriate
# ellipsis: "…", one cell, under a UTF-8 charmap; three literal dots
# otherwise, the same convention elide_middle/status_render already share
# per T020/T021) rather than by calling elide_end itself or by copying a
# literal the implementation is also expected to produce. Every other case
# stays property-based:
#   - already-short input is returned byte-identical, not needlessly
#     rewritten with an ellipsis;
#   - the beginning of STR always survives at the front of the result;
#   - overlong input always comes back within MAXLEN cells;
#   - a MAXLEN too small even for a full ellipsis still produces something
#     within MAXLEN rather than erroring or overflowing it;
#   - a multi-byte character straddling the exact cut point is kept whole,
#     never split into an invalid byte sequence, independently verified via
#     `iconv -f UTF-8 -t UTF-8` and by comparing cell_width of the kept
#     prefix against the expected character count, not by re-deriving
#     elide_end's own logic;
#   - an empty string is returned unchanged.
#
# Reads no file and never invokes tmux or fzf, per research.md R10.

# Already short: well within any reasonable MAXLEN. Must survive untouched.
_short='short title'

# Exact boundary: MAXLEN set to cell_width(_short) itself — "already fits"
# must include equality, not only strictly-less-than.
_short_width=11

# A realistic overlong agent title, ASCII-only so its exact elided form is
# unambiguous to compute independently of any multi-byte slicing question.
_long_ascii='This is a fairly long agent title that will not fit in the column'
_maxlen=20

# leading MAXLEN-minus-ellipsis characters ("…" is 1 cell under UTF-8) +
# the ellipsis itself, computed here from the contract's own formula, not
# by calling elide_end.
_expected_utf8="${_long_ascii:0:$((_maxlen - 1))}…"

# The same input and MAXLEN, but under a non-UTF-8 locale: the ellipsis is
# three literal dots (3 cells), so 3 fewer characters of STR survive.
_expected_ascii="${_long_ascii:0:$((_maxlen - 3))}..."

# Multi-byte title with a two-byte UTF-8 character ('é') landing exactly on
# the cut boundary: with MAXLEN=5 and a 1-cell ellipsis, the kept prefix is
# characters 1-4 ("abcé"), the 4th of which is the multi-byte character
# itself — precisely the position a byte-oriented (rather than
# character-oriented) implementation would be most likely to split mid-byte.
_mb='abcéfgh'
_mb_maxlen=5
_mb_expected_prefix_width=4

# A MAXLEN too small even for a single ellipsis character to fit inside it.
# Only the "never exceed MAXLEN, never error" property is checked here.
_maxlen_extreme=1

# _test_valid_utf8 STR — 'yes' when STR round-trips cleanly through
# `iconv -f UTF-8 -t UTF-8`, i.e. contains no truncated/invalid multi-byte
# sequence; 'no' otherwise. Independent of cell_width/elide_end's own logic.
_test_valid_utf8() {
    if printf '%s' "$1" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
        printf 'yes'
    else
        printf 'no'
    fi
}

expected() {
    printf 'fits_unchanged\t%s\n' 'yes'
    printf 'exact_boundary_unchanged\t%s\n' 'yes'
    printf 'empty_unchanged\t%s\n' 'yes'

    printf 'long_utf8_exact_match\t%s\n' 'yes'
    printf 'long_utf8_within_limit\t%s\n' 'yes'
    printf 'long_utf8_begins_preserved\t%s\n' 'yes'

    printf 'long_ascii_locale_exact_match\t%s\n' 'yes'
    printf 'long_ascii_locale_within_limit\t%s\n' 'yes'
    printf 'long_ascii_locale_begins_preserved\t%s\n' 'yes'

    printf 'mb_within_limit\t%s\n' 'yes'
    printf 'mb_begins_preserved\t%s\n' 'yes'
    printf 'mb_valid_utf8\t%s\n' 'yes'
    printf 'mb_prefix_char_count_correct\t%s\n' 'yes'

    printf 'extreme_ok_exit\t%s\n' 'yes'
    printf 'extreme_within_limit\t%s\n' 'yes'
}

actual() {
    local out rc

    out=$(elide_end "$_short" 40)
    if [ "$out" = "$_short" ]; then
        printf 'fits_unchanged\t%s\n' 'yes'
    else
        printf 'fits_unchanged\t%s\n' 'no'
    fi

    out=$(elide_end "$_short" "$_short_width")
    if [ "$out" = "$_short" ]; then
        printf 'exact_boundary_unchanged\t%s\n' 'yes'
    else
        printf 'exact_boundary_unchanged\t%s\n' 'no'
    fi

    out=$(elide_end '' 10)
    if [ "$out" = '' ]; then
        printf 'empty_unchanged\t%s\n' 'yes'
    else
        printf 'empty_unchanged\t%s\n' 'no'
    fi

    local out_utf8 width_utf8
    out_utf8=$(elide_end "$_long_ascii" "$_maxlen")
    width_utf8=$(cell_width "$out_utf8")

    if [ "$out_utf8" = "$_expected_utf8" ]; then
        printf 'long_utf8_exact_match\t%s\n' 'yes'
    else
        printf 'long_utf8_exact_match\t%s\n' 'no'
    fi
    if [ "$width_utf8" -le "$_maxlen" ]; then
        printf 'long_utf8_within_limit\t%s\n' 'yes'
    else
        printf 'long_utf8_within_limit\t%s\n' 'no'
    fi
    case "$out_utf8" in
        'This is a'*) printf 'long_utf8_begins_preserved\t%s\n' 'yes' ;;
        *) printf 'long_utf8_begins_preserved\t%s\n' 'no' ;;
    esac

    local out_ascii width_ascii
    out_ascii=$(LC_ALL=C elide_end "$_long_ascii" "$_maxlen")
    width_ascii=$(LC_ALL=C cell_width "$out_ascii")

    if [ "$out_ascii" = "$_expected_ascii" ]; then
        printf 'long_ascii_locale_exact_match\t%s\n' 'yes'
    else
        printf 'long_ascii_locale_exact_match\t%s\n' 'no'
    fi
    if [ "$width_ascii" -le "$_maxlen" ]; then
        printf 'long_ascii_locale_within_limit\t%s\n' 'yes'
    else
        printf 'long_ascii_locale_within_limit\t%s\n' 'no'
    fi
    case "$out_ascii" in
        'This is a'*) printf 'long_ascii_locale_begins_preserved\t%s\n' 'yes' ;;
        *) printf 'long_ascii_locale_begins_preserved\t%s\n' 'no' ;;
    esac

    local out_mb width_mb prefix_mb prefix_width_mb
    out_mb=$(elide_end "$_mb" "$_mb_maxlen")
    width_mb=$(cell_width "$out_mb")

    if [ "$width_mb" -le "$_mb_maxlen" ]; then
        printf 'mb_within_limit\t%s\n' 'yes'
    else
        printf 'mb_within_limit\t%s\n' 'no'
    fi
    case "$out_mb" in
        'abc'*) printf 'mb_begins_preserved\t%s\n' 'yes' ;;
        *) printf 'mb_begins_preserved\t%s\n' 'no' ;;
    esac
    printf 'mb_valid_utf8\t%s\n' "$(_test_valid_utf8 "$out_mb")"

    # The kept prefix is everything up to (but not including) the ellipsis
    # marker; its character count must equal MAXLEN minus the ellipsis's own
    # width, proving the cut point respected the whole multi-byte character
    # rather than splitting it.
    prefix_mb="${out_mb%…}"
    prefix_width_mb=$(cell_width "$prefix_mb")
    if [ "$prefix_width_mb" -eq "$_mb_expected_prefix_width" ]; then
        printf 'mb_prefix_char_count_correct\t%s\n' 'yes'
    else
        printf 'mb_prefix_char_count_correct\t%s\n' 'no'
    fi

    local out_extreme width_extreme
    out_extreme=$(elide_end "$_long_ascii" "$_maxlen_extreme")
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'extreme_ok_exit\t%s\n' 'yes'
    else
        printf 'extreme_ok_exit\t%s\n' 'no'
    fi
    width_extreme=$(cell_width "$out_extreme")
    if [ "$width_extreme" -le "$_maxlen_extreme" ]; then
        printf 'extreme_within_limit\t%s\n' 'yes'
    else
        printf 'extreme_within_limit\t%s\n' 'no'
    fi
}
