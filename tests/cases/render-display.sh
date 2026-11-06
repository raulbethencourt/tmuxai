#!/usr/bin/env bash
# tests/cases/render-display.sh — T008: `render_display WIDTH`'s narrowed
# two-field contract (contracts/interfaces.md section 3, research.md R6,
# FR-003/FR-004/FR-005), rewritten in place under the owner's explicit,
# scoped authorisation recorded at specs/003-three-pane-layout/tasks.md's
# T001 (research.md's "Notes for the owner" item 2).
#
# REWRITE (authorised edit, not a relaxation): the prior version of this
# file asserted that a list row's `display` field carries a title, drawn
# from the five-column contract specs/002-popup-visual-redesign built.
# FR-003 deletes that contract outright: a list row now shows exactly the
# status glyph and the session name, never a title, working directory,
# pane index or window locator, at any width. What this file asserts is
# rewritten to match — the glyph is reserved first, exactly
# `cell_width(glyph) + 1` cells (the glyph itself plus one separating
# space), and the session name receives whatever budget remains, shortened
# with `elide_end` down to nothing before the glyph is ever touched
# (FR-004/FR-005). The finer-grained elision behaviour as WIDTH narrows —
# and the width-1 "glyph alone" invariant — is exercised in
# tests/cases/render-display-extensions.sh (T009) instead of here, matching
# this file's own long-standing division of labour: this file proves the
# row's basic two-field shape, the exact reservation arithmetic, the
# tolerant-WIDTH fallback and the colour-safety properties; the extensions
# file proves how the content degrades across the full width range.
#
# KEPT UNCHANGED FROM THE PRIOR VERSION, because these were already correct
# and remain correct under the new contract:
#   - exactly two tab-separated fields come out, never more, never fewer;
#   - pane_ref (column 1) passes through byte-identical, because every
#     later story's cursor tracking, preview binding and jump depend on it;
#   - an absent, zero, negative or non-numeric WIDTH falls back to a
#     built-in default rather than erroring (contracts/interfaces.md
#     section 3's tolerant-input rule);
#   - WIDTH means VISIBLE width: the number of characters a viewer actually
#     sees, with every ANSI escape sequence excluded from the count, so a
#     coloured row shows exactly as much content as an uncoloured row of
#     the same width would;
#   - no escape sequence is ever left severed, and styling is always
#     closed by the end of the row — the defect this file's own header has
#     recorded since 002 (colour applied before the text is measured or
#     truncated can cut inside "\033[NNm" or drop the trailing reset,
#     letting colour bleed into whatever fzf draws next). This has not
#     bitten yet only because the escapes currently sit at the very start
#     of the row; this feature keeps them there (the glyph is still first),
#     so the same narrow-width check that caught it once keeps guarding it.
#
# This test deliberately does not pin any exact escape byte sequence: that
# would teach nothing about correctness and would break on any reasonable
# recolouring. It asserts properties (visible width is exact; no escape is
# ever severed; styling is always closed) that stay true however the
# colours are chosen, plus one exact-string check of the reservation
# formula itself (session elision), computed independently here from
# `elide_end`'s own documented formula, not copied from a literal the
# implementation is also expected to produce. Where visible width needs
# measuring, escape sequences are stripped first and what remains is
# counted — this test's own oracle stays independent of render_display's
# own (currently ANSI-unaware) measurement.
#
# NO_COLOR is explicitly unset for the narrow-width property checks below
# so that a colour-suppressing environment can never hide the defect this
# test exists to catch; this only affects the subshell run.sh evaluates
# actual() in (command substitution), so it never leaks into the rest of
# the suite.
#
# Session names are neutral, synthetic values — never a real project or
# client name. Row A's session name carries a multi-byte character
# ("café-relay") so the same multi-byte-survives-elision coverage the
# prior version exercised via a multi-byte title is preserved, now against
# the field that actually determines the display's content; row B's
# carries an embedded space ("session two"), the same "carry special
# characters through unmangled" coverage the prior version's title fixture
# exercised. Rows are built inline, with neutral synthetic session/path/
# title values, rather than piped through render_row, so this test's own
# oracle stays independent of any other function under test.
#
# Reads no file and never invokes tmux or fzf, per research.md R10.
#
# 2026-11 (owner-approved edit, sidebar row format change): the row now shows
# the PROJECT (last component of the path, here a non-existent directory so
# no git is involved) instead of the session name, which is no longer shown
# at all. The multi-byte and embedded-space fixtures moved from the session
# field to the path's last component; the exact-string, visible-width,
# severed-escape, closed-styling and tolerant-WIDTH checks are unchanged. The
# session names are now neutral values that must be absent from the display.

