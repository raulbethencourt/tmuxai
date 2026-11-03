#!/usr/bin/env bash
# Pins: waiting_matched claude sees the multi-question (tabbed) AskUserQuestion
# dialog of Claude Code 2.1.317, whose footer is
# "Enter to select · Tab/Arrow keys to navigate · Esc to cancel", and does not
# over-match the same footer quoted in prose high up above an idle prompt.
#
# Fixture provenance: claude-dialog-multiquestion.txt is live-derived from a
# real pane (bottom of the screen).
_cmq_dir="$repo_root/tests/fixtures"

_cmq_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _cmq_row multiquestion_dialog 1
    _cmq_row footer_quoted_high_up_not_waiting 0
}

actual() {
    _cmq_row multiquestion_dialog "$(waiting_matched claude <"$_cmq_dir/claude-dialog-multiquestion.txt")"

    local prose
    prose=$'Earlier the footer read: Enter to select · Tab/Arrow keys to navigate · Esc to cancel\n1\n2\n3\n4\n5\n6\n❯ \n'
    _cmq_row footer_quoted_high_up_not_waiting "$(printf '%s' "$prose" | waiting_matched claude)"
}
