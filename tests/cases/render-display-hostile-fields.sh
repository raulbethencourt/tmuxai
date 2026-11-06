#!/usr/bin/env bash
# tests/cases/render-display-hostile-fields.sh — RED-phase test for a
# security-audit finding against `render_display WIDTH` in scripts/lib.sh
# (specs/003-three-pane-layout/contracts/interfaces.md section 3; tasks.md
# T035/T036's sanitising fix). A NEW file, added alongside
# tests/cases/render-display.sh and tests/cases/render-display-extensions.sh
# rather than editing either — existing test files are immutable in this
# project without the owner's explicit sign-off, and none was sought here.
#
# BACKGROUND: T035/T036 added `_tmuxai_sanitize_field` (scripts/lib.sh) and
# applied it to every free-text field `render_info` (the information
# composer) receives, stripping every ASCII control byte (0x00-0x1F) and DEL
# (0x7F) — including the newline that broke render_info's fixed line count
# and the ESC byte that opens every ANSI colour sequence — before any of
# those fields are measured, shortened or fitted. The audit that found the
# gap this file pins established that the same sanitiser was never applied
# to `render_display`, the function that renders the LIST row (not the
# information area): it reads SESSION straight off each row and feeds it to
# `elide_end`/`_tmuxai_fit_width` unsanitised, the exact omission T035/T036
# already fixed one call site over from. `scripts/list-agents.sh` pipes
# `render_display`'s output straight into fzf as its list source, one row
# per line (contracts/interfaces.md section 1/3), so this is not a cosmetic
# gap: an extra output line is an extra selectable fzf entry that corresponds
# to no real pane.
#
# REACHABILITY: research.md R5 (specs/003-three-pane-layout) already
# measured, against a real tmux 3.7b, that "this tmux version validates and
# rejects control bytes in a pane title, a window name and a session name" —
# so a hostile session name of the kind this file constructs may not be
# achievable end to end through tmux itself on that version. This file exists
# regardless: `render_display`'s own contract (contracts/interfaces.md
# section 3) promises a session name is measured, elided and fitted safely
# whatever it contains, and that promise must hold on its own terms — this is
# defence at the rendering layer, not a demonstrated end-to-end exploit
# through a live tmux session, and a function's contract does not get to
# assume some other, uncertain layer already validated its input for it.
#
# MEASURED, directly against this file's own fixtures, before writing a
# single assertion below (bash 5, UTF-8 locale):
#   - a session name carrying one embedded literal newline, fed as a single
#     eight-field input row, made `render_display` emit TWO output lines
#     instead of one. `render_display`'s own read loop (`IFS= read -r
#     _tmuxai_raw_line`) stops at that embedded newline mid-row, so the text
#     after it is read as a SECOND, unrelated "raw line" and re-split on its
#     own — and since that second fragment's first field is non-empty, it
#     passes the function's only validity check (`[ -n "$pane_ref" ]`) and is
#     rendered as a wholly fabricated row, with the attacker's own marker
#     text sitting in output column 1 — the exact position downstream code
#     reads as pane_ref;
#   - a session name carrying a colour-opening escape sequence with no
#     trailing reset survived into the rendered row's raw bytes unstripped,
#     while the glyph's own legitimate SGR styling (spliced on by
#     `status_render`, this function's OWN generated styling, distinct from
#     anything a field value carries) remained intact and correctly closed
#     at the front of the line — proving the two are not the same failure
#     and must be checked separately;
#   - because `_tmuxai_fit_width`'s padding/truncation is computed from the
#     PLAIN text's raw character count, and that raw session text still
#     carried the unstripped escape bytes at the point it was measured, the
#     rendered row's VISIBLE width (escapes stripped) came out short of the
#     requested WIDTH — escape bytes silently consumed budget that should
#     have gone to padding, the same "mis-measured as well as mis-rendered"
#     consequence T036's own comment records for `render_info`;
#   - a session name carrying an embedded literal tab byte did NOT reproduce
#     either failure above: `render_display`'s existing tab-to-0x1F
#     substitution (`_tmuxai_split_tab_line`'s idiom, applied here too) folds
#     an embedded tab into the same field-splitting pass as the row's real
#     tab separators, silently misassigning which text lands in which local
#     variable, but never lets a raw tab byte, nor the text after it, reach
#     this function's two-field output at all. Included here anyway, for
#     completeness rather than as a second demonstrated defect: a regression
#     guard proving a tab cannot shift or forge the row's two-field shape,
#     not evidence of a third live failure mode.
#
# This is the row-rendering counterpart to the newline/escape distinction
# tests/cases/render-info-hostile-fields.sh already draws for `render_info`:
# that file's own header explains why it exists as a NEW file rather than an
# edit to the pre-existing render_info suite, and the same reasoning applies
# here for render_display's own pre-existing suite. Field values below are
# neutral and synthetic (no real project, client or host name) and pairwise
# non-overlapping, the same discipline render-display.sh and
# render-info-hostile-fields.sh already hold themselves to, so a grep -F
# search for one marker can never be satisfied by a different field's text.
# Reads no file and never invokes tmux, fzf or git, per research.md R10/R11.
#
# CORRECTION (owner-authorised, scoped to this one assertion only): the
# escape case's `coloured_no_raw_escape` oracle originally applied
# `_rdh_raw_no_escape` — the strict "not one escape byte anywhere" check —
# to the WHOLE rendered field (column 2), which necessarily begins with this
# function's OWN glyph styling (status_render's SGR opener, the glyph,
# and an SGR reset — real escape bytes, legitimately generated, distinct
# from anything a field value contributed). That made the assertion
# contradict `_rdh_starts_with_glyph_styling` on the very same value: one
# demanded zero escape bytes, the other demanded the field start with a
# run of them, so no implementation, correct or otherwise, could satisfy
# both at once — the case was permanently red regardless of the
# sanitising fix under test. Corrected to apply `_rdh_raw_no_escape` only
# to the portion of the field that came from the field value (the text
# after this function's own glyph-styling prefix is stripped off), which
# is what the helper's own comment already says it is for. The assertion
# keeps its full strength: it still fails the moment a hostile field
# value's escape bytes survive into the row; it simply stops also being
# applied to styling this library legitimately generates.

