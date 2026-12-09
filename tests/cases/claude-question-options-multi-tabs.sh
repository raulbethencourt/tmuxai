#!/usr/bin/env bash
# RED (spec 007, plan cases 5, 6): the live multi-pick fixtures (cursor on an
# option, cursor on Submit) give "multi"; the live tabbed fixture and the
# older tabbed fixture give "tabs".
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() {
    printf '%s\t%s\n' multi_cursor_on_option multi
    printf '%s\t%s\n' multi_cursor_on_submit multi
    printf '%s\t%s\n' tabs_live tabs
    printf '%s\t%s\n' tabs_older_fixture tabs
}
actual() {
    _cqo_row multi_cursor_on_option < "$_cqo_dir/claude-ask-multi-2.1.339.txt"
    _cqo_row multi_cursor_on_submit < "$_cqo_dir/claude-ask-multi-submit-2.1.339.txt"
    _cqo_row tabs_live < "$_cqo_dir/claude-ask-tabs-2.1.339.txt"
    _cqo_row tabs_older_fixture < "$_cqo_dir/claude-dialog-multiquestion.txt"
}
