#!/usr/bin/env bash
# Pins: working_matched claude is 1 for an idle main loop with background
# subagents in flight ("← N agents" footer + "● main" / "◯ <subagent>"
# roster), 0 for a plain idle prompt (product decision: stays done); and
# classify_state's optional third argument (working-match flag).
#
# Fixture provenance: claude-subagents-running.txt was CAPTURED LIVE
# (read-only capture-pane of a real claude pane), ANSI stripped, trailing
# whitespace trimmed. claude-idle-prompt.txt is that same screen with the
# agents footer and roster removed.
_csw_dir="$repo_root/tests/fixtures"

_csw_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _csw_row subagents_running 1
    _csw_row idle_prompt_no_subagents 0
    _csw_row unknown_agent 0
    _csw_row empty_agent 0
    _csw_row working_flag_idle_screen working
    _csw_row waiting_beats_working_flag waiting
    _csw_row two_arg_unchanged done
    _csw_row two_arg_recent_change working
    _csw_row explicit_zero_flag done
}

actual() {
    _csw_row subagents_running "$(working_matched claude <"$_csw_dir/claude-subagents-running.txt" 2>&1)"
    _csw_row idle_prompt_no_subagents "$(working_matched claude <"$_csw_dir/claude-idle-prompt.txt" 2>&1)"
    _csw_row unknown_agent "$(working_matched nosuchagent <"$_csw_dir/claude-subagents-running.txt" 2>&1)"
    _csw_row empty_agent "$(working_matched '' <"$_csw_dir/claude-subagents-running.txt" 2>&1)"
    _csw_row working_flag_idle_screen "$(classify_state 0 5 1)"
    _csw_row waiting_beats_working_flag "$(classify_state 1 5 1)"
    _csw_row two_arg_unchanged "$(classify_state 0 5)"
    _csw_row two_arg_recent_change "$(classify_state 0 0)"
    _csw_row explicit_zero_flag "$(classify_state 0 5 0)"
}
