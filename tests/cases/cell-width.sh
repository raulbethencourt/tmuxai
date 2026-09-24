#!/usr/bin/env bash
# tests/cases/cell-width.sh — T002: `cell_width STR` writes STR's character
# count to standard output, a thin, named wrapper around `${#STR}`
# (contracts/interfaces.md section 3: "writes the character count of STR to
# standard output"). data-model.md's Status Role table and research.md R5
# both record the deliberate trade-off this function embodies: it counts
# characters, not on-screen terminal cells, because measuring true cell
# width would need a dependency Principle III forbids adding. This test
# pins both halves of that trade in one place, per contracts/interfaces.md's
# own framing ("its documented limitation ... lives in one place too rather
# than being re-stated at every call site"):
#
#   - the real bug this function exists to fix: a string containing
#     multi-byte UTF-8 characters must report its CHARACTER count, not its
#     BYTE count -- a caller that counted bytes instead would overcount any
#     row containing accented or non-Latin text;
#   - the accepted, honest limitation: a string of double-width characters
#     (CJK, emoji) still reports its character count, not the larger number
#     of terminal cells those characters actually occupy on screen. A test
#     that asserted cell_width returned the true cell count here would be
#     asserting behaviour this project has explicitly decided not to build.
#
# Reads no file and never invokes tmux or fzf, per research.md R10.

# Multi-byte, single-width: 'h','\xe9' (as 'é'),'l','l','o' is 5 characters
# but 6 bytes in UTF-8 ('é' alone is 2 bytes). A byte-counting implementation
# would report 6 here instead of 5 -- the real bug cell_width fixes.
_multibyte_narrow='héllo'
_multibyte_narrow_byte_count=$(printf '%s' "$_multibyte_narrow" | wc -c)

# Double-width (CJK): two characters, each occupying two terminal cells (so
# four cells on screen), but still only 2 characters -- and 6 bytes in
# UTF-8. cell_width is documented to report the character count (2), not
# the on-screen cell count (4) and not the byte count (6): the accepted
# limitation this test must not paper over.
_wide_cjk='中文'
_wide_cjk_byte_count=$(printf '%s' "$_wide_cjk" | wc -c)

expected() {
    printf 'ascii\t%s\n' 5
    printf 'multibyte_narrow_is_char_count\t%s\n' 5
    printf 'multibyte_narrow_not_byte_count\t%s\n' 'yes'
    printf 'wide_cjk_is_char_count\t%s\n' 2
    printf 'wide_cjk_not_cell_count\t%s\n' 'yes'
    printf 'wide_cjk_not_byte_count\t%s\n' 'yes'
}

actual() {
    local ascii_result narrow_result wide_result

    ascii_result=$(cell_width 'hello')
    narrow_result=$(cell_width "$_multibyte_narrow")
    wide_result=$(cell_width "$_wide_cjk")

    printf 'ascii\t%s\n' "$ascii_result"

    printf 'multibyte_narrow_is_char_count\t%s\n' "$narrow_result"
    if [ "$narrow_result" != "$_multibyte_narrow_byte_count" ]; then
        printf 'multibyte_narrow_not_byte_count\t%s\n' 'yes'
    else
        printf 'multibyte_narrow_not_byte_count\t%s\n' 'no'
    fi

    printf 'wide_cjk_is_char_count\t%s\n' "$wide_result"
    if [ "$wide_result" != 4 ]; then
        printf 'wide_cjk_not_cell_count\t%s\n' 'yes'
    else
        printf 'wide_cjk_not_cell_count\t%s\n' 'no'
    fi
    if [ "$wide_result" != "$_wide_cjk_byte_count" ]; then
        printf 'wide_cjk_not_byte_count\t%s\n' 'yes'
    else
        printf 'wide_cjk_not_byte_count\t%s\n' 'no'
    fi
}
