#!/usr/bin/env bash
# tests/cases/elide-middle.sh — T018 (tasks.md), Phase 5 User Story 3:
# `elide_middle STR MAXLEN`'s contract (contracts/interfaces.md section 3,
# FR-012):
#
#   "writes STR to standard output unchanged if cell_width STR is at most
#   MAXLEN; otherwise writes a shortened form that keeps STR's leading
#   portion and its final path segment (the text after its last '/'),
#   joined by a single ellipsis character, fitted to MAXLEN. If the final
#   segment alone, plus the ellipsis, still exceeds MAXLEN, the final
#   segment itself is shortened from its own start rather than dropped."
#
# This exists because a working directory carries identifying information
# at BOTH ends — the root names which machine/tree it lives under, the
# final segment names which project — while the middle is the expendable
# part; a naive end-truncation (elide_end's own strategy) would be the
# wrong choice here because it would throw away the leaf directory name,
# the part a viewer actually needs to tell projects apart.
#
# Properties asserted, not pinned literal output, because the exact split
# point of the leading portion is a free implementation choice the contract
# never fixes (only the two ends and the single-ellipsis join are fixed):
#   - already-short input is returned byte-identical, not needlessly
#     rewritten with an ellipsis;
#   - overlong input always comes back within MAXLEN cells;
#   - the root survives at the front and the final path segment survives at
#     the back — preserving only one of the two is the obvious way to get
#     this subtly wrong;
#   - a single ellipsis joins them, the correct glyph for the active
#     locale's charmap (contracts/interfaces.md section 3: "…" under UTF-8,
#     three literal dots otherwise — the same convention status_render
#     already uses and elide_middle/elide_end share, per T020);
#   - a MAXLEN too small for both preserved parts to fit still produces
#     something within MAXLEN rather than erroring or overflowing it, and
#     what survives is the END of the final segment (T018's "shortened from
#     its own start" — cut from the front, keep the tail), never the START
#     of it;
#   - a multi-byte character is never cut mid-character into an invalid
#     byte sequence, independently verified via `iconv -f UTF-8 -t UTF-8`
#     rather than by re-deriving cell_width's own character-counting logic;
#   - a string with no '/' at all — no middle to remove — still produces a
#     result within MAXLEN rather than crashing on a missing separator;
#   - an empty string is returned unchanged.
#
# Reads no file and never invokes tmux or fzf, per research.md R10.

# Already short: well within any reasonable MAXLEN. Must survive untouched.
_short='/home/u/p'

# Exact boundary: MAXLEN set to cell_width(_short) itself — "at most MAXLEN"
# must include equality, not only strictly-less-than.
_short_width=9

# Long working directory: root ("/home") and final segment ("final-leaf")
# both carry identifying information; the long middle is what must give way.
_long='/home/user/projects/a-really-long-middle-directory-name-that-does-not-fit-at-all/final-leaf'
_long_final_segment='final-leaf'
_maxlen_generous=40

# Multi-byte working directory (accented characters throughout, including
# inside the final segment) at the same generous width, to prove elision
# survives real multi-byte content the way tests/cases/cell-width.sh already
# proves such content is real in this project.
_mb='/home/utilisateur/projets/répertoire-très-long-avec-accents-partout-et-plus-encore/résumé-final'
_mb_final_segment='résumé-final'

# A MAXLEN too small for the final segment plus one ellipsis character to
# ever fit (final segment is 10 cells; +1 for the ellipsis is 11, well over
# 5). The function must still produce something within 5 cells.
_maxlen_tiny=5

# The most extreme case: a MAXLEN of 1, smaller than even a single ellipsis
# character. Only the "never exceed MAXLEN, never error" property is
# checked here — nothing about content, since no reasonable content could
# possibly convey both a root and a final segment in one cell.
_maxlen_extreme=1