# Row A: eight fields, session name contains a multi-byte character
# (U+00E9, "é"), state "working" (status_render's SGR code 36 — an "open"
# colour code, not "0", so the narrow-width checks below can actually force
# truncation into it). Title and path are deliberately unrelated text, kept
# only to prove they never leak into the display field under the new
# contract.
_row_a=$'%60\tworking\tclaude\tsessione-a\t1:agent\t1\t✳ export report\t/home/user/projects/café-relay'
# Row B: eight fields, session name contains a literal space.
_row_b=$'%61\twaiting\tpi\tsessione-b\t2:zsh\t3\ttail -f app.log | ccze -A\t/home/user/projects/project two'

_input=$(printf '%s\n' "$_row_a" "$_row_b")

# _test_strip_ansi STR — writes STR with every complete "\033[<params>m"
# escape sequence removed. This test's own, independent oracle for "visible
# width": it must not share logic with whatever render_display/cell_width
# do internally, or a bug in one would go uncaught by the other.
_test_strip_ansi() {
    local esc
    esc=$(printf '\033')
    printf '%s' "$1" | sed "s/${esc}\[[0-9;]*m//g"
}

# _test_visible_width STR — character count of STR with escape sequences
# excluded from the count.
_test_visible_width() {
    local stripped
    stripped=$(_test_strip_ansi "$1")
    printf '%s' "${#stripped}"
}

# _test_no_severed_escape STR — 'yes' when no bare/partial escape byte
# remains once every COMPLETE escape sequence has been stripped out (i.e.
# truncation never cut inside one), 'no' otherwise.
_test_no_severed_escape() {
    local esc stripped
    esc=$(printf '\033')
    stripped=$(_test_strip_ansi "$1")
    if printf '%s' "$stripped" | grep -qF "$esc"; then
        printf 'no'
    else
        printf 'yes'
    fi
}

# _test_styling_closed STR — walks every complete SGR escape code in STR in
# order; any code other than a reset ("\033[0m" or "\033[m") opens styling,
# a reset closes it. Writes 'yes' when styling is not left open by the end
# of STR (safe: nothing bleeds into whatever is drawn next), 'no' when it
# is left open (the bleed defect this test guards against).
_test_styling_closed() {
    local esc codes code open
    esc=$(printf '\033')
    codes=$(printf '%s' "$1" | grep -oE "${esc}\[[0-9;]*m")
    open=0
    while IFS= read -r code; do
        [ -n "$code" ] || continue
        if [ "$code" = "${esc}[0m" ] || [ "$code" = "${esc}[m" ]; then
            open=0
        else
            open=1
        fi
    done <<<"$codes"
    if [ "$open" -eq 0 ]; then
        printf 'yes'
    else
        printf 'no'
    fi
}

expected() {
    printf 'line_count\t%s\n' 2

    printf 'row_a_field_count\t%s\n' 2
    printf 'row_b_field_count\t%s\n' 2

    printf 'row_a_pane_ref\t%s\n' '%60'
    printf 'row_b_pane_ref\t%s\n' '%61'

    printf 'row_a_display_has_project\t%s\n' 'yes'
    printf 'row_b_display_has_project\t%s\n' 'yes'
    printf 'row_a_display_has_session\t%s\n' 'no'
    printf 'row_b_display_has_session\t%s\n' 'no'
    printf 'row_a_display_has_title\t%s\n' 'no'
    printf 'row_b_display_has_title\t%s\n' 'no'

    printf 'row_a_visible_width_generous\t%s\n' 100
    printf 'row_b_visible_width_generous\t%s\n' 100

    printf 'row_a_reservation_formula\t%s\n' '▶ café-…'

    printf 'row_a_visible_width_narrow\t%s\n' 7
    printf 'row_a_no_severed_escape_narrow\t%s\n' 'yes'
    printf 'row_a_styling_closed_narrow\t%s\n' 'yes'

    printf 'fallback_absent_ok\t%s\n' 'yes'
    printf 'fallback_absent_field_count\t%s\n' 2
    printf 'fallback_absent_pane_ref\t%s\n' '%60'

    printf 'fallback_zero_ok\t%s\n' 'yes'
    printf 'fallback_negative_ok\t%s\n' 'yes'
    printf 'fallback_nonnumeric_ok\t%s\n' 'yes'
}

