#!/usr/bin/env bash
# tests/cases/sanitize-bulk-row-c1-non-utf8.sh — RED-phase test for a
# code-review finding against `_tmuxai_sanitize_bulk_row`'s no-fork sibling
# `_tmuxai_sanitize_field_into` (scripts/lib.sh). A NEW file, added alongside
# tests/cases/sanitize-bulk-row.sh rather than editing it — existing test
# files are immutable in this project without the owner's explicit sign-off,
# and none was sought here.
#
# THE GAP: `_tmuxai_sanitize_field_into` strips the C1 control range
# (0x80-0x9F, which includes 0x9B, the single-byte eight-bit Control
# Sequence Introducer) only under a non-UTF-8 locale — the same conditional
# rule `_tmuxai_sanitize_field` documents and `tests/cases/sanitize-field-
# eight-bit-control.sh` already pins for THAT function. Nothing pinned it
# for `_tmuxai_sanitize_field_into`/`_tmuxai_sanitize_bulk_row` specifically:
# `tests/cases/sanitize-bulk-row.sh`'s own hostile-row case never sets a
# non-UTF-8 locale (it runs under this suite's ambient locale and under an
# explicit `LC_ALL='C.utf8'` for its clean-row case) and never feeds a C1
# byte in any field, only C0/DEL bytes (ESC, CR, TAB, DEL). MEASURED: with
# that branch replaced by a no-op (`if [ "$is_utf8_locale" != 1 ]; then :;
# fi`), the full suite — including sanitize-bulk-row.sh — still passed.
# scripts/lib.sh's own comment above `_tmuxai_sanitize_bulk_row` and
# specs/003-three-pane-layout/contracts/interfaces.md both used to claim
# tests/cases/sanitize-bulk-row.sh already covered this; both are corrected
# (code review, 2026-09-23) to point at this file instead.
#
# Contract pinned here: `_tmuxai_sanitize_bulk_row`, run under a non-UTF-8
# locale (`LC_ALL='C'`, driven through `_tmuxai_utf8_locale` itself rather
# than a hand-rolled locale check, the same convention tests/cases/sanitize-
# field-eight-bit-control.sh already establishes), with a 0x9B byte embedded
# in one field (title), must strip that byte from its output — the same
# guarantee `_tmuxai_sanitize_field` already gives directly, now proven for
# its no-fork, per-field-nameref sibling actually used by the bulk sweep.
#
# PROVEN TO HAVE TEETH: temporarily replacing the C1-stripping branch inside
# `_tmuxai_sanitize_field_into` with a no-op was confirmed, by hand, to turn
# this file's case from PASS to FAIL, with every other case in the suite
# (including tests/cases/sanitize-bulk-row.sh) still passing.
#
# Field values are neutral and synthetic — no real project, client or host
# name. Invokes no tmux, fzf or git, per specs/001-agent-status-popup/
# research.md R10. LC_ALL is only ever set as a per-command prefix on a
# single function call, never exported, so it cannot leak into any other
# case file this runner sources afterwards.

_sbrc1_non_utf8_locale='C'

_sbrc1_locale_is_utf8() {
    if LC_ALL="$1" _tmuxai_utf8_locale; then
        printf 'yes'
    else
        printf 'no'
    fi
}

_sbrc1_c1_byte=$(printf '\233') # 0x9B, the eight-bit CSI this defect misses

_sbrc1_pane_ref='%9'
_sbrc1_agent='claude'
_sbrc1_session='relay'
_sbrc1_window='3:ops'
_sbrc1_pane='2'
_sbrc1_title=$(printf 'brief%smarker' "$_sbrc1_c1_byte")
_sbrc1_title_stripped='briefmarker'
_sbrc1_path='/srv/apps/relay/workdir'

_sbrc1_expected=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' \
    "$_sbrc1_pane_ref" "$_sbrc1_agent" "$_sbrc1_session" "$_sbrc1_window" \
    "$_sbrc1_pane" "$_sbrc1_title_stripped" "$_sbrc1_path")

expected() {
    printf 'locale_probe_non_utf8\t%s\n' 'no'
    printf 'c1_row\t%s\n' "$_sbrc1_expected"
    printf 'c1_row_has_no_c1_byte\t%s\n' 'yes'
}

actual() {
    printf 'locale_probe_non_utf8\t%s\n' \
        "$(_sbrc1_locale_is_utf8 "$_sbrc1_non_utf8_locale")"

    local out
    out=$(LC_ALL="$_sbrc1_non_utf8_locale" _tmuxai_sanitize_bulk_row \
        "$_sbrc1_pane_ref" "$_sbrc1_agent" "$_sbrc1_session" \
        "$_sbrc1_window" "$_sbrc1_pane" "$_sbrc1_title" "$_sbrc1_path")
    printf 'c1_row\t%s\n' "$out"

    if printf '%s' "$out" | grep -qF -- "$_sbrc1_c1_byte"; then
        printf 'c1_row_has_no_c1_byte\t%s\n' 'no'
    else
        printf 'c1_row_has_no_c1_byte\t%s\n' 'yes'
    fi
}
