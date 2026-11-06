#!/usr/bin/env bash
# tests/cases/render-display-extensions.sh — T009: `render_display`'s
# width-range behaviour under FR-003/FR-004/FR-005's narrowed two-field
# contract (contracts/interfaces.md section 3, research.md R6), rewritten
# in place under the owner's explicit, scoped authorisation recorded at
# specs/003-three-pane-layout/tasks.md's T001 (research.md's "Notes for
# the owner" item 2).
#
# REWRITE (authorised edit, not a relaxation): the prior version of Part A
# below asserted the Column Priority Order data-model.md built for 002's
# five-column row — session dropped first, then the window:pane locator,
# both before title/path were ever shortened. FR-003 deletes that
# mechanism outright: a list row's `display` field now carries only the
# status glyph and the (possibly elided) session name, so there is no
# column left to drop before another. Part A is rewritten around the
# mechanism that replaces it: the session name alone is progressively
# elided (elide_end) as WIDTH narrows, all the way down to a WIDTH of 1,
# where the status glyph alone survives — the same "nothing survives
# narrower than the glyph" invariant the prior version already proved
# (`render_display`'s output at width 1 equals `status_render`'s own
# output), now trivially true, since there is nothing left to drop before
# the glyph even at a generous width.
#
# PART A — Session Elision (FR-004/FR-005, contracts/interfaces.md
# section 3): as WIDTH narrows, the session name is shortened with
# `elide_end`, keeping its recognisable leading text, down to nothing —
# never dropped as a whole column the way the prior contract's session
# field once was. The status glyph is never dropped at all, at any width.
#
# This is asserted by rendering ONE fixed row at three widths and checking
# presence/absence of the session name's OWN VALUE (in full, or as a
# leading substring) in the output, never a pinned whole-string — the
# exact separator and padding stay free to change; the elision behaviour
# is the contract under test. The window:pane locator, the title and the
# path are also checked absent at every width tested, as a standing
# regression guard: FR-003 says these are never assembled into the
# display field again, "regardless of width," and that is exactly what
# would silently break if this feature's rewrite were ever partially
# reverted.
#
# WIDTHS ARE DERIVED, NOT GUESSED: rather than hand-computing
# render_display's internal separator format (an implementation detail
# this test must not depend on, since only the elision behaviour is the
# contract), this file binary-searches, against render_display itself,
# for the minimal WIDTH at which the session name first appears in full,
# unelided — using the row's own actual session text as the search
# needle. That threshold (T_full), together with WIDTH 1 (the narrowest
# render_display accepts before falling back to its built-in default, per
# contracts/interfaces.md section 3's tolerant-input rule) and a generous
# width one search-bound above T_full, gives three widths derived purely
# from what THIS row's session name actually needs, with no assumption
# about how the glyph and session are joined internally.
#
# This is not tautological: the search only ever establishes WHEN the
# session's own full text appears or disappears. Whether the text that
# remains one cell below T_full is a genuine leading substring of the
# session name (elide_end's own "keep the beginning" rule) — the actual
# elision claim — is checked separately below and is a real assertion
# that a rewrite eliding from the wrong end, or dropping the session as a
# whole column instead of shortening it, would fail.
#
# PART B — REMOVED (code review, 2026-09-23; matches scripts/lib.sh's own
# `group_rows — REMOVED` comment): this file used to carry a second part
# here pinning `render_display`'s tolerance for a `#spacer:<session>`
# marker row, once produced by `group_rows` and rendered as a blank,
# glyph-less line. `group_rows` was removed with no replacement producer
# (specs/003-three-pane-layout/tasks.md T049), and the constitution forbids
# keeping an extension point once its only concrete use case is gone, so
# `render_display`'s own spacer-row branch was removed alongside it —
# nothing in this tree can still produce a row shaped like that, so there
# is nothing left for a Part B here to pin.
#
# 2026-11 (owner-approved edit, sidebar row format change): the elided text is
# now the PROJECT (the path's last component; the path here does not exist, so
# no git is involved), not the session name, which must be absent at every
# width. The needles' variable names keep their historical *_session_* names
# for the project; "real_session" is the tmux session field. The elision
# mechanism, the glyph-alone minimum width and the "no window:pane, title or
# full path" guards are unchanged.
#
# Rows are built inline with neutral, synthetic session/title/path values
# — no real project or client names. Reads no file and never invokes tmux
# or fzf, per research.md R10.