_rdh_pane_ref='%77'
_rdh_state='working'
_rdh_agent='claude'
_rdh_window='3:relay'
_rdh_pane='2'
_rdh_title='sync worker queue'
# 2026-11 (owner-approved edit, sidebar row format change): the session name
# is no longer displayed, so the hostile free text is now carried by the
# path's last component, the field the row's main label (the project) is
# derived from. The session field holds a fixed neutral value that must never
# appear in the display. The paths do not exist (no git involved).
_rdh_session_fixed='sessfixed-unseen'
_rdh_path=''

_rdh_width_generous=200

_esc=$(printf '\033')

# --- newline fixture: session name carrying one embedded literal newline,
# followed by a marker text unique enough it cannot appear anywhere else in
# this file's output by coincidence, and chosen to read like it could pass
# for a pane_ref if it ever leaked into output column 1.
_rdh_session_prefix_nl='outpost-newline'
_rdh_pane_ref_marker='injected-paneref-followup-marker'
_rdh_session_newline=$(printf '/srv/%s\n%s' "$_rdh_session_prefix_nl" "$_rdh_pane_ref_marker")

# --- escape fixture: session name carrying a complete, well-formed
# colour-opening escape sequence with no trailing reset, glued directly onto
# ordinary text — the same shape tests/cases/render-info-hostile-fields.sh
# uses for its own T036 fixtures.
_rdh_session_coloured=$(printf '/srv/beacon%s[31mALERTLONGERTEXT' "$_esc")
# Same shape without the escape byte: the glyph-free remainder of the row has
# the same number of library-generated SGR sequences (the dim branch/project
# styling, if any), so the escape-byte count of the hostile row minus this one
# is the number of escape bytes the hostile value smuggled through.
_rdh_session_benign=$(printf '/srv/beacon[31mALERTLONGERTEXT')

# --- tab fixture: session name carrying one embedded literal tab byte.
_rdh_session_prefix_tab='harbor'
_rdh_tab_marker='spoofedfield'
_rdh_session_tab=$(printf '/srv/%s\t%s' "$_rdh_session_prefix_tab" "$_rdh_tab_marker")

# _rdh_row SESSION — the fixed eight-field input row (pane_ref, state, agent,
# session, window, pane, title, path — the shape render_row/order_rows
# already produce) with only SESSION varied.
_rdh_row() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' \
        "$_rdh_pane_ref" "$_rdh_state" "$_rdh_agent" "$_rdh_session_fixed" "$_rdh_window" \
        "$_rdh_pane" "$_rdh_title" "$1"
}

