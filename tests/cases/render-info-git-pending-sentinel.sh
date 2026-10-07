#!/usr/bin/env bash
# tests/cases/render-info-git-pending-sentinel.sh — RED-phase test for a
# not-yet-implemented "pending" git rendering state in `render_info WIDTH
# LINES NAME SESSION WINDOW PANE PATH TITLE STATE DURATION_SECONDS
# GIT_BRANCH GIT_DIRTY PID COMMAND` (scripts/lib.sh).
#
# THE FEATURE (not yet built): scripts/preview.sh is being changed so that,
# on a git-memo cache miss, it dispatches the slow git lookup to a
# background worker instead of blocking on it inline, and renders line 6
# (the git status line) as a "pending"/"checking" placeholder for that one
# call rather than blocking. render_info itself is the pure function that
# turns GIT_BRANCH/GIT_DIRTY into that rendered line 6 — this file tests
# render_info directly, with no tmux and no git involved, following this
# suite's existing split between glue (scripts/preview.sh, exercised by the
# other new tests this task adds) and pure formatting logic (render_info,
# exercised here), the same split tests/cases/render-info.sh and
# tests/cases/render-info-hostile-fields.sh already establish for this
# function.
#
# SENTINEL VALUES: this task's own instruction pins these ahead of the
# implementation, reusing the existing convention that GIT_BRANCH itself is
# the sentinel channel (the same convention already in production for the
# "not available" case, scripts/lib.sh's render_info, `if [ "$git_branch" =
# 'not available' ]`): GIT_BRANCH the literal string "pending", GIT_DIRTY
# the empty string. If the implementation ultimately settles on a different
# sentinel pair, this file's own fixture values are the one place that would
# need updating to match — nothing else in this file depends on the exact
# spelling beyond the shared fixture below.
#
# CURRENT (pre-implementation) BEHAVIOUR, MEASURED directly against this
# exact call shape before this file was written: render_info's line 6 logic
# only special-cases GIT_BRANCH = "not available" and GIT_DIRTY = "unknown"
# today; GIT_BRANCH = "pending" with GIT_DIRTY = "" matches neither special
# case and falls through to the ordinary clean/uncommitted branch, where an
# empty GIT_DIRTY reads as falsy and renders the word "clean" next to
# "pending" — i.e. today's render_info claims a "pending" branch is a
# CLEAN tree, a false claim about a comparison that was never run. This is
# exactly the defect this RED test is written to catch: the word "clean"
# is expected to be ABSENT from a pending line, and today it is present.
#
# ISOLATION: reads no file, invokes no tmux/git/fzf process, per this
# suite's existing render-info-*.sh convention (research.md R10/R11).
# Fixture values are neutral/synthetic, never a real client or project name.

_rigp_name='beaconwatch'
_rigp_session='ridgecluster'
_rigp_window='2:mainpane'
_rigp_pane='3'
_rigp_path='/srv/apps/pending-fixture/workdir'
_rigp_title='waiting on background git lookup fixture title'
_rigp_state='working'
_rigp_duration_seconds=90
_rigp_pid='24680'
_rigp_command='runcmd-pending-fixture'

# The sentinel pair this task pins for "pending": GIT_BRANCH carries the
# sentinel word, GIT_DIRTY is empty — see header comment.
_rigp_git_branch_pending='pending'
_rigp_git_dirty_pending=''

# Two other GIT_BRANCH/GIT_DIRTY values render_info already knows how to
# render, used only as a REFERENCE for the "the pending line differs from
# both" assertions below — never mutated, never asserted to change.
_rigp_git_branch_not_available='not available'
_rigp_git_dirty_not_available=''
_rigp_git_branch_real='feature/pending-sentinel-reference-branch'
_rigp_git_dirty_real='1'

_rigp_width_generous=200
_rigp_lines_generous=20
_rigp_width_narrow=12

