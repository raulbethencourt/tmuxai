#!/usr/bin/env bash
# RED (spec 007, plan case 8): the older question layouts (no "Ask · " header,
# older fixtures captured before layout L) have a single-pick footer but are
# not layout L, so they give "unreadable", never "single".
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() {
    local l
    for l in question_dialog question_dialog_2_1_339 dialog_tasklist; do printf '%s\tunreadable\n' "$l"; done
}
actual() {
    _cqo_row question_dialog < "$_cqo_dir/claude-question-dialog.txt"
    _cqo_row question_dialog_2_1_339 < "$_cqo_dir/claude-question-dialog-2.1.339.txt"
    _cqo_row dialog_tasklist < "$_cqo_dir/claude-dialog-tasklist.txt"
}
