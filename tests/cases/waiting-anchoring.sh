#!/usr/bin/env bash
# tests/cases/waiting-anchoring.sh — T046: waiting detection must be
# anchored to the bottom region of a pane's captured content, not matched
# anywhere across the whole screen (specs/001-agent-status-popup/tasks.md
# T046, specs/001-agent-status-popup/research.md R9 "Known fragility,
# accepted", specs/001-agent-status-popup/spec.md FR-004).
#
# Motivation, established by live measurement rather than reasoning (see the
# task description this file was written from): the current implementation
# of waiting_matched greps the pattern against the whole captured content,
# with no restriction to where in the pane it appears. That was observed
# failing in both directions on the real machine on the same day this test
# was written: a pane was reported waiting purely because the agent running
# in it had printed a discussion of the waiting pattern as ordinary
# conversational output several lines from the top, nowhere near a prompt;
# and a genuinely blocked pane was reported as not-waiting because its real
# footer text did not happen to match the provisional pattern anywhere.
# Two conclusions follow, and this file pins both:
#
#   1. A waiting signature is a structural marker of the agent's prompt
#      interface, not prose the agent might say while talking about it.
#   2. Matching must be anchored to the bottom region of the captured
#      content, where a live prompt actually lives, rather than searched
#      across the whole screen, because anything can appear higher up.
#
# Contract asserted here (not yet implemented — waiting_matched exists
# today per T024, but today's version has no bottom-region anchoring at
# all, which is exactly the gap this file is written to fail against):
#
#   waiting_matched <agent>
#     Unchanged signature and existing responsibility (T024): takes an
#     agent name as its single argument, reads that pane's already
#     captured, already bounded content on standard input, and writes "1"
#     when the content's BOTTOM REGION contains that agent's waiting_match
#     signature from the agent table, "0" otherwise — including when the
#     agent has no signature configured at all (empty string), which must
#     never match regardless of what the content contains. The fix this
#     test drives in is narrowing where the substring search is allowed to
#     land: only within the tail of the content, not the whole thing.
#
# Deliberately asserts the anchoring behaviour, not any single literal
# pattern string: it drives its fixtures from whatever _tmuxai_agents[pi]
# actually holds (already CONFIRMED per the table's own commentary, so it
# is the one entry safe to build a structural test on) rather than a
# hardcoded copy of that text. This way the test keeps its value even after
# a pattern is later corrected — the patterns are data, the anchoring is
# the logic, and this file tests only the logic.
#
# Both fixtures are built by hand in the shape real captured content takes
# — prose, blank lines, a boxed indicator, a trailing status line below it
# — with neutral placeholder text throughout: no real project, client or
# path names. Invokes no tmux, per specs/001-agent-status-popup/
# research.md R10.

_pi_pattern="${_tmuxai_agents[pi]}"

# Genuinely waiting: the signature sits inside a boxed indicator near the
# very bottom of the content, with one ordinary trailing status line below
# it — the shape research.md records pi actually rendering while idle.
# This must match.
_bottom_footer_content=$(cat <<EOF
Working through the requested changes across the repository,
applying edits file by file and checking each one compiles
before moving on to the next step in the plan.

All planned edits are complete. A summary of the changes
follows below for review before deciding how to proceed.

╭────────────────────────────────╮
│ ${_pi_pattern}                   │
╰────────────────────────────────╯
status: idle · ctx 41% · press ? for help
EOF
)

# Merely mentions the pattern, in ordinary conversational prose, five lines
# from the top of the screen — nowhere near a prompt. Everything below it,
# including the bottom-most lines, is unrelated narration ending in an
# ordinary shell prompt with no signature anywhere near it. This must not
# match, even though the literal pattern text does appear somewhere on the
# screen.
_top_mention_content=$(cat <<EOF
\$ pi
Assistant: let me explain what "${_pi_pattern}" refers to in
this tool — it is the boxed indicator shown while the process
is blocked and waiting for you to respond, nothing more than
that.

Continuing now with the requested analysis of the repository
structure. Scanning the modules across each directory in turn
to build a complete picture before summarizing the results.

Found 14 files across 3 directories; details follow below for
review once the summary has been fully assembled and checked.

Analysis complete. Nothing further is required right now, so
this pane is simply sitting idle at its ordinary shell prompt.

user@host:/work/project\$
EOF
)

expected() {
    printf 'bottom_footer_matches\t%s\n' 1
    printf 'top_mention_only_matches\t%s\n' 0
    printf 'no_signature_agent_never_matches\t%s\n' 0
}

actual() {
    # A genuine footer near the bottom of the content must be recognised as
    # waiting.
    printf 'bottom_footer_matches\t%s\n' \
        "$(printf '%s' "$_bottom_footer_content" | waiting_matched pi)"

    # The load-bearing assertion: the same pattern text, appearing only in
    # prose far from the bottom with unrelated content below it, must NOT
    # be reported as waiting. A matcher that searches the whole screen
    # (today's behaviour) answers 1 here; an anchored matcher answers 0.
    printf 'top_mention_only_matches\t%s\n' \
        "$(printf '%s' "$_top_mention_content" | waiting_matched pi)"

    # Safe degradation (R9): an agent with no signature configured at all
    # — opencode, currently — must never report waiting, even when fed
    # content that carries another agent's genuine bottom-anchored footer.
    printf 'no_signature_agent_never_matches\t%s\n' \
        "$(printf '%s' "$_bottom_footer_content" | waiting_matched opencode)"
}