_rigp_render() {
    local git_branch="$1" git_dirty="$2" width="$3" lines="$4"
    render_info "$width" "$lines" "$_rigp_name" "$_rigp_session" \
        "$_rigp_window" "$_rigp_pane" "$_rigp_path" "$_rigp_title" \
        "$_rigp_state" "$_rigp_duration_seconds" "$git_branch" \
        "$git_dirty" "$_rigp_pid" "$_rigp_command"
}

_rigp_line6() {
    printf '%s\n' "$1" | awk -F'\n' 'NR==6'
}

expected() {
    printf 'pending_line_differs_from_not_available\t%s\n' 'yes'
    printf 'pending_line_differs_from_real_branch\t%s\n' 'yes'
    printf 'pending_line_has_no_clean_word\t%s\n' 'yes'
    printf 'pending_line_has_no_uncommitted_word\t%s\n' 'yes'
    printf 'pending_line_has_no_real_branch_text\t%s\n' 'yes'
    printf 'narrow_pending_line_count\t%s\n' 7
    printf 'narrow_pending_no_crash\t%s\n' 'yes'
}

actual() {
    unset NO_COLOR
    NO_COLOR=1
    export NO_COLOR

    local out_pending out_not_available out_real
    out_pending=$(_rigp_render "$_rigp_git_branch_pending" \
        "$_rigp_git_dirty_pending" "$_rigp_width_generous" \
        "$_rigp_lines_generous")
    out_not_available=$(_rigp_render "$_rigp_git_branch_not_available" \
        "$_rigp_git_dirty_not_available" "$_rigp_width_generous" \
        "$_rigp_lines_generous")
    out_real=$(_rigp_render "$_rigp_git_branch_real" "$_rigp_git_dirty_real" \
        "$_rigp_width_generous" "$_rigp_lines_generous")

    local line6_pending line6_not_available line6_real
    line6_pending=$(_rigp_line6 "$out_pending")
    line6_not_available=$(_rigp_line6 "$out_not_available")
    line6_real=$(_rigp_line6 "$out_real")

    if [ "$line6_pending" != "$line6_not_available" ]; then
        printf 'pending_line_differs_from_not_available\t%s\n' 'yes'
    else
        printf 'pending_line_differs_from_not_available\t%s\n' 'no'
    fi

    if [ "$line6_pending" != "$line6_real" ]; then
        printf 'pending_line_differs_from_real_branch\t%s\n' 'yes'
    else
        printf 'pending_line_differs_from_real_branch\t%s\n' 'no'
    fi

    if printf '%s' "$line6_pending" | grep -qF 'clean'; then
        printf 'pending_line_has_no_clean_word\t%s\n' 'no'
    else
        printf 'pending_line_has_no_clean_word\t%s\n' 'yes'
    fi

    if printf '%s' "$line6_pending" | grep -qF 'uncommitted'; then
        printf 'pending_line_has_no_uncommitted_word\t%s\n' 'no'
    else
        printf 'pending_line_has_no_uncommitted_word\t%s\n' 'yes'
    fi

    if printf '%s' "$line6_pending" | grep -qF "$_rigp_git_branch_real"; then
        printf 'pending_line_has_no_real_branch_text\t%s\n' 'no'
    else
        printf 'pending_line_has_no_real_branch_text\t%s\n' 'yes'
    fi

    # Narrow width: render_info must still emit exactly seven lines and
    # must not error/crash when the pending sentinel is elided/fitted under
    # a width too small to show it in full — same discipline
    # tests/cases/render-info.sh's own vnarrow_* assertions already apply to
    # the ordinary branch/"not available" cases.
    local out_narrow narrow_status
    out_narrow=$(_rigp_render "$_rigp_git_branch_pending" \
        "$_rigp_git_dirty_pending" "$_rigp_width_narrow" 7 2>/tmp/rigp-err.$$)
    narrow_status=$?
    rm -f -- "/tmp/rigp-err.$$"

    printf 'narrow_pending_line_count\t%s\n' \
        "$(printf '%s\n' "$out_narrow" | grep -c .)"

    if [ "$narrow_status" -eq 0 ]; then
        printf 'narrow_pending_no_crash\t%s\n' 'yes'
    else
        printf 'narrow_pending_no_crash\t%s\n' 'no'
    fi
}
