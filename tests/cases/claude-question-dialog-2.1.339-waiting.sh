#!/usr/bin/env bash
# Pins: Claude Code 2.1.339+ single-question AskUserQuestion dialog, whose
# footer reads "↑/↓ to navigate · Enter to select · Esc to cancel" (navigate
# before select), is waiting; also when background-agent status lines are
# drawn above the dialog; a plain idle prompt is not.
#
# Fixture: claude-question-dialog-2.1.339.txt is a real capture; the
# background-agent variant is derived inline from it.
_cq339_fixture="$repo_root/tests/fixtures/claude-question-dialog-2.1.339.txt"

_cq339_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _cq339_row new_footer_fixture 1
    _cq339_row background_agent_lines_above 1
    _cq339_row idle_prompt_not_waiting 0
}

actual() {
    _cq339_row new_footer_fixture "$(waiting_matched claude <"$_cq339_fixture")"

    local bg
    bg=$'● Waiting for 2 background agents to finish\n  ⎿  Agent "scan repo" finished\n  ⎿  Agent "run tests" finished\n\n'
    _cq339_row background_agent_lines_above "$( { printf '%s' "$bg"; cat "$_cq339_fixture"; } | waiting_matched claude)"

    _cq339_row idle_prompt_not_waiting "$(waiting_matched claude <"$repo_root/tests/fixtures/claude-idle-prompt.txt")"
}
