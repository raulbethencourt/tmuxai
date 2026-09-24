#!/usr/bin/env bash
# tests/cases/sanitize-field-eight-bit-control.sh — RED-phase test for a
# code-review finding against `_tmuxai_sanitize_field VALUE` in
# scripts/lib.sh (specs/003-three-pane-layout/tasks.md T035/T036
# convergence; Constitution Principle III's dependency-minimal mandate,
# .specify/memory/constitution.md, is why the fix this pins for must stay a
# plain byte-class strip rather than growing an escape-parsing dependency).
# A NEW file, added alongside tests/cases/render-info-hostile-fields.sh
# rather than editing it or scripts/lib.sh — existing test files are
# immutable in this project without the owner's explicit sign-off, and none
# was sought here.
#
# _tmuxai_sanitize_field's own comment claims it makes "no control or
# escape byte survive into anything render_info measures, elides or pads
# afterwards." That is an overclaim: it strips the C0 control range
# (0x00-0x1F) and DEL (0x7F) with `tr -d '\000-\037\177'`, but never the C1
# control range (0x80-0x9F), which includes 0x9B, the single-byte eight-bit
# Control Sequence Introducer — the 8-bit-terminal equivalent of ESC-[. A
# NAME, PATH, TITLE, GIT_BRANCH or COMMAND field is free text this plugin
# does not control (the same fields T035/T036 already distrust), so a
# stray 0x9B reaching render_info's output is exactly the class of defect
# T036 was written against, just one byte 0x9B never reaches the tr -d
# expression above.
#
# Why the fix cannot be "just widen the byte range to 0x80-0x9F", and why
# this test's own fixtures are chosen to prove it — two facts measured
# directly against this file's helpers before writing a single assertion
# below:
#
#   1. Widening the strip to the whole 0x80-0x9F BYTE range destroys
#      legitimate text under a UTF-8 locale. UTF-8 continuation bytes
#      occupy 0x80-0xBF, overlapping 0x80-0x9F entirely, so a byte-range
#      strip over that span would remove a continuation byte out of a
#      perfectly valid multi-byte character. Measured directly: the
#      Japanese character whose UTF-8 encoding is the three bytes
#      E6 97 A5 has 97 as its middle byte — inside 0x80-0x9F — and
#      stripping it byte-by-byte turns a valid character into a truncated,
#      invalid one.
#   2. Bash's own character-class pattern substitution (`${var//[...]/}`
#      with a `$'\x80'-$'\x9f'` class, the shell-native alternative to
#      widening the `tr` expression) does not remove a lone 0x9B either —
#      verified directly against this same helper's approach — so it is
#      not a drop-in fix.
#
# Given both, the only correct fix is CONDITIONAL on the locale
# `_tmuxai_sanitize_field` runs under, using the same UTF-8-charmap check
# `_tmuxai_utf8_locale` (scripts/lib.sh) already centralises for
# elide_middle/elide_end/status_render: under a UTF-8 locale a lone 0x9B is
# not valid UTF-8 and a UTF-8-aware terminal will not act on it as a
# control introducer, so continuation bytes must be left alone; under the
# non-UTF-8 fallback path this library deliberately maintains (status-
# render.sh's own LC_ALL=C convention, followed here for the same reason),
# a lone 0x9B genuinely is a live control introducer and must be stripped.
# This file pins both halves plus the two facts above as fixtures, driven
# through `_tmuxai_utf8_locale` itself (never a hand-rolled locale check)
# so the test exercises the real code path rather than a re-derived one:
#
#   - a self-check that the two locale names this file picks actually land
#     on the two sides of `_tmuxai_utf8_locale`'s own classification on
#     this machine, so a future failure here is legible rather than a
#     silent false pass/fail;
#   - multi-byte survival under the UTF-8 locale (accented Latin, CJK,
#     emoji) — byte-for-byte, unchanged. Expected to PASS already: it
#     exists to stop a future fix from regressing it, which fact 1 above
#     shows is the real risk;
#   - C1 removal under the non-UTF-8 locale (0x9B) — expected to FAIL
#     today, this is the defect;
#   - C0 range plus DEL removal in both locales (CR, TAB, BS, ESC, DEL) —
#     expected to PASS already, unaffected by this defect;
#   - for every one of the above field values, render_info's composed
#     output must still be exactly seven lines and every line's visible
#     width (character count, the same unit _tmuxai_fit_width itself pads
#     to, per cell_width's own documented limitation) must equal the
#     requested width.
#
# LC_ALL is only ever set as a per-command prefix on a single function
# call (never exported), so it cannot leak into any other case file this
# runner sources afterwards — the same scoping tests/cases/status-render.sh
# already relies on for its own LC_ALL=C probe.
#
# Field values and markers below are neutral and synthetic (no real
# project, client or host name), and this file's own variable and function
# names are prefixed _sfc1_ (unique-checked against the rest of
# tests/cases/ before adding this file) so they cannot collide with
# another case file's globals once sourced into the shared runner shell.
# Reads no file and never invokes tmux, fzf or git, per research.md R10/R11.
#
# AMENDMENT NOTE (specs/003-three-pane-layout/tasks.md, owner-authorised):
# the multibyte_title_line_preserved assertion below used to require line 5
# to equal the sanitised multibyte title value byte-for-byte (padding
# aside), which is exactly what stopped render_info from ever giving that
# line a label — any prefixed text would break the equality. The owner
# ruled this exists to establish that the value survives sanitisation
# unmangled, and containment establishes that just as well as equality:
# amended to check the value appears verbatim as a substring of line 5
# instead. Still has teeth — any corruption (a dropped, reordered or
# mis-encoded byte) breaks the exact substring match exactly as it would
# have broken the old equality check; only a byte-for-byte-intact
# occurrence, wherever it sits on the line, now passes. Narrowly scoped to
# this one assertion; every other check in this file, including the C1
# byte-absence check on the same line, is unchanged.

