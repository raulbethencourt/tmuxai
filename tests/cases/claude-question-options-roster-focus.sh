#!/usr/bin/env bash
# RED (spec 007, plan case 9 last item, research R3 rule 1): when the "❯ "
# focus marker sits on the subagent roster main row below the dialog, keyboard
# focus is on the roster and a digit's target is unknown: "unreadable".
#
# RECONSTRUCTED (not captured): the 2-option live fixture with roster rows
# appended after the footer, main row "❯ ● main" instead of "  ● main" (the
# shape tests/cases/claude-subagents-working-roster-variants.sh pins).
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

_cqo_focused() {
    cat "$_cqo_dir/claude-ask-single-2opt-2.1.339.txt"
    printf '\n'
    _css_roster 3 | sed 's/^  ● main/❯ ● main/'
}

expected() { printf '%s\t%s\n' roster_main_row_focused unreadable; }
actual() { _cqo_focused | _cqo_row roster_main_row_focused; }