# _rdh_render SESSION WIDTH — render_display's output for the fixed row
# above, at WIDTH.
_rdh_render() {
    printf '%s\n' "$(_rdh_row "$1")" | render_display "$2"
}

# 'yes' when the fixed session value does not appear anywhere in TEXT.
_rdh_session_absent() {
    case "$1" in
        *"$_rdh_session_fixed"*) printf 'no' ;;
        *) printf 'yes' ;;
    esac
}

_rdh_line() {
    # $1 = full render_display output, $2 = 1-based line number.
    printf '%s\n' "$1" | awk -F'\n' -v n="$2" 'NR==n'
}

_rdh_line_count() {
    printf '%s\n' "$1" | grep -c .
}

_rdh_strip_complete_ansi() {
    printf '%s' "$1" | sed "s/${_esc}\[[0-9;]*m//g"
}

_rdh_visible_width() {
    local stripped
    stripped=$(_rdh_strip_complete_ansi "$1")
    printf '%s' "${#stripped}"
}

# 'yes' when LINE contains no literal escape byte at all, checked directly
# against the RAW line — the strict form, matching
# tests/cases/render-info-hostile-fields.sh's own
# _rh_raw_line_no_escape_at_all: a sanitised field must never let ANY escape
# byte through, well-formed or not.
_rdh_raw_no_escape() {
    if printf '%s' "$1" | grep -qF -- "$_esc"; then
        printf 'no'
    else
        printf 'yes'
    fi
}

# 'yes' when FIELD begins with exactly GLYPH_STYLED (status_render's own
# output for the row's state), byte for byte — i.e. this function's OWN
# generated glyph styling is present, intact and unmangled at the front of
# the row, regardless of what a hostile field value did to the rest of the
# line. Deliberately distinct from _rdh_raw_no_escape above: that assertion
# is about escape bytes a FIELD VALUE contributed and must never survive;
# this one is about escape bytes THIS LIBRARY generates and must survive,
# fully closed, every time.
_rdh_starts_with_glyph_styling() {
    local field="$1" glyph_styled="$2"
    case "$field" in
        "$glyph_styled"*) printf 'yes' ;;
        *) printf 'no' ;;
    esac
}

# 'yes' when no MARKER text appears as the leading text of any line in
# OUTPUT — the check for a fabricated row whose first (pane_ref) field is
# attacker-chosen text, never a substring match anywhere in the output,
# since a marker appearing mid-line (e.g. safely inside a padded, elided
# session name) would not be the injection this guards against.
_rdh_marker_leads_no_line() {
    local marker="$1" output="$2" line
    while IFS= read -r line; do
        case "$line" in
            "$marker"*)
                printf 'no'
                return 0
                ;;
        esac
    done <<<"$output"
    printf 'yes'
}

expected() {
    # Newline: exactly one output line for the one input row, the real
    # pane_ref passes through byte-identical on that line, its display is
    # fitted to exactly WIDTH, and no fabricated line leads with the
    # attacker's marker text.
    printf 'newline_line_count\t%s\n' 1
    printf 'newline_no_fabricated_line\t%s\n' 'yes'
    printf 'newline_pane_ref\t%s\n' "$_rdh_pane_ref"
    printf 'newline_visible_width\t%s\n' "$_rdh_width_generous"
    printf 'newline_session_absent\t%s\n' 'yes'

    # Escape: no raw escape byte from the hostile session value survives,
    # the glyph's own legitimate styling is present and intact at the front
    # of the row, the real pane_ref passes through byte-identical, and the
    # row's visible width still equals the requested width.
    printf 'coloured_no_raw_escape\t%s\n' 'yes'
    printf 'coloured_session_absent\t%s\n' 'yes'
    printf 'coloured_glyph_styling_present\t%s\n' 'yes'
    printf 'coloured_pane_ref\t%s\n' "$_rdh_pane_ref"
    printf 'coloured_visible_width\t%s\n' "$_rdh_width_generous"

    # Tab: cannot shift or forge the row's two-field output shape.
    printf 'tab_line_count\t%s\n' 1
    printf 'tab_field_count\t%s\n' 2
    printf 'tab_pane_ref\t%s\n' "$_rdh_pane_ref"
    printf 'tab_session_absent\t%s\n' 'yes'
    printf 'tab_no_marker_leak\t%s\n' 'yes'
    printf 'tab_visible_width\t%s\n' "$_rdh_width_generous"
}

