#!/usr/bin/env bash
# tests/cases/classify-state.sh — T021: the classification order fixed by
# specs/001-agent-status-popup/research.md R9 and data-model.md's "Activity
# State" — waiting is tested first, working is a fingerprint that changed
# within the last two ticks, and done is the fall-through with no fourth
# outcome (specs/001-agent-status-popup/tasks.md T021).
#
# Contract asserted here (not yet implemented, defined by this test):
#
#   classify_state <waiting_matched> <ticks_since_change>
#     Writes exactly one of the three literal words working, waiting or done
#     to standard output. <waiting_matched> is "1" when the pane's tail
#     content matched this agent's waiting signature and anything else
#     (including "0", empty, or garbage) otherwise — a pre-computed
#     boolean, not raw content or a signature table, because the signature
#     strings themselves are data confirmed only by hand against a live
#     agent (see the scope note below). <ticks_since_change> is a
#     non-negative integer count of how many refresh ticks have elapsed
#     since the pane's fingerprint last differed from its predecessor; 0
#     means it changed on the current tick.
#
#     Order, per R9: waiting_matched = "1" wins outright and yields
#     "waiting" regardless of ticks_since_change — this is the whole point
#     of the decision, because an agent blocked on a prompt can still
#     animate part of its display, and checking the tick count first would
#     misreport it as working. Otherwise, ticks_since_change of 0 or 1
#     yields "working" (the two-tick window R9 records, which exists only
#     to stop an entry flickering between working and done during bursty
#     output). Anything else — ticks_since_change of 2 or more, or a value
#     this function cannot make sense of at all (non-numeric, empty) —
#     yields "done", because data-model.md's Activity State has exactly
#     three values and no unknown member: anything unclassifiable falls
#     through to done rather than erroring or producing a fourth outcome.
#
# Scope note: the literal text patterns that identify each agent's waiting
# prompt (data-model.md's waiting_match, T024) are data confirmed only by
# hand against a live agent, and are deliberately out of scope here. This
# test drives classify_state with waiting_matched fed directly as "1" or
# "0" — a stand-in for "the tail matched" and "the tail did not match" —
# so it keeps testing the classifier's ordering and thresholds even after
# those pattern strings are corrected, rather than asserting today's exact
# wording and breaking the moment an agent's interface changes.
#
# Takes no fixture, invokes no tmux, per
# specs/001-agent-status-popup/research.md R10.

# The scenario the whole decision exists for: a waiting prompt whose
# display still animates, so its fingerprint changed on the current tick
# (ticks_since_change = 0) — which a naive "changed means working" test
# would call working. It must classify as waiting instead. This is the
# assertion that matters most in this file.
_animated_waiting_ticks=0

expected() {
    printf 'waiting_beats_fresh_change\t%s\n' 'waiting'
    printf 'waiting_beats_stale_change\t%s\n' 'waiting'

    printf 'working_changed_this_tick\t%s\n' 'working'
    printf 'working_changed_previous_tick\t%s\n' 'working'

    printf 'done_two_ticks_stale\t%s\n' 'done'
    printf 'done_far_stale\t%s\n' 'done'

    printf 'done_on_garbage_ticks\t%s\n' 'done'
    printf 'done_on_unmatched_waiting_value\t%s\n' 'done'

    printf 'no_fourth_outcome\t%s\n' 'yes'
}

actual() {
    # The load-bearing assertion: a matched waiting signature beats a
    # fingerprint that changed on this very tick. A classifier that checked
    # "did it change" before "is it waiting" would answer working here.
    printf 'waiting_beats_fresh_change\t%s\n' \
        "$(classify_state 1 "$_animated_waiting_ticks")"
    # Waiting wins even far outside the working window, confirming the
    # order is an unconditional short-circuit, not a tie-break.
    printf 'waiting_beats_stale_change\t%s\n' "$(classify_state 1 50)"

    printf 'working_changed_this_tick\t%s\n' "$(classify_state 0 0)"
    # Two-tick smoothing (R9): changed on the previous tick, not this one,
    # must still read as working rather than flickering to done.
    printf 'working_changed_previous_tick\t%s\n' "$(classify_state 0 1)"

    printf 'done_two_ticks_stale\t%s\n' "$(classify_state 0 2)"
    printf 'done_far_stale\t%s\n' "$(classify_state 0 100)"

    # Unclassifiable input falls through to done rather than erroring or
    # inventing a fourth outcome.
    printf 'done_on_garbage_ticks\t%s\n' "$(classify_state 0 not-a-number)"
    printf 'done_on_unmatched_waiting_value\t%s\n' \
        "$(classify_state maybe 5)"

    local waiting ticks result bad_result
    bad_result=""
    for waiting in 0 1 "" maybe; do
        for ticks in 0 1 2 3 100 "" abc; do
            result=$(classify_state "$waiting" "$ticks")
            case "$result" in
                working | waiting | done) ;;
                *) bad_result="waiting=<$waiting> ticks=<$ticks> -> <$result>" ;;
            esac
        done
    done
    if [ -z "$bad_result" ]; then
        printf 'no_fourth_outcome\t%s\n' 'yes'
    else
        printf 'no_fourth_outcome\t%s\n' "no ($bad_result)"
    fi
}
