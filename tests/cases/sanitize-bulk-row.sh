#!/usr/bin/env bash
# tests/cases/sanitize-bulk-row.sh — RED-phase test for `_tmuxai_sanitize_
# bulk_row` in scripts/lib.sh, the new defence-in-depth sweep
# scripts/list-agents.sh now runs over every field of a pane's row at the
# point it assembles that row (owner direction, 2026-09-23: enforce, in
# this codebase, the guarantee that six of the lister's bulk-listed fields
# currently get only from tmux's own input validation — a fact MEASURED
# true against the installed tmux, per scripts/list-agents.sh's own
# comments, but not specified anywhere and not enforced by anything this
# plugin controls). A NEW file, added alongside
# tests/cases/sanitize-field-eight-bit-control.sh rather than editing it —
# existing test files are immutable in this project without the owner's
# explicit sign-off, and none was sought here.
#
# Why this sweep is its own function, tested on its own, rather than folded
# into filter_valid_rows or render_row: those two already
# have their own tests asserting a row's fields survive byte-for-byte, in
# particular tests/cases/filter-valid-rows-hostile-titles.sh on multi-byte
# text, embedded spaces and a literal pipe character in a title — none of
# it a control byte. `_tmuxai_sanitize_field`'s own stripping is
# conditional on the active locale (that function's own comment,
# scripts/lib.sh), so folding this sweep into one of those pure functions
# would make their existing byte-identity assertions start depending on the
# ambient locale, where today they do not: unaffected under the UTF-8
# locale those tests run under, but silently broken under a non-UTF-8 one,
# for a reason unrelated to what either function is meant to validate.
# Applying the sweep in its own function, called once by
# scripts/list-agents.sh where it assembles each row, avoids coupling any
# existing pure function's test outcomes to locale.
#
# Contract pinned here (`_tmuxai_sanitize_bulk_row` in scripts/lib.sh):
# takes PANE_REF AGENT SESSION WINDOW PANE TITLE PATH as seven positional
# arguments, in that order, and writes them back tab-separated in the same
# order, each individually passed through `_tmuxai_sanitize_field`.
#
#   - every ASCII C0 control byte (including ESC, the byte that opens an
#     ANSI escape sequence) and DEL must be stripped from every one of the
#     seven fields, not merely a subset — this is the "regardless of what
#     tmux hands over" guarantee the owner asked for, so it is checked on
#     PANE_REF and PANE too, not only the four fields currently understood
#     to be free text, since the whole point of this sweep is to stop
#     relying on that understanding remaining correct forever;
#   - a clean row — plain ASCII fields, plus a non-ASCII (multi-byte)
#     session name and title — must come back byte-identical under a
#     UTF-8 locale: proof this sweep does not regress the ordinary case
#     rendered every tick;
#   - the output must still be exactly seven tab-separated fields in the
#     same order, so a caller piping this straight into render_row (as
#     scripts/list-agents.sh now does) still gets the shape render_row
#     requires.
#
# PROVEN TO HAVE TEETH: temporarily reverting `_tmuxai_sanitize_bulk_row`
# to pass each argument straight through unsanitised (`printf` echoing the
# raw arguments) was confirmed, by hand, to turn this file's hostile-row
# case from PASS to FAIL, with every other case in the suite still
# passing.
#
# Field values are neutral and synthetic — no real project, client or host
# name. Invokes no tmux, fzf or git, per specs/001-agent-status-popup/
# research.md R10.

_sbr_esc=$(printf '\033')
_sbr_cr=$(printf '\015')
_sbr_tab=$(printf '\011')
_sbr_del=$(printf '\177')

# Hostile row: every one of the seven fields carries a control byte,
# including the two (pane_ref, pane) documented as tmux fixed-shape
# identifiers needing no guard today — swept anyway, since that is exactly
# this function's "regardless of what tmux hands over" point.
_sbr_h_pane_ref=$(printf '%%1%s' "$_sbr_esc")
_sbr_h_agent=$(printf 'clau%sde' "$_sbr_cr")
_sbr_h_session=$(printf 'ali%sce' "$_sbr_tab")
_sbr_h_window=$(printf '1:mai%sn' "$_sbr_esc")
_sbr_h_pane=$(printf '1%s' "$_sbr_del")
_sbr_h_title=$(printf 'task%sone' "$_sbr_esc")
_sbr_h_path=$(printf '/work/ali%sce' "$_sbr_cr")

_sbr_h_pane_ref_clean='%1'
_sbr_h_agent_clean='claude'
_sbr_h_session_clean='alice'
_sbr_h_window_clean='1:main'
_sbr_h_pane_clean='1'
_sbr_h_title_clean='taskone'
_sbr_h_path_clean='/work/alice'

_sbr_hostile_expected=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' \
    "$_sbr_h_pane_ref_clean" "$_sbr_h_agent_clean" "$_sbr_h_session_clean" \
    "$_sbr_h_window_clean" "$_sbr_h_pane_clean" "$_sbr_h_title_clean" \
    "$_sbr_h_path_clean")

# Clean row: plain ASCII plus a non-ASCII (multi-byte) session name and
# title. Must survive byte-identical under a UTF-8 locale.
_sbr_c_pane_ref='%2'
_sbr_c_agent='pi'
_sbr_c_session='日本語-café'
_sbr_c_window='2:work'
_sbr_c_pane='3'
_sbr_c_title='🚀 launch summary'
_sbr_c_path='/srv/apps/relay/workdir'

_sbr_clean_expected=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' \
    "$_sbr_c_pane_ref" "$_sbr_c_agent" "$_sbr_c_session" "$_sbr_c_window" \
    "$_sbr_c_pane" "$_sbr_c_title" "$_sbr_c_path")

expected() {
    printf 'hostile_row\t%s\n' "$_sbr_hostile_expected"
    printf 'hostile_field_count\t%s\n' 7
    printf 'clean_row_utf8\t%s\n' "$_sbr_clean_expected"
}

actual() {
    local hostile_out clean_out field_count

    hostile_out=$(_tmuxai_sanitize_bulk_row \
        "$_sbr_h_pane_ref" "$_sbr_h_agent" "$_sbr_h_session" \
        "$_sbr_h_window" "$_sbr_h_pane" "$_sbr_h_title" "$_sbr_h_path")
    printf 'hostile_row\t%s\n' "$hostile_out"

    field_count=$(printf '%s' "$hostile_out" | awk -F'\t' '{ print NF }')
    printf 'hostile_field_count\t%s\n' "$field_count"

    clean_out=$(LC_ALL='C.utf8' _tmuxai_sanitize_bulk_row \
        "$_sbr_c_pane_ref" "$_sbr_c_agent" "$_sbr_c_session" \
        "$_sbr_c_window" "$_sbr_c_pane" "$_sbr_c_title" "$_sbr_c_path")
    printf 'clean_row_utf8\t%s\n' "$clean_out"
}
