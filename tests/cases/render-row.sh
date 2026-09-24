#!/usr/bin/env bash
# tests/cases/render-row.sh — T013: render_row must format an agent
# instance as the lister's tab-separated output line, in the exact field
# order contracts/interfaces.md section 2 fixes: pane reference first (the
# identity column fzf tracks the cursor by across the once-per-second
# reload), then state, agent, session, window, pane, title, path
# (specs/001-agent-status-popup/tasks.md T013,
# specs/001-agent-status-popup/contracts/interfaces.md section 2).
#
# Contract asserted here (not yet implemented, defined by this test):
# render_row takes the row's state as its single argument and reads one
# tab-separated candidate record per line on standard input, with seven
# fields in assembly order: pane_ref, agent, session, window, pane, title,
# path — everything an Agent Instance carries except state, which is not
# yet known at this pure-function layer (Story 1 emits one fixed
# placeholder for every row; the real classifier is Story 2). It writes one
# tab-separated line per record to standard output, in the contract's
# eight-field order: pane_ref, state, agent, session, window, pane, title,
# path. How field 4 (window) was assembled — here, window_index and
# window_name joined with a colon — is an assembly detail owned by whatever
# builds render_row's input (T016); render_row only relocates the field, it
# never inspects or reformats it.
#
# The state value used below, STATE_PLACEHOLDER, is deliberately not any
# value list-agents.sh might actually emit. This test asserts state's
# *position* in the line, not its content: the fixed placeholder belongs to
# T016 and the real values belong to Story 2's classifier, and a test that
# hardcoded either would need editing the moment that not-yet-built work
# lands — exactly the coupling to future behaviour this test must avoid.
#
# Candidate rows are built from tests/fixtures/panes-mixed.txt so the
# characters render_row must carry through unmangled are the real ones
# tests/cases/filter-valid-rows-hostile-titles.sh already exercises: %8's
# title with a multi-byte character, %18's title with embedded spaces, %5's
# title with a literal pipe character. The agent field is fixed to the
# literal "claude" for every row regardless of the fixture pane's actual
# reported command, because render_row is a pure field mover, not a
# validator — which string occupies that slot is irrelevant to what this
# test checks.
#
# Reads the fixture from disk and never invokes tmux, per
# specs/001-agent-status-popup/research.md R10.

_fixture="$repo_root/tests/fixtures/panes-mixed.txt"
_state="STATE_PLACEHOLDER"

# $1: pane_ref to extract from the fixture, reshaped into render_row's
# seven-field input order: pane_ref, agent, session, window, pane, title,
# path. window is window_index and window_name joined with a colon.
_candidate_row() {
    awk -F'\t' -v OFS='\t' -v ref="$1" \
        '$1 == ref { print $1, "claude", $2, $3":"$4, $5, $8, $7 }' "$_fixture"
}

expected() {
    printf 'field_count\t%s\n' 8

    printf 'field_pane_ref\t%s\n' '%8'
    printf 'field_state\t%s\n' "$_state"
    printf 'field_agent\t%s\n' 'claude'
    printf 'field_session\t%s\n' 'gamma'
    printf 'field_window\t%s\n' '1:claude'
    printf 'field_pane\t%s\n' '2'
    printf 'field_title\t%s\n' '✳ implement export feature'
    printf 'field_path\t%s\n' '/home/user/projects/gamma'

    printf 'title_spaces\t%s\n' 'ssh host1'
    printf 'title_pipe\t%s\n' 'tail -f app.log | ccze -A'

    printf 'full_line_pane5\t%s\n' \
        '%5	STATE_PLACEHOLDER	claude	beta	2:zsh	1	tail -f app.log | ccze -A	/home/user/projects/beta'
}

actual() {
    local row5 row8 row18

    row8=$(_candidate_row '%8' | render_row "$_state")
    row5=$(_candidate_row '%5' | render_row "$_state")
    row18=$(_candidate_row '%18' | render_row "$_state")

    printf 'field_count\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print NF}')"

    printf 'field_pane_ref\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $1}')"
    printf 'field_state\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $2}')"
    printf 'field_agent\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $3}')"
    printf 'field_session\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $4}')"
    printf 'field_window\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $5}')"
    printf 'field_pane\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $6}')"
    printf 'field_title\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $7}')"
    printf 'field_path\t%s\n' "$(printf '%s' "$row8" | awk -F'\t' '{print $8}')"

    printf 'title_spaces\t%s\n' "$(printf '%s' "$row18" | awk -F'\t' '{print $7}')"
    printf 'title_pipe\t%s\n' "$(printf '%s' "$row5" | awk -F'\t' '{print $7}')"

    printf 'full_line_pane5\t%s\n' "$row5"
}
