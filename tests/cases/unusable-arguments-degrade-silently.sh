#!/usr/bin/env bash
# tests/cases/unusable-arguments-degrade-silently.sh — RED-phase test for
# two Phase 8 convergence findings (specs/003-three-pane-layout/tasks.md
# T038, T039) about scripts/lib.sh's silent-degradation promise under
# Constitution Principle III ("MUST degrade to one clear message rather
# than an error trace when an optional external tool is absent" — the same
# principle Phase 7's T033 already invoked once to fix waiting_matched). A
# NEW file: it does not touch tests/cases/status-render.sh,
# tests/cases/render-display.sh or tests/cases/format-duration.sh, all of
# which already exist and are immutable without the owner's explicit
# sign-off.
#
# STDERR AND THIS HARNESS: tests/run.sh compares only a case's STANDARD
# OUTPUT (`expected_output=$(expected)` / `actual_output=$(actual)`);
# anything a function writes to standard error during actual() is never
# captured by that comparison and would otherwise leak straight past the
# runner onto the screen — exactly the failure mode under test, so letting
# it happen here would be circular. Each probe below instead runs the
# function inside its own `{ ...; } 2>&1` group with its REAL stdout
# discarded to /dev/null, capturing only what it wrote to standard error
# into a shell variable, then turns "was that variable empty" into an
# ordinary 'yes'/'no' value on actual()'s own standard output — the
# diagnostic text itself is swallowed and never printed anywhere, matched or
# not.
#
# T038 — the Status Role tables (_tmuxai_status_glyph_utf8/_ascii,
# _tmuxai_status_sgr) are indexed by Activity State in
# _tmuxai_status_glyph_plain and status_render. MEASURED: indexing either
# table with an empty state string raises bash's own "bad array subscript"
# diagnostic, naming scripts/lib.sh and a line number —
# status_render alone (the "glyph renderer") emits two such lines (one from
# its own call into _tmuxai_status_glyph_plain, one from its own read of
# _tmuxai_status_sgr); render_display (the "row renderer", called here
# through a row whose state field is empty) emits three, since it calls
# _tmuxai_status_glyph_plain directly once more on top of the two
# status_render itself produces. Because scripts/preview.sh displays a
# preview command's standard error inside the popup, either trace would
# reach the user's screen, which Principle III forbids.
#
# This is a LATENT TRAP, not a live fault: classify_state (scripts/lib.sh)
# never actually returns an empty state value for any input it is given
# today, so nothing in the current pipeline can trigger this. It is
# reported anyway because it is identical in class to the defect Phase 7's
# T033 fixed in waiting_matched — fixed THERE in the function itself, at
# the owner's explicit direction, specifically so every caller would be
# protected rather than only the one call site that first exposed it
# (contracts/interfaces.md section 3's note on that departure). The same
# standard is asserted here for the status tables' lookup functions.
#
# T038 EXTENDED (code review, 2026-09-23): render_info's own line-1
# assembly indexed _tmuxai_status_sgr[$state] directly, unguarded — a
# fourth call site independently reintroducing the exact trap the
# paragraph above already covers for _tmuxai_status_glyph_plain and
# status_render, fixed the same way status_render's own call site was:
# through the shared, guarded accessor (_tmuxai_status_sgr_for,
# scripts/lib.sh), rather than a fourth ad hoc guard. Same LATENT TRAP
# status, same reachability analysis: classify_state never returns "".
#
# T039 — format_duration's own contract (contracts/interfaces.md section 3)
# promises a fixed placeholder for a negative, empty or non-numeric
# argument rather than erroring. MEASURED: a value made entirely of digits
# but far larger than the shell's integer arithmetic can represent (twenty
# digits below) passes the existing `case ... *[!0-9]*)` non-numeric guard
# unharmed, then overflows the `-lt`/`-lt` integer comparisons that follow,
# emitting two raw diagnostics and producing a nonsensical duration string
# instead of the placeholder every OTHER unusable argument already
# receives. tests/cases/format-duration.sh already pins that placeholder as
# "n/a" for the negative/empty/non-numeric/absent cases; this file reuses
# that exact string rather than choosing its own, per this task's
# instruction to match it. Not reachable in normal operation — production
# always feeds format_duration a difference of two clock timestamps, at
# most about ten digits — reported because it is a literal breach of the
# function's own stated contract, the same standard render_display's own
# tolerant-WIDTH convention already holds itself to.
#
# Neutral, synthetic values throughout; no real project or client name.
# Reads no file and never invokes tmux, fzf or git, per research.md
# R10/R11.