# --- locale selection, driven through the library's own detector ---------
# Candidates chosen for portability across common glibc systems; the
# self-check assertions below (not a hard-coded assumption) are what this
# test actually relies on.
_sfc1_utf8_locale='C.utf8'
_sfc1_non_utf8_locale='C'

_sfc1_locale_is_utf8() {
    # $1 = locale name. Prints 'yes'/'no', deferring entirely to the
    # library's own _tmuxai_utf8_locale rather than inventing a parallel
    # check.
    if LC_ALL="$1" _tmuxai_utf8_locale; then
        printf 'yes'
    else
        printf 'no'
    fi
}

# --- shared fixtures -------------------------------------------------------
_sfc1_c1_byte=$(printf '\233')   # 0x9B, the eight-bit CSI named in the defect
_sfc1_cr=$(printf '\015')
_sfc1_tab=$(printf '\011')
_sfc1_bs=$(printf '\010')
_sfc1_esc=$(printf '\033')
_sfc1_del=$(printf '\177')

# Fact 1's fixture: an accented Latin letter, a CJK sequence (E6 97 A5) and
# an emoji, embedded in ordinary surrounding text — literal UTF-8 bytes in
# this file, the same convention tests/cases/cell-width.sh already uses for
# 'héllo' and '中文'.
_sfc1_multibyte_value='brief-café-日-🚀-summary'

_sfc1_c1_value=$(printf 'alert-%s-marker' "$_sfc1_c1_byte")
_sfc1_c1_value_stripped='alert--marker'

_sfc1_c0_value=$(printf 'ctrl-%s%s%s%s%s-marker' \
    "$_sfc1_cr" "$_sfc1_tab" "$_sfc1_bs" "$_sfc1_esc" "$_sfc1_del")
_sfc1_c0_value_stripped='ctrl--marker'

# --- render_info fixtures (fixed, neutral, non-overlapping fields) --------
_sfc1_name='relay'
_sfc1_session='ridge-cluster'
_sfc1_window='4:harbor'
_sfc1_pane='2'
_sfc1_path='/srv/apps/relay-service/workdir'
_sfc1_state='working'
_sfc1_duration_seconds=30
_sfc1_git_branch='trunk'
_sfc1_git_dirty='0'
_sfc1_pid='4321'
_sfc1_command='relaywork'
_sfc1_width=200
_sfc1_lines=20

_sfc1_render() {
    # $1 = locale, $2 = title value under test.
    LC_ALL="$1" render_info "$_sfc1_width" "$_sfc1_lines" "$_sfc1_name" \
        "$_sfc1_session" "$_sfc1_window" "$_sfc1_pane" "$_sfc1_path" "$2" \
        "$_sfc1_state" "$_sfc1_duration_seconds" "$_sfc1_git_branch" \
        "$_sfc1_git_dirty" "$_sfc1_pid" "$_sfc1_command"
}

