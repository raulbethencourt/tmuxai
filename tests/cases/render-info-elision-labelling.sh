#!/usr/bin/env bash
# tests/cases/render-info-elision-labelling.sh — RED-phase test for two
# convergence findings against `render_info` in scripts/lib.sh
# (specs/003-three-pane-layout/tasks.md T031 and T032,
# specs/003-three-pane-layout/contracts/interfaces.md section 3,
# specs/003-three-pane-layout/spec.md FR-011 and FR-012).
#
# This is a NEW file: tests/cases/render-info.sh is an existing case and is
# not edited here, per this project's rule that new coverage goes in a new
# file rather than by editing an existing one.
#
# AMENDMENT NOTE (specs/003-three-pane-layout/tasks.md, owner-authorised):
# the branch_line_width/pid_command_line_width assertions below used to
# measure `${#branch_line}`/`${#pid_command_line}` directly — the line's raw
# character length, escape bytes included — which fails for any coloured
# line even when that line's VISIBLE width is exactly right, since an SGR
# sequence adds characters this raw count cannot distinguish from real
# content. The owner ruled this measures the wrong thing: what this
# property actually protects is the line's visible width, not its byte
# length, matching the oracle tests/cases/render-info.sh and tests/cases/
# render-info-hostile-fields.sh already use for the same purpose
# (`_ri_visible_width`/`_rh_visible_width`, both strip well-formed SGR
# before counting). Amended to do the same here, via the new
# `_ril_strip_ansi`/`_ril_visible_width` pair below — narrowly scoped to
# these two width assertions; nothing else in this file changed. The
# property this test exists to pin is unweakened: a line whose padding is
# genuinely wrong — too short, too long, or truncated mid-word — still
# fails this check, since stripping escape bytes that were never there
# changes nothing about a plain-text width defect.
#
# PROPERTY 1 (T031, FR-012) — the shortening marker must survive on a line
# where an overlong variable field shares space with fixed companion text.
# `render_info`'s current body shortens the variable field (branch, or
# command) against the *line's full width* via `elide_end`, and only after
# that prepends/appends the companion text (git-dirty flag, or "pid PID ")
# and hard-fits the assembled line with `_tmuxai_fit_width` — which
# truncates the marker `elide_end` had just appended right back off the
# end. Measured directly against the current implementation at WIDTH=50:
# the line combining PID and a long reported command renders cut mid-word
# with no ellipsis at all ("pid 78901 longrunning-reported-command-name-
# used-t"), while the line combining git branch and the dirty flag keeps
# its marker, because its companion text ("1", one digit plus one
# separating space) is short enough that the second hard-fit does not
# reach back into the ellipsis `elide_end` already placed. Both lines are
# asserted here — the PID/command line (currently failing) and the
# branch/dirty line (currently passing, included because it is the other
# line where a variable field shares space with fixed companion text) —
# together with a same-width check on both, so a fix cannot satisfy the
# marker assertion by overflowing WIDTH instead of reserving the companion
# text's width before eliding, which is the fix tasks.md itself names.
#
# PROPERTY 2 (T032, FR-011) — the process id line must say whose process id
# it is. FR-011 requires the line be presented as the pane's own process id,
# not the agent's, because a pane's process id resolves to its shell, not
# to the agent running inside it (spec.md's Assumptions section makes the
# same point); contracts/interfaces.md section 3 likewise requires the line
# "labelled as the pane's own." The current implementation labels the line
# with the bare word "pid" only, which does not tell a reader whose pid it
# is. Neither spec.md nor the contract pins an exact string, so this test
# fixes one: the label "pane pid" (e.g. "pane pid 78901 some-command") is
# what this test — and therefore the implementation — must produce. Checked
# at a generous width, separately from the WIDTH=50 marker check above, so
# elision at a narrow width cannot be mistaken for a labelling failure or
# vice versa.
#
# Field values below are chosen pairwise non-overlapping (no field's full
# text is a substring of another's), the same discipline
# tests/cases/render-info.sh already uses. Neutral, synthetic session/path/
# title/branch/command values throughout — never a real project or client
# name. Reads no file and never invokes tmux, fzf or git.