# _ud_stderr_of CMD [ARGS...] — runs CMD with its real standard output
# discarded, its standard error captured into a variable, never printed.
# Writes 'yes' when that captured text was empty, 'no' otherwise.
_ud_stderr_of() {
    local err
    err=$( { "$@" >/dev/null; } 2>&1 )
    if [ -z "$err" ]; then
        printf 'yes'
    else
        printf 'no'
    fi
}

# _ud_stderr_of_piped INPUT CMD [ARGS...] — same as _ud_stderr_of, for a
# function (render_display) that reads its row on standard input rather
# than as an argument.
_ud_stderr_of_piped() {
    local input="$1"
    shift
    local err
    err=$( { printf '%s\n' "$input" | "$@" >/dev/null; } 2>&1 )
    if [ -z "$err" ]; then
        printf 'yes'
    else
        printf 'no'
    fi
}

_ud_row_empty_state=$(printf 'pane-7\t\tclaude\tridgepoint\t1:main\t0\treview the migration\t/srv/apps/gateway')

_ud_duration_overflow='99999999999999999999'

_ud_ri_name='outrigger'
_ud_ri_session='ridgepoint'
_ud_ri_window='1:main'
_ud_ri_pane='0'
_ud_ri_path='/srv/apps/gateway'
_ud_ri_title='review the migration'
_ud_ri_branch='main'
_ud_ri_pid='909'
_ud_ri_command='reviewcmd'

expected() {
    printf 'glyph_empty_state_stderr_empty\t%s\n' 'yes'

    printf 'status_render_empty_state_stderr_empty\t%s\n' 'yes'
    printf 'status_render_empty_state_ends_with_reset\t%s\n' 'yes'

    printf 'render_display_empty_state_stderr_empty\t%s\n' 'yes'
    printf 'render_display_empty_state_field_count\t%s\n' 2
    printf 'render_display_empty_state_pane_ref\t%s\n' 'pane-7'

    printf 'render_info_empty_state_stderr_empty\t%s\n' 'yes'
    printf 'render_info_empty_state_line_count\t%s\n' 7

    printf 'duration_overflow_stderr_empty\t%s\n' 'yes'
    printf 'duration_overflow_value\t%s\n' 'n/a'
}

actual() {
    printf 'glyph_empty_state_stderr_empty\t%s\n' \
        "$(_ud_stderr_of _tmuxai_status_glyph_plain '')"

    printf 'status_render_empty_state_stderr_empty\t%s\n' \
        "$(_ud_stderr_of status_render '')"

    local status_render_output
    status_render_output=$(status_render '' 2>/dev/null)
    if [[ "$status_render_output" == *$'\x1b[0m' ]]; then
        printf 'status_render_empty_state_ends_with_reset\t%s\n' 'yes'
    else
        printf 'status_render_empty_state_ends_with_reset\t%s\n' 'no'
    fi

    printf 'render_display_empty_state_stderr_empty\t%s\n' \
        "$(_ud_stderr_of_piped "$_ud_row_empty_state" render_display 40)"

    local render_display_output
    render_display_output=$(printf '%s\n' "$_ud_row_empty_state" | render_display 40 2>/dev/null)
    printf 'render_display_empty_state_field_count\t%s\n' \
        "$(printf '%s' "$render_display_output" | awk -F'\t' '{print NF}')"
    printf 'render_display_empty_state_pane_ref\t%s\n' \
        "$(printf '%s' "$render_display_output" | cut -f1)"

    printf 'render_info_empty_state_stderr_empty\t%s\n' \
        "$(_ud_stderr_of render_info 40 5 "$_ud_ri_name" "$_ud_ri_session" \
            "$_ud_ri_window" "$_ud_ri_pane" "$_ud_ri_path" "$_ud_ri_title" \
            '' 0 "$_ud_ri_branch" 0 "$_ud_ri_pid" "$_ud_ri_command")"

    local render_info_output
    render_info_output=$(render_info 40 5 "$_ud_ri_name" "$_ud_ri_session" \
        "$_ud_ri_window" "$_ud_ri_pane" "$_ud_ri_path" "$_ud_ri_title" \
        '' 0 "$_ud_ri_branch" 0 "$_ud_ri_pid" "$_ud_ri_command" 2>/dev/null)
    printf 'render_info_empty_state_line_count\t%s\n' \
        "$(printf '%s\n' "$render_info_output" | grep -c .)"

    printf 'duration_overflow_stderr_empty\t%s\n' \
        "$(_ud_stderr_of format_duration "$_ud_duration_overflow")"
    printf 'duration_overflow_value\t%s\n' \
        "$(format_duration "$_ud_duration_overflow" 2>/dev/null)"
}