_sfc1_line() {
    # $1 = full render_info output, $2 = 1-based line number.
    printf '%s\n' "$1" | awk -v n="$2" 'NR==n'
}

_sfc1_line_count() {
    printf '%s\n' "$1" | grep -c .
}

_sfc1_strip_trailing_spaces() {
    local s="$1"
    printf '%s' "${s%"${s##*[![:space:]]}"}"
}

_sfc1_esc=$(printf '\033')

# Strips only WELL-FORMED "\e[...m" SGR sequences — the same narrow strip
# tests/cases/render-info-hostile-fields.sh's own _rh_strip_complete_ansi
# uses — so that line 1's legitimate status-glyph colour styling (spliced
# on by render_info/status_render, documented above _sfc1_render) does not
# count against its visible width, while a raw, non-SGR control byte such
# as this file's own C1 fixture is left untouched by this strip and would
# still be caught by width mismatches or the byte-presence check below.
_sfc1_strip_ansi() {
    printf '%s' "$1" | sed "s/${_sfc1_esc}\[[0-9;]*m//g"
}

_sfc1_char_count() {
    # $1 = locale, $2 = string. Measured under the SAME locale the string
    # was padded under, matching cell_width's own character-count unit.
    local locale="$1" str="$2"
    LC_ALL="$locale" _sfc1_len "$str"
}

_sfc1_len() {
    printf '%s' "${#1}"
}

# 'yes' when every one of the seven lines in OUTPUT, once well-formed SGR
# styling is stripped, has a character count (measured under LOCALE) equal
# to WIDTH.
_sfc1_all_lines_width_ok() {
    local output="$1" locale="$2" width="$3" line stripped n
    for n in 1 2 3 4 5 6 7; do
        line=$(_sfc1_line "$output" "$n")
        stripped=$(_sfc1_strip_ansi "$line")
        if [ "$(_sfc1_char_count "$locale" "$stripped")" != "$width" ]; then
            printf 'no'
            return 0
        fi
    done
    printf 'yes'
}

expected() {
    printf 'locale_probe_utf8\t%s\n' 'yes'
    printf 'locale_probe_non_utf8\t%s\n' 'no'

    # Fact 1: multi-byte survival under UTF-8, direct helper and composer.
    printf 'multibyte_sanitize_unchanged\t%s\n' 'yes'
    printf 'multibyte_line_count\t%s\n' 7
    printf 'multibyte_all_lines_width_ok\t%s\n' 'yes'
    printf 'multibyte_title_line_preserved\t%s\n' 'yes'

    # The defect: C1 (0x9B) must not survive into a non-UTF-8 fallback.
    printf 'c1_sanitize_stripped\t%s\n' 'yes'
    printf 'c1_line_count\t%s\n' 7
    printf 'c1_all_lines_width_ok\t%s\n' 'yes'
    printf 'c1_title_line_has_no_c1_byte\t%s\n' 'yes'

    # C0 + DEL, both locales.
    printf 'c0_sanitize_stripped_utf8\t%s\n' 'yes'
    printf 'c0_line_count_utf8\t%s\n' 7
    printf 'c0_all_lines_width_ok_utf8\t%s\n' 'yes'
    printf 'c0_sanitize_stripped_non_utf8\t%s\n' 'yes'
    printf 'c0_line_count_non_utf8\t%s\n' 7
    printf 'c0_all_lines_width_ok_non_utf8\t%s\n' 'yes'
}

actual() {
    printf 'locale_probe_utf8\t%s\n' "$(_sfc1_locale_is_utf8 "$_sfc1_utf8_locale")"
    printf 'locale_probe_non_utf8\t%s\n' "$(_sfc1_locale_is_utf8 "$_sfc1_non_utf8_locale")"

    # --- Fact 1: multi-byte survival under UTF-8 --------------------------
    local mb_sanitized mb_out mb_line5
    mb_sanitized=$(LC_ALL="$_sfc1_utf8_locale" _tmuxai_sanitize_field "$_sfc1_multibyte_value")
    if [ "$mb_sanitized" = "$_sfc1_multibyte_value" ]; then
        printf 'multibyte_sanitize_unchanged\t%s\n' 'yes'
    else
        printf 'multibyte_sanitize_unchanged\t%s\n' 'no'
    fi

    mb_out=$(_sfc1_render "$_sfc1_utf8_locale" "$_sfc1_multibyte_value")
    printf 'multibyte_line_count\t%s\n' "$(_sfc1_line_count "$mb_out")"
    printf 'multibyte_all_lines_width_ok\t%s\n' \
        "$(_sfc1_all_lines_width_ok "$mb_out" "$_sfc1_utf8_locale" "$_sfc1_width")"

    mb_line5=$(_sfc1_line "$mb_out" 5)
    if printf '%s' "$mb_line5" | grep -qF -- "$_sfc1_multibyte_value"; then
        printf 'multibyte_title_line_preserved\t%s\n' 'yes'
    else
        printf 'multibyte_title_line_preserved\t%s\n' 'no'
    fi

    # --- the defect: C1 removal under the non-UTF-8 fallback --------------
    local c1_sanitized c1_out c1_line5
    c1_sanitized=$(LC_ALL="$_sfc1_non_utf8_locale" _tmuxai_sanitize_field "$_sfc1_c1_value")
    if [ "$c1_sanitized" = "$_sfc1_c1_value_stripped" ]; then
        printf 'c1_sanitize_stripped\t%s\n' 'yes'
    else
        printf 'c1_sanitize_stripped\t%s\n' 'no'
    fi

    c1_out=$(_sfc1_render "$_sfc1_non_utf8_locale" "$_sfc1_c1_value")
    printf 'c1_line_count\t%s\n' "$(_sfc1_line_count "$c1_out")"
    printf 'c1_all_lines_width_ok\t%s\n' \
        "$(_sfc1_all_lines_width_ok "$c1_out" "$_sfc1_non_utf8_locale" "$_sfc1_width")"

    c1_line5=$(_sfc1_line "$c1_out" 5)
    if printf '%s' "$c1_line5" | grep -qF -- "$_sfc1_c1_byte"; then
        printf 'c1_title_line_has_no_c1_byte\t%s\n' 'no'
    else
        printf 'c1_title_line_has_no_c1_byte\t%s\n' 'yes'
    fi

    # --- C0 + DEL, both locales ---------------------------------------
    local c0_sanitized_utf8 c0_out_utf8
    c0_sanitized_utf8=$(LC_ALL="$_sfc1_utf8_locale" _tmuxai_sanitize_field "$_sfc1_c0_value")
    if [ "$c0_sanitized_utf8" = "$_sfc1_c0_value_stripped" ]; then
        printf 'c0_sanitize_stripped_utf8\t%s\n' 'yes'
    else
        printf 'c0_sanitize_stripped_utf8\t%s\n' 'no'
    fi

    c0_out_utf8=$(_sfc1_render "$_sfc1_utf8_locale" "$_sfc1_c0_value")
    printf 'c0_line_count_utf8\t%s\n' "$(_sfc1_line_count "$c0_out_utf8")"
    printf 'c0_all_lines_width_ok_utf8\t%s\n' \
        "$(_sfc1_all_lines_width_ok "$c0_out_utf8" "$_sfc1_utf8_locale" "$_sfc1_width")"

    local c0_sanitized_non_utf8 c0_out_non_utf8
    c0_sanitized_non_utf8=$(LC_ALL="$_sfc1_non_utf8_locale" _tmuxai_sanitize_field "$_sfc1_c0_value")
    if [ "$c0_sanitized_non_utf8" = "$_sfc1_c0_value_stripped" ]; then
        printf 'c0_sanitize_stripped_non_utf8\t%s\n' 'yes'
    else
        printf 'c0_sanitize_stripped_non_utf8\t%s\n' 'no'
    fi

    c0_out_non_utf8=$(_sfc1_render "$_sfc1_non_utf8_locale" "$_sfc1_c0_value")
    printf 'c0_line_count_non_utf8\t%s\n' "$(_sfc1_line_count "$c0_out_non_utf8")"
    printf 'c0_all_lines_width_ok_non_utf8\t%s\n' \
        "$(_sfc1_all_lines_width_ok "$c0_out_non_utf8" "$_sfc1_non_utf8_locale" "$_sfc1_width")"
}
