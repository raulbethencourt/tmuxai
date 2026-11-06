#!/usr/bin/env bash
# tests/cases/stable-order.sh — T048: the inventory must have an explicit,
# stable ordering, so the same set of agents always appears in the same
# order regardless of the order tmux happened to return their panes in
# (specs/001-agent-status-popup/tasks.md T048,
# specs/001-agent-status-popup/spec.md FR-014).
#
# Motivation: scripts/list-agents.sh today builds its output rows in
# whatever order the underlying `tmux list-panes -a` listing arrives in,
# with no sort step anywhere in the pipeline. That was observed stable on
# the live server, but nothing in the code guarantees it — FR-014 requires
# a deterministic order, and "happened to be stable so far" is not that.
#
# Contract asserted here (not yet implemented — no ordering function exists
# in scripts/lib.sh today):
#
#   order_rows
#     Reads zero or more already-rendered inventory rows on standard input,
#     one per line, in the lister's eight-field tab-separated order
#     (contracts/interfaces.md section 2, the same shape render_row
#     produces): pane_ref, state, agent, session, window, pane, title,
#     path. Writes the same rows back out, unchanged field for field, but
#     reordered into one fixed, repeatable sequence: grouped by session
#     (so a session's panes stay adjacent rather than interleaved with
#     another session's, which is the order a human reading the list would
#     actually want), then ordered within a session by window and then by
#     pane, so the rows read top to bottom the way the panes are laid out.
#     Feeding the same set of rows in a different input order must produce
#     byte-identical output — this function's whole job is to make input
#     order irrelevant to output order.
#
# This test only exercises single-digit window and pane indices, so it
# pins the grouping behaviour (session, then window, then pane) without
# dictating whether the implementation sorts those fields numerically or
# lexically; that distinction only matters once a double-digit index is
# involved, which is outside this fixture's scope.
#
# Rows are hand-built with neutral session names and placeholder titles and
# paths, no real project or client names. Invokes no tmux, per
# specs/001-agent-status-popup/research.md R10.

# 2026-11 (owner-approved edit, sidebar row format change): rows now sort by
# PROJECT (the last component of the path; these paths are not in a git
# repository, so there is no branch), then branch, then window, then pane. The
# tmux session name no longer takes part, so the session names below are
# deliberately in the OPPOSITE order of the project names (and one project
# spans two sessions): a sort that still keys on the session, or that groups
# by it, produces a different sequence. The rows' shape is unchanged.
_row_alpha_w1_p1=$'%3\tworking\tclaude\tzulu\t1:main\t1\ttask one\t/work/alpha'
_row_alpha_w1_p2=$'%6\tworking\tclaude\tzulu\t1:main\t2\ttask two\t/work/alpha'
_row_alpha_w2_p1=$'%2\tdone\tclaude\tzulu\t2:work\t1\ttask three\t/work/alpha'
_row_alpha_w3_p1=$'%7\tdone\tclaude\tmike\t3:other\t1\ttask seven\t/work/alpha'
_row_bravo_w1_p1=$'%1\twaiting\tpi\tyankee\t1:main\t1\ttask four\t/work/bravo'
_row_bravo_w1_p2=$'%4\tdone\tpi\tyankee\t1:main\t2\ttask five\t/work/bravo'
_row_charlie_w1_p1=$'%5\tworking\topencode\txray\t1:main\t1\ttask six\t/work/charlie'

# The one sensible reading of these seven rows: project alpha's panes together
# (window 1 before 2 before 3, pane 1 before pane 2 within window 1, whatever
# their session), then bravo's, then charlie's — never interleaved.
_canonical=$(printf '%s\n' \
    "$_row_alpha_w1_p1" \
    "$_row_alpha_w1_p2" \
    "$_row_alpha_w2_p1" \
    "$_row_alpha_w3_p1" \
    "$_row_bravo_w1_p1" \
    "$_row_bravo_w1_p2" \
    "$_row_charlie_w1_p1")

# Two arrivals of the identical row set in two different, deliberately
# scrambled orders — standing in for "whatever order tmux happened to
# return panes in" on two different ticks.
_arrival_order_1=$(printf '%s\n' \
    "$_row_alpha_w3_p1" \
    "$_row_bravo_w1_p2" \
    "$_row_alpha_w2_p1" \
    "$_row_charlie_w1_p1" \
    "$_row_alpha_w1_p1" \
    "$_row_bravo_w1_p1" \
    "$_row_alpha_w1_p2")

_arrival_order_2=$(printf '%s\n' \
    "$_row_charlie_w1_p1" \
    "$_row_alpha_w1_p2" \
    "$_row_bravo_w1_p1" \
    "$_row_alpha_w2_p1" \
    "$_row_alpha_w1_p1" \
    "$_row_bravo_w1_p2" \
    "$_row_alpha_w3_p1")

expected() {
    printf 'order1_matches_canonical\t%s\n' 'yes'
    printf 'order2_matches_canonical\t%s\n' 'yes'
    printf 'order1_equals_order2\t%s\n' 'yes'
}

actual() {
    local out1 out2

    out1=$(printf '%s\n' "$_arrival_order_1" | order_rows)
    out2=$(printf '%s\n' "$_arrival_order_2" | order_rows)

    if [ "$out1" = "$_canonical" ]; then
        printf 'order1_matches_canonical\t%s\n' 'yes'
    else
        printf 'order1_matches_canonical\t%s\n' "no ($out1)"
    fi

    if [ "$out2" = "$_canonical" ]; then
        printf 'order2_matches_canonical\t%s\n' 'yes'
    else
        printf 'order2_matches_canonical\t%s\n' "no ($out2)"
    fi

    if [ "$out1" = "$out2" ]; then
        printf 'order1_equals_order2\t%s\n' 'yes'
    else
        printf 'order1_equals_order2\t%s\n' 'no'
    fi
}
