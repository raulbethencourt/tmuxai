#!/usr/bin/env bash
# RED (spec 007, plan case 7): screens with no question footer at the bottom
# give "none": the answered question, the idle and working prompts, a
# permission dialog, and empty input.
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() {
    local l
    for l in answered idle_prompt working_prompt permission_dialog empty_input; do printf '%s\tnone\n' "$l"; done
}
actual() {
    _cqo_row answered < "$_cqo_dir/claude-ask-answered-2.1.339.txt"
    _cqo_row idle_prompt < "$_cqo_dir/claude-idle-prompt.txt"
    _cqo_row working_prompt < "$_cqo_dir/claude-working-prompt.txt"
    _cqo_row permission_dialog < "$_cqo_dir/claude-permission-dialog-fetch-2.1.339.txt"
    _cqo_row empty_input < /dev/null
}