# ---------------------------------------------------------------------------
# Part A fixtures: one Agent Instance row, eight fields (pane_ref, state,
# agent, session, window, pane, title, path — the shape order_rows already
# produces). Field values are chosen to be pairwise non-overlapping
# substrings of one another (e.g. the path deliberately does NOT contain
# the session name), so a grep -F search for one field's value can never
# be satisfied by a different field's text appearing in the output.
_pri_session='sessunrelated'
_pri_project='projgamma'
_pri_project_head='proj'
_pri_window='4:editor'
_pri_pane='9'
_pri_winpane_token="${_pri_window}:${_pri_pane}"
_pri_title='refactor pipeline module'
_pri_path='/srv/apps/projgamma'
_pri_state='working'

_pri_row=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' \
    '%142' "$_pri_state" 'claude' "$_pri_session" "$_pri_window" \
    "$_pri_pane" "$_pri_title" "$_pri_path")

# _pri_display_for WIDTH — the display field (column 2) render_display
# writes for the fixed row above at WIDTH.
_pri_display_for() {
    printf '%s\n' "$_pri_row" | render_display "$1" | cut -f2
}

_pri_has_session_full() { _pri_display_for "$1" | grep -qF -- "$_pri_project"; }
_pri_has_session_head() { _pri_display_for "$1" | grep -qF -- "$_pri_project_head"; }
_pri_has_real_session() { _pri_display_for "$1" | grep -qF -- "$_pri_session"; }
_pri_has_winpane()      { _pri_display_for "$1" | grep -qF -- "$_pri_winpane_token"; }
_pri_has_title()        { _pri_display_for "$1" | grep -qF -- "$_pri_title"; }
_pri_has_path()          { _pri_display_for "$1" | grep -qF -- "$_pri_path"; }

# _pri_search_min_true PRED LO HI — binary search for the minimal WIDTH in
# (LO, HI] at which "PRED WIDTH" (a 0/1-exit predicate) first becomes true,
# given the precondition (established below) that PRED is false at LO and
# true at HI. The session name's presence in full is monotonic in WIDTH
# (wider never makes previously-shown text disappear), which is what makes
# this search well defined.
_pri_search_min_true() {
    local pred="$1" lo="$2" hi="$3" mid
    while [ $((hi - lo)) -gt 1 ]; do
        mid=$(((lo + hi) / 2))
        if "$pred" "$mid"; then
            hi="$mid"
        else
            lo="$mid"
        fi
    done
    printf '%s' "$hi"
}

# Search bounds: LO=1 is narrow enough that the session name cannot
# possibly appear in full (WIDTH 1 is reserved for the glyph alone, and
# the session name is several characters long). HI is derived from the
# row's own glyph and session lengths (via cell_width and
# _tmuxai_status_glyph_plain, the shared measurement primitives every
# function in this feature already uses) plus a fixed padding allowance
# well in excess of the one separating space between them — large enough
# that the session name is certainly present in full, without assuming
# the exact layout.
_pri_glyph_plain=$(_tmuxai_status_glyph_plain "$_pri_state")
_pri_hi=$(($(cell_width "$_pri_glyph_plain") + $(cell_width "$_pri_project") + 20))
_pri_lo=1

_pri_t_full=$(_pri_search_min_true _pri_has_session_full "$_pri_lo" "$_pri_hi")

# The three widths this test actually exercises, each chosen from what
# this row needs rather than picked arbitrarily:
#   WIDTH_GENEROUS  — the search's own upper bound: by construction wide
#                      enough for the session name, unelided.
#   WIDTH_ELIDED    — one cell narrower than the minimal width at which
#                      the session name is present in full: the narrowest
#                      width at which it is guaranteed to have been
#                      shortened, while still leaving enough budget for a
#                      real, non-empty leading fragment plus the ellipsis.
#   WIDTH_NARROWEST — 1 cell: the smallest width `render_display` accepts
#                      without falling back to its built-in default
#                      (contracts/interfaces.md section 3 reserves 0 and
#                      below for that fallback), used to check that the
#                      status glyph still survives when nothing else
#                      possibly can.
_pri_width_generous="$_pri_hi"
_pri_width_elided=$((_pri_t_full - 1))
_pri_width_narrowest=1