# No separator at all: nothing for '/' to split on, so there is no middle
# to remove. Must still produce a result within MAXLEN.
_no_sep='this-is-a-very-long-title-with-no-slash-characters-at-all-whatsoever'
_no_sep_last_char='r'
_maxlen_no_sep=20

# _test_valid_utf8 STR — 'yes' when STR round-trips cleanly through
# `iconv -f UTF-8 -t UTF-8`, i.e. contains no truncated/invalid multi-byte
# sequence; 'no' otherwise. An independent oracle for "never cut
# mid-character" that shares no logic with cell_width or elide_middle.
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

    printf 'long_within_limit\t%s\n' 'yes'
    printf 'long_changed\t%s\n' 'yes'
    printf 'long_root_preserved\t%s\n' 'yes'
    printf 'long_final_segment_preserved\t%s\n' 'yes'
    printf 'long_has_single_ellipsis_utf8\t%s\n' 'yes'

    printf 'ascii_locale_has_three_dots\t%s\n' 'yes'
    printf 'ascii_locale_no_utf8_ellipsis\t%s\n' 'yes'
    printf 'ascii_locale_root_preserved\t%s\n' 'yes'
    printf 'ascii_locale_final_segment_preserved\t%s\n' 'yes'

    printf 'mb_within_limit\t%s\n' 'yes'
    printf 'mb_root_preserved\t%s\n' 'yes'
    printf 'mb_final_segment_preserved\t%s\n' 'yes'
    printf 'mb_valid_utf8\t%s\n' 'yes'

    printf 'tiny_ok_exit\t%s\n' 'yes'
    printf 'tiny_within_limit\t%s\n' 'yes'
    printf 'tiny_final_char_preserved\t%s\n' 'yes'

    printf 'extreme_ok_exit\t%s\n' 'yes'
    printf 'extreme_within_limit\t%s\n' 'yes'

    printf 'no_sep_ok_exit\t%s\n' 'yes'
    printf 'no_sep_within_limit\t%s\n' 'yes'
    printf 'no_sep_last_char_preserved\t%s\n' 'yes'
}

