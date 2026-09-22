#!/usr/bin/env bash
# tests/cases/drop-invalid-rows.sh — T014: the validation rules in
# specs/001-agent-status-popup/data-model.md's "Validation rules" — a row
# without a pane reference is dropped rather than displayed, a row whose
# agent is not one of the three recognised names is dropped, and panes
# tmux reports as dead are excluded before classification ever happens
# (specs/001-agent-status-popup/tasks.md T014).
#
# Contract asserted here (not yet implemented, defined by this test):
# filter_valid_rows reads one tab-separated candidate record per line on
# standard input, with eight fields in this order: pane_ref, dead, agent,
# session, window, pane, title, path. dead is tmux's own #{pane_dead}
# convention, "1" for a dead pane and "0" for a live one — the signal that
# must reach this function so dead panes are excluded before any state is
# ever attached to them (data-model.md: "FR-012 concerns panes that die
# between ticks ... and is handled at jump time, not here", i.e. this is a
# distinct, earlier exclusion). It writes to standard output, unchanged,
# every record whose pane_ref is non-empty, whose agent is exactly one of
# claude, pi or opencode, and whose dead field is "0". A record failing any
# one of those three checks produces no output line at all, the same
# silent-drop behaviour match_agents already uses for panes it rejects.
#
# The four candidate rows below are hand-built, not drawn from
# tests/fixtures/panes-mixed.txt, because that fixture — deliberately, per
# T004 — contains only well-formed live panes and so cannot exercise any of
# these three rules. They keep the fixture's tab-separated shape and use
# neutral, synthetic session/path/title values, no real project or client
# names.
#
# Reads no file and never invokes tmux, per
# specs/001-agent-status-popup/research.md R10.

# Valid: present pane_ref, recognised agent, alive. Must survive untouched.
_row_valid=$'%30\t0\tclaude\tsession-a\t1:agent\t1\ttask alpha\t/home/user/work/alpha'

# Invalid: pane_ref (field 1) is empty. Must be dropped.
_row_missing_ref=$'\t0\tclaude\tsession-a\t1:agent\t2\ttask beta\t/home/user/work/beta'

# Invalid: agent (field 3) "vim" is not one of claude, pi, opencode. Must
# be dropped even though pane_ref is present and the pane is alive.
_row_bad_agent=$'%31\t0\tvim\tsession-a\t1:editor\t1\ttask gamma\t/home/user/work/gamma'

# Invalid: dead (field 2) is "1", tmux reports this pane as dead. Must be
# dropped even though pane_ref is present and agent is recognised.
_row_dead=$'%32\t1\tclaude\tsession-a\t1:agent\t2\ttask delta\t/home/user/work/delta'

expected() {
    printf 'valid_survives\t%s\n' 'yes'
    printf 'missing_ref_dropped\t%s\n' 'yes'
    printf 'bad_agent_dropped\t%s\n' 'yes'
    printf 'dead_pane_dropped\t%s\n' 'yes'
    printf 'survivor_count\t%s\n' 1
}

actual() {
    local input result

    input=$(printf '%s\n' \
        "$_row_valid" "$_row_missing_ref" "$_row_bad_agent" "$_row_dead")
    result=$(printf '%s\n' "$input" | filter_valid_rows)

    if printf '%s\n' "$result" | grep -qF -- "$_row_valid"; then
        printf 'valid_survives\t%s\n' 'yes'
    else
        printf 'valid_survives\t%s\n' 'no'
    fi

    if printf '%s\n' "$result" | awk -F'\t' '$1 == "" { found=1 } END { exit !found }'; then
        printf 'missing_ref_dropped\t%s\n' 'no'
    else
        printf 'missing_ref_dropped\t%s\n' 'yes'
    fi

    if printf '%s\n' "$result" | grep -qF '%31'; then
        printf 'bad_agent_dropped\t%s\n' 'no'
    else
        printf 'bad_agent_dropped\t%s\n' 'yes'
    fi

    if printf '%s\n' "$result" | grep -qF '%32'; then
        printf 'dead_pane_dropped\t%s\n' 'no'
    else
        printf 'dead_pane_dropped\t%s\n' 'yes'
    fi

    printf 'survivor_count\t%s\n' "$(printf '%s\n' "$result" | grep -c .)"
}