_ril_name='beaconwatch'
_ril_session='crimson-orbit'
_ril_window='7:consolepane'
_ril_pane='2'
_ril_path='/data/services/example-app'
_ril_title='routine check'
_ril_state='waiting'
_ril_duration_seconds=305
_ril_git_branch='release/extremely-long-branch-label-used-to-force-elision-marker-check'
_ril_git_dirty='1'
_ril_pid='78901'
_ril_command='longrunning-reported-command-name-used-to-exercise-elision-marker-loss-case'

_ril_width_marker=50
_ril_lines=20
_ril_width_label=200

_ril_pane_pid_label='pane pid'

_ril_esc=$(printf '\033')

# _ril_strip_ansi/_ril_visible_width — independent oracle, no shared logic
# with render_info or cell_width (mirrors tests/cases/render-info.sh's own
# _ri_strip_ansi/_ri_visible_width). Strips only WELL-FORMED "\e[...m" SGR
# sequences, so real styling is excluded from the count while a raw,
# non-SGR control byte would still be caught by a width mismatch.
_ril_strip_ansi() {
    printf '%s' "$1" | sed "s/${_ril_esc}\[[0-9;]*m//g"
}

_ril_visible_width() {
    local stripped
    stripped=$(_ril_strip_ansi "$1")
    printf '%s' "${#stripped}"
}

# _ril_line FULL_OUTPUT N — extracts 1-based line N.
_ril_line() {
    printf '%s\n' "$1" | awk -F'\n' -v n="$2" 'NR==n'
}

# _ril_has_marker STR — 'yes' when STR contains either ellipsis form
# elide_end/elide_middle can produce (a single "…" under a UTF-8 locale,
# three literal dots otherwise) — independent of which form the test
# environment's locale happens to select.
_ril_has_marker() {
    if printf '%s' "$1" | grep -qF '…'; then
        printf 'yes'
    elif printf '%s' "$1" | grep -qF '...'; then
        printf 'yes'
    else
        printf 'no'
    fi
}

_ril_render() {
    render_info "$1" "$2" "$_ril_name" "$_ril_session" "$_ril_window" \
        "$_ril_pane" "$_ril_path" "$_ril_title" "$_ril_state" \
        "$_ril_duration_seconds" "$_ril_git_branch" "$_ril_git_dirty" \
        "$_ril_pid" "$_ril_command"
}

expected() {
    # Property 1 (T031/FR-012): the marker survives on both lines where a
    # variable field shares space with fixed companion text, and neither
    # line overflows WIDTH to achieve that.
    printf 'branch_line_has_marker\t%s\n' 'yes'
    printf 'branch_line_width\t%s\n' "$_ril_width_marker"
    printf 'pid_command_line_has_marker\t%s\n' 'yes'
    printf 'pid_command_line_width\t%s\n' "$_ril_width_marker"

    # Property 2 (T032/FR-011): the process id line says whose id it is.
    printf 'pid_line_labelled_as_pane\t%s\n' 'yes'
}

actual() {
    unset NO_COLOR

    local out_marker branch_line pid_command_line
    out_marker=$(_ril_render "$_ril_width_marker" "$_ril_lines")
    branch_line=$(_ril_line "$out_marker" 6)
    pid_command_line=$(_ril_line "$out_marker" 7)

    printf 'branch_line_has_marker\t%s\n' "$(_ril_has_marker "$branch_line")"
    printf 'branch_line_width\t%s\n' "$(_ril_visible_width "$branch_line")"
    printf 'pid_command_line_has_marker\t%s\n' "$(_ril_has_marker "$pid_command_line")"
    printf 'pid_command_line_width\t%s\n' "$(_ril_visible_width "$pid_command_line")"

    local out_label label_line
    out_label=$(_ril_render "$_ril_width_label" "$_ril_lines")
    label_line=$(_ril_line "$out_label" 7)

    if printf '%s' "$label_line" | grep -qF -- "$_ril_pane_pid_label"; then
        printf 'pid_line_labelled_as_pane\t%s\n' 'yes'
    else
        printf 'pid_line_labelled_as_pane\t%s\n' 'no'
    fi
}
