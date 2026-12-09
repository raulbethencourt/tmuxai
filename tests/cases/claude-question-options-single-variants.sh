#!/usr/bin/env bash
# RED (spec 007, plan case 10): variants of the 2-option screen that must
# still give "single": a question wrapped onto two lines (joined with one
# space), five roster rows after the footer (none starting with "❯ "), and a
# task-list block after the footer.
#
# RECONSTRUCTED (not captured): derived inline from the live
# tests/fixtures/claude-ask-single-2opt-2.1.339.txt, with the roster and
# task-list builders of tests/fixtures/claude-screen-shapes.sh.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_cqo_dir="$repo_root/tests/fixtures"
_cqo_two="$_cqo_dir/claude-ask-single-2opt-2.1.339.txt"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() {
    printf '%s\t%s\n' wrapped_question 'single|Which color would you like to use for the theme?|1~Red|2~Blue'
    printf '%s\t%s\n' five_roster_rows 'single|Which color?|1~Red|2~Blue'
    printf '%s\t%s\n' tasklist_after_footer 'single|Which color?|1~Red|2~Blue'
}
actual() {
    sed 's/^  Which color?$/  Which color would you like\n  to use for the theme?/' "$_cqo_two" | _cqo_row wrapped_question
    { cat "$_cqo_two"; printf '\n'; _css_roster 5; } | _cqo_row five_roster_rows
    { cat "$_cqo_two"; _css_tasklist; } | _cqo_row tasklist_after_footer
}