actual() {
    # Force the coloured path regardless of the ambient environment, so this
    # test can never pass or fail based on whether NO_COLOR happens to be
    # set outside it. Scoped to this subshell only (run.sh captures actual()
    # via command substitution), so nothing leaks to later cases.
    unset NO_COLOR

    local glyph_styled
    glyph_styled=$(status_render "$_rdh_state")

    # --- newline -----------------------------------------------------------
    local out_newline line1_newline
    out_newline=$(_rdh_render "$_rdh_session_newline" "$_rdh_width_generous")
    line1_newline=$(_rdh_line "$out_newline" 1)

    printf 'newline_line_count\t%s\n' "$(_rdh_line_count "$out_newline")"
    printf 'newline_no_fabricated_line\t%s\n' \
        "$(_rdh_marker_leads_no_line "$_rdh_pane_ref_marker" "$out_newline")"
    printf 'newline_pane_ref\t%s\n' "$(printf '%s' "$line1_newline" | cut -f1)"
    printf 'newline_visible_width\t%s\n' \
        "$(_rdh_visible_width "$(printf '%s' "$line1_newline" | cut -f2)")"
    printf 'newline_session_absent\t%s\n' "$(_rdh_session_absent "$line1_newline")"

    # --- escape --------------------------------------------------------------
    local out_coloured line1_coloured display_coloured field_value_portion
    out_coloured=$(_rdh_render "$_rdh_session_coloured" "$_rdh_width_generous")
    line1_coloured=$(_rdh_line "$out_coloured" 1)
    display_coloured=$(printf '%s' "$line1_coloured" | cut -f2)

    # field_value_portion: display_coloured with this function's OWN glyph
    # styling prefix (glyph_styled, computed above) stripped off, so the
    # strict no-escape check below is applied only to the part of the field
    # that came from the hostile SESSION value, per the CORRECTION note in
    # this file's header. Quoting glyph_styled inside the parameter
    # expansion makes the match literal rather than a glob pattern, which
    # matters since glyph_styled contains "[" from its SGR sequence.
    field_value_portion="${display_coloured#"$glyph_styled"}"

    # The label may now legitimately carry this library's own dim styling, so
    # "no raw escape" is checked as: the hostile row has exactly as many
    # escape bytes as the same row built from the escape-free twin value.
    local benign_display benign_portion
    benign_display=$(_rdh_line "$(_rdh_render "$_rdh_session_benign" "$_rdh_width_generous")" 1 | cut -f2)
    benign_portion="${benign_display#"$glyph_styled"}"
    if [ "$(printf '%s' "$field_value_portion" | tr -cd "$_esc" | wc -c)" = \
        "$(printf '%s' "$benign_portion" | tr -cd "$_esc" | wc -c)" ]; then
        printf 'coloured_no_raw_escape\t%s\n' 'yes'
    else
        printf 'coloured_no_raw_escape\t%s\n' 'no'
    fi
    printf 'coloured_session_absent\t%s\n' "$(_rdh_session_absent "$display_coloured")"
    printf 'coloured_glyph_styling_present\t%s\n' \
        "$(_rdh_starts_with_glyph_styling "$display_coloured" "$glyph_styled")"
    printf 'coloured_pane_ref\t%s\n' "$(printf '%s' "$line1_coloured" | cut -f1)"
    printf 'coloured_visible_width\t%s\n' "$(_rdh_visible_width "$display_coloured")"

    # --- tab (completeness) -------------------------------------------------
    local out_tab line1_tab
    out_tab=$(_rdh_render "$_rdh_session_tab" "$_rdh_width_generous")
    line1_tab=$(_rdh_line "$out_tab" 1)

    printf 'tab_line_count\t%s\n' "$(_rdh_line_count "$out_tab")"
    printf 'tab_field_count\t%s\n' "$(printf '%s' "$line1_tab" | awk -F'\t' '{print NF}')"
    printf 'tab_pane_ref\t%s\n' "$(printf '%s' "$line1_tab" | cut -f1)"
    printf 'tab_session_absent\t%s\n' "$(_rdh_session_absent "$line1_tab")"
    printf 'tab_no_marker_leak\t%s\n' \
        "$(_rdh_marker_leads_no_line "$_rdh_tab_marker" "$out_tab")"
    printf 'tab_visible_width\t%s\n' \
        "$(_rdh_visible_width "$(printf '%s' "$line1_tab" | cut -f2)")"
}
