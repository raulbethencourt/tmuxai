#!/usr/bin/env bash
# Pins: a Claude tool-permission dialog ("Do you want to ...?") is waiting,
# the existing selector footer still is, and prose / plain idle prompt are not.
#
# Fixture provenance: claude-permission-dialog-*.txt are RECONSTRUCTED from
# Claude Code's known dialog layout (no live pane showed one when written);
# the selector-footer and idle-prompt cases are live-derived or inline.
_cpd_dir="$repo_root/tests/fixtures"

_cpd_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _cpd_row bash_dialog 1
    _cpd_row edit_dialog 1
    _cpd_row selector_footer_still_waiting 1
    _cpd_row dialog_prose_high_up_not_waiting 0
    _cpd_row idle_prompt_not_waiting 0
}

actual() {
    _cpd_row bash_dialog "$(waiting_matched claude <"$_cpd_dir/claude-permission-dialog-bash.txt")"
    _cpd_row edit_dialog "$(waiting_matched claude <"$_cpd_dir/claude-permission-dialog-edit.txt")"

    local footer
    footer=$'Which option?\n\n 1. A\n 2. B\n\nEnter to select · ↑/↓ to navigate · Esc to cancel'
    _cpd_row selector_footer_still_waiting "$(printf '%s\n' "$footer" | waiting_matched claude)"

    local prose
    prose=$'Earlier it asked: Do you want to proceed?\n1\n2\n3\n4\n5\n6\n❯ \n'
    _cpd_row dialog_prose_high_up_not_waiting "$(printf '%s' "$prose" | waiting_matched claude)"

    _cpd_row idle_prompt_not_waiting "$(waiting_matched claude <"$_cpd_dir/claude-idle-prompt.txt")"
}