expected() {
    # Part A: generous width — the session name is present in full, and
    # none of the fields the prior contract once assembled (window:pane,
    # title, path) are ever present.
    printf 'generous_has_session_full\t%s\n' 'yes'
    printf 'generous_has_real_session\t%s\n' 'no'
    printf 'generous_has_winpane\t%s\n' 'no'
    printf 'generous_has_title\t%s\n' 'no'
    printf 'generous_has_path\t%s\n' 'no'

    # Elided width: the session name's full text no longer fits, but its
    # recognisable leading fragment survives (elide_end's own "keep the
    # beginning" rule) — never dropped as a whole column, and still no
    # window:pane, title or path.
    printf 'elided_has_session_full\t%s\n' 'no'
    printf 'elided_has_session_head\t%s\n' 'yes'
    printf 'elided_has_real_session\t%s\n' 'no'
    printf 'elided_has_winpane\t%s\n' 'no'
    printf 'elided_has_title\t%s\n' 'no'
    printf 'elided_has_path\t%s\n' 'no'

    # Narrowest width (1 cell): the status glyph alone survives — nothing
    # is ever narrower than the glyph, per contracts/interfaces.md
    # section 3's "the glyph is never dropped."
    printf 'narrowest_equals_status_render\t%s\n' 'yes'
    printf 'narrowest_has_session_head\t%s\n' 'no'
    printf 'narrowest_has_winpane\t%s\n' 'no'
    printf 'narrowest_has_title\t%s\n' 'no'
    printf 'narrowest_has_path\t%s\n' 'no'
}

actual() {
    # Force the coloured path so the glyph-survives check at the narrowest
    # width actually exercises status_render's SGR wrapping, matching how
    # render_display normally runs; scoped to this subshell only (run.sh
    # captures actual() via command substitution), so nothing leaks to
    # later cases.
    unset NO_COLOR

    if _pri_has_session_full "$_pri_width_generous"; then
        printf 'generous_has_session_full\t%s\n' 'yes'
    else
        printf 'generous_has_session_full\t%s\n' 'no'
    fi
    if _pri_has_real_session "$_pri_width_generous"; then
        printf 'generous_has_real_session\t%s\n' 'yes'
    else
        printf 'generous_has_real_session\t%s\n' 'no'
    fi
    if _pri_has_winpane "$_pri_width_generous"; then
        printf 'generous_has_winpane\t%s\n' 'yes'
    else
        printf 'generous_has_winpane\t%s\n' 'no'
    fi
    if _pri_has_title "$_pri_width_generous"; then
        printf 'generous_has_title\t%s\n' 'yes'
    else
        printf 'generous_has_title\t%s\n' 'no'
    fi
    if _pri_has_path "$_pri_width_generous"; then
        printf 'generous_has_path\t%s\n' 'yes'
    else
        printf 'generous_has_path\t%s\n' 'no'
    fi

    if _pri_has_session_full "$_pri_width_elided"; then
        printf 'elided_has_session_full\t%s\n' 'yes'
    else
        printf 'elided_has_session_full\t%s\n' 'no'
    fi
    if _pri_has_session_head "$_pri_width_elided"; then
        printf 'elided_has_session_head\t%s\n' 'yes'
    else
        printf 'elided_has_session_head\t%s\n' 'no'
    fi
    if _pri_has_real_session "$_pri_width_elided"; then
        printf 'elided_has_real_session\t%s\n' 'yes'
    else
        printf 'elided_has_real_session\t%s\n' 'no'
    fi
    if _pri_has_winpane "$_pri_width_elided"; then
        printf 'elided_has_winpane\t%s\n' 'yes'
    else
        printf 'elided_has_winpane\t%s\n' 'no'
    fi
    if _pri_has_title "$_pri_width_elided"; then
        printf 'elided_has_title\t%s\n' 'yes'
    else
        printf 'elided_has_title\t%s\n' 'no'
    fi
    if _pri_has_path "$_pri_width_elided"; then
        printf 'elided_has_path\t%s\n' 'yes'
    else
        printf 'elided_has_path\t%s\n' 'no'
    fi

    local narrowest_display narrowest_expected
    narrowest_display=$(_pri_display_for "$_pri_width_narrowest")
    narrowest_expected=$(status_render "$_pri_state")
    if [ "$narrowest_display" = "$narrowest_expected" ]; then
        printf 'narrowest_equals_status_render\t%s\n' 'yes'
    else
        printf 'narrowest_equals_status_render\t%s\n' \
            "no (got: $narrowest_display)"
    fi
    if _pri_has_session_head "$_pri_width_narrowest"; then
        printf 'narrowest_has_session_head\t%s\n' 'yes'
    else
        printf 'narrowest_has_session_head\t%s\n' 'no'
    fi
    if _pri_has_winpane "$_pri_width_narrowest"; then
        printf 'narrowest_has_winpane\t%s\n' 'yes'
    else
        printf 'narrowest_has_winpane\t%s\n' 'no'
    fi
    if _pri_has_title "$_pri_width_narrowest"; then
        printf 'narrowest_has_title\t%s\n' 'yes'
    else
        printf 'narrowest_has_title\t%s\n' 'no'
    fi
    if _pri_has_path "$_pri_width_narrowest"; then
        printf 'narrowest_has_path\t%s\n' 'yes'
    else
        printf 'narrowest_has_path\t%s\n' 'no'
    fi
}