actual() {
    local out rc

    out=$(elide_middle "$_short" 40)
    if [ "$out" = "$_short" ]; then
        printf 'fits_unchanged\t%s\n' 'yes'
    else
        printf 'fits_unchanged\t%s\n' 'no'
    fi

    out=$(elide_middle "$_short" "$_short_width")
    if [ "$out" = "$_short" ]; then
        printf 'exact_boundary_unchanged\t%s\n' 'yes'
    else
        printf 'exact_boundary_unchanged\t%s\n' 'no'
    fi

    out=$(elide_middle '' 10)
    if [ "$out" = '' ]; then
        printf 'empty_unchanged\t%s\n' 'yes'
    else
        printf 'empty_unchanged\t%s\n' 'no'
    fi

    local out_long width_long
    out_long=$(elide_middle "$_long" "$_maxlen_generous")
    width_long=$(cell_width "$out_long")

    if [ "$width_long" -le "$_maxlen_generous" ]; then
        printf 'long_within_limit\t%s\n' 'yes'
    else
        printf 'long_within_limit\t%s\n' 'no'
    fi

    if [ "$out_long" != "$_long" ]; then
        printf 'long_changed\t%s\n' 'yes'
    else
        printf 'long_changed\t%s\n' 'no'
    fi

    case "$out_long" in
        /home*) printf 'long_root_preserved\t%s\n' 'yes' ;;
        *) printf 'long_root_preserved\t%s\n' 'no' ;;
    esac

    case "$out_long" in
        *"$_long_final_segment") printf 'long_final_segment_preserved\t%s\n' 'yes' ;;
        *) printf 'long_final_segment_preserved\t%s\n' 'no' ;;
    esac

    local ellipsis_count
    ellipsis_count=$(printf '%s' "$out_long" | grep -o '…' | grep -c .)
    if [ "$ellipsis_count" -eq 1 ]; then
        printf 'long_has_single_ellipsis_utf8\t%s\n' 'yes'
    else
        printf 'long_has_single_ellipsis_utf8\t%s\n' 'no'
    fi

    local out_long_ascii
    out_long_ascii=$(LC_ALL=C elide_middle "$_long" "$_maxlen_generous")

    if printf '%s' "$out_long_ascii" | grep -qF '...'; then
        printf 'ascii_locale_has_three_dots\t%s\n' 'yes'
    else
        printf 'ascii_locale_has_three_dots\t%s\n' 'no'
    fi
    if printf '%s' "$out_long_ascii" | grep -qF '…'; then
        printf 'ascii_locale_no_utf8_ellipsis\t%s\n' 'no'
    else
        printf 'ascii_locale_no_utf8_ellipsis\t%s\n' 'yes'
    fi
    case "$out_long_ascii" in
        /home*) printf 'ascii_locale_root_preserved\t%s\n' 'yes' ;;
        *) printf 'ascii_locale_root_preserved\t%s\n' 'no' ;;
    esac
    case "$out_long_ascii" in
        *"$_long_final_segment") printf 'ascii_locale_final_segment_preserved\t%s\n' 'yes' ;;
        *) printf 'ascii_locale_final_segment_preserved\t%s\n' 'no' ;;
    esac

    local out_mb width_mb
    out_mb=$(elide_middle "$_mb" "$_maxlen_generous")
    width_mb=$(cell_width "$out_mb")

    if [ "$width_mb" -le "$_maxlen_generous" ]; then
        printf 'mb_within_limit\t%s\n' 'yes'
    else
        printf 'mb_within_limit\t%s\n' 'no'
    fi
    case "$out_mb" in
        /home*) printf 'mb_root_preserved\t%s\n' 'yes' ;;
        *) printf 'mb_root_preserved\t%s\n' 'no' ;;
    esac
    case "$out_mb" in
        *"$_mb_final_segment") printf 'mb_final_segment_preserved\t%s\n' 'yes' ;;
        *) printf 'mb_final_segment_preserved\t%s\n' 'no' ;;
    esac
    printf 'mb_valid_utf8\t%s\n' "$(_test_valid_utf8 "$out_mb")"

    local out_tiny width_tiny
    out_tiny=$(elide_middle "$_long" "$_maxlen_tiny")
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'tiny_ok_exit\t%s\n' 'yes'
    else
        printf 'tiny_ok_exit\t%s\n' 'no'
    fi
    width_tiny=$(cell_width "$out_tiny")
    if [ "$width_tiny" -le "$_maxlen_tiny" ]; then
        printf 'tiny_within_limit\t%s\n' 'yes'
    else
        printf 'tiny_within_limit\t%s\n' 'no'
    fi
    if [ "${out_tiny: -1}" = "${_long_final_segment: -1}" ]; then
        printf 'tiny_final_char_preserved\t%s\n' 'yes'
    else
        printf 'tiny_final_char_preserved\t%s\n' 'no'
    fi

    local out_extreme width_extreme
    out_extreme=$(elide_middle "$_long" "$_maxlen_extreme")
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

    local out_no_sep width_no_sep
    out_no_sep=$(elide_middle "$_no_sep" "$_maxlen_no_sep")
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'no_sep_ok_exit\t%s\n' 'yes'
    else
        printf 'no_sep_ok_exit\t%s\n' 'no'
    fi
    width_no_sep=$(cell_width "$out_no_sep")
    if [ "$width_no_sep" -le "$_maxlen_no_sep" ]; then
        printf 'no_sep_within_limit\t%s\n' 'yes'
    else
        printf 'no_sep_within_limit\t%s\n' 'no'
    fi
    if [ "${out_no_sep: -1}" = "$_no_sep_last_char" ]; then
        printf 'no_sep_last_char_preserved\t%s\n' 'yes'
    else
        printf 'no_sep_last_char_preserved\t%s\n' 'no'
    fi
}