actual() {
    # Force the coloured path regardless of the ambient environment, so
    # this test can never pass or fail based on whether NO_COLOR happens to
    # be set outside it. Scoped to this subshell only (run.sh captures
    # actual() via command substitution), so nothing leaks to later cases.
    unset NO_COLOR

    local out_generous out_narrow out_reservation out_absent out_zero out_negative out_nonnumeric
    local line_a line_b
    local rc

    out_generous=$(printf '%s\n' "$_input" | render_display 100)
    line_a=$(printf '%s\n' "$out_generous" | awk -F'\t' 'NR==1')
    line_b=$(printf '%s\n' "$out_generous" | awk -F'\t' 'NR==2')

    printf 'line_count\t%s\n' "$(printf '%s\n' "$out_generous" | grep -c .)"

    printf 'row_a_field_count\t%s\n' "$(printf '%s' "$line_a" | awk -F'\t' '{print NF}')"
    printf 'row_b_field_count\t%s\n' "$(printf '%s' "$line_b" | awk -F'\t' '{print NF}')"

    printf 'row_a_pane_ref\t%s\n' "$(printf '%s' "$line_a" | awk -F'\t' '{print $1}')"
    printf 'row_b_pane_ref\t%s\n' "$(printf '%s' "$line_b" | awk -F'\t' '{print $1}')"

    if printf '%s' "$line_a" | awk -F'\t' '{print $2}' | grep -qF 'café-relay'; then
        printf 'row_a_display_has_project\t%s\n' 'yes'
    else
        printf 'row_a_display_has_project\t%s\n' 'no'
    fi
    if printf '%s' "$line_b" | awk -F'\t' '{print $2}' | grep -qF 'project two'; then
        printf 'row_b_display_has_project\t%s\n' 'yes'
    else
        printf 'row_b_display_has_project\t%s\n' 'no'
    fi
    if printf '%s' "$line_a" | awk -F'\t' '{print $2}' | grep -qF 'sessione-a'; then
        printf 'row_a_display_has_session\t%s\n' 'yes'
    else
        printf 'row_a_display_has_session\t%s\n' 'no'
    fi
    if printf '%s' "$line_b" | awk -F'\t' '{print $2}' | grep -qF 'sessione-b'; then
        printf 'row_b_display_has_session\t%s\n' 'yes'
    else
        printf 'row_b_display_has_session\t%s\n' 'no'
    fi
    if printf '%s' "$line_a" | awk -F'\t' '{print $2}' | grep -qF 'export report'; then
        printf 'row_a_display_has_title\t%s\n' 'yes'
    else
        printf 'row_a_display_has_title\t%s\n' 'no'
    fi
    if printf '%s' "$line_b" | awk -F'\t' '{print $2}' | grep -qF 'app.log'; then
        printf 'row_b_display_has_title\t%s\n' 'yes'
    else
        printf 'row_b_display_has_title\t%s\n' 'no'
    fi

    local disp_a disp_b
    disp_a=$(printf '%s' "$line_a" | awk -F'\t' '{print $2}')
    disp_b=$(printf '%s' "$line_b" | awk -F'\t' '{print $2}')
    printf 'row_a_visible_width_generous\t%s\n' "$(_test_visible_width "$disp_a")"
    printf 'row_b_visible_width_generous\t%s\n' "$(_test_visible_width "$disp_b")"

    # Reservation formula (FR-004/FR-005): exactly cell_width(glyph) + 1
    # reserved for the glyph and its separating space; the session name
    # gets whatever remains, elided with elide_end. At WIDTH 8, row A's
    # 10-character project name ("café-relay", the last component of its
    # path; the session name is no longer shown) cannot fit in the 6 cells
    # left after the glyph (1 cell) and its separator (1 cell), so it is
    # elided to its own leading 5 characters plus one ellipsis.
    out_reservation=$(printf '%s\n' "$_row_a" | render_display 8)
    local disp_a_reservation
    disp_a_reservation=$(printf '%s\n' "$out_reservation" | awk -F'\t' '{print $2}')
    printf 'row_a_reservation_formula\t%s\n' "$(_test_strip_ansi "$disp_a_reservation")"

    # Width 7 is narrow enough to force truncation, and lands squarely
    # inside row A's own status-colour escape sequences: status_render's
    # "working" glyph token is exactly 10 characters counting escape bytes
    # ("\033[36m" = 5, one glyph character, "\033[0m" = 4), so a width of 7
    # cuts after the open code and the glyph, midway through the reset
    # sequence's own two-character remainder ("[0m"). That is precisely the
    # failure mode under test: a naive raw-index truncation both severs the
    # reset escape and leaves colour 36 open with nothing to close it. This
    # reasoning depends only on the glyph's own escape wrapping, unaffected
    # by removing title/path/window:pane from the row.
    out_narrow=$(printf '%s\n' "$_row_a" | render_display 7)
    local disp_a_narrow
    disp_a_narrow=$(printf '%s\n' "$out_narrow" | awk -F'\t' '{print $2}')
    printf 'row_a_visible_width_narrow\t%s\n' "$(_test_visible_width "$disp_a_narrow")"
    printf 'row_a_no_severed_escape_narrow\t%s\n' "$(_test_no_severed_escape "$disp_a_narrow")"
    printf 'row_a_styling_closed_narrow\t%s\n' "$(_test_styling_closed "$disp_a_narrow")"

    out_absent=$(printf '%s\n' "$_row_a" | render_display)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'fallback_absent_ok\t%s\n' 'yes'
    else
        printf 'fallback_absent_ok\t%s\n' 'no'
    fi
    printf 'fallback_absent_field_count\t%s\n' "$(printf '%s' "$out_absent" | awk -F'\t' '{print NF}')"
    printf 'fallback_absent_pane_ref\t%s\n' "$(printf '%s' "$out_absent" | awk -F'\t' '{print $1}')"

    out_zero=$(printf '%s\n' "$_row_a" | render_display 0)
    rc=$?
    if [ "$rc" -eq 0 ] && [ "$(printf '%s' "$out_zero" | awk -F'\t' '{print NF}')" = 2 ] \
        && [ "$(printf '%s' "$out_zero" | awk -F'\t' '{print $1}')" = '%60' ]; then
        printf 'fallback_zero_ok\t%s\n' 'yes'
    else
        printf 'fallback_zero_ok\t%s\n' 'no'
    fi

    out_negative=$(printf '%s\n' "$_row_a" | render_display -3)
    rc=$?
    if [ "$rc" -eq 0 ] && [ "$(printf '%s' "$out_negative" | awk -F'\t' '{print NF}')" = 2 ] \
        && [ "$(printf '%s' "$out_negative" | awk -F'\t' '{print $1}')" = '%60' ]; then
        printf 'fallback_negative_ok\t%s\n' 'yes'
    else
        printf 'fallback_negative_ok\t%s\n' 'no'
    fi

    out_nonnumeric=$(printf '%s\n' "$_row_a" | render_display abc)
    rc=$?
    if [ "$rc" -eq 0 ] && [ "$(printf '%s' "$out_nonnumeric" | awk -F'\t' '{print NF}')" = 2 ] \
        && [ "$(printf '%s' "$out_nonnumeric" | awk -F'\t' '{print $1}')" = '%60' ]; then
        printf 'fallback_nonnumeric_ok\t%s\n' 'yes'
    else
        printf 'fallback_nonnumeric_ok\t%s\n' 'no'
    fi
}
