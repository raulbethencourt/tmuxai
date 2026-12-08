#!/usr/bin/env bash
# RED (spec 006, research R1): claude_screen_kind gives `question` when a
# selector footer is in the window. Cases 9b, 10, 11, 12.
# RECONSTRUCTED (not captured, see L10): the roster-below-question shape and
# the "Do you want to ...?" question with an Enter-to-select footer.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_ckq="$repo_root/tests/fixtures"

_ckq_body() {
    _css_transcript; _css_rule
    printf ' Which option do you pick?\n\n ❯ 1. Red\n   2. Blue\n   3. Type something.\n\n Enter to select · ↑/↓ to navigate · Esc to cancel\n'
}
# Footer is 13+ lines from the end unless the roster is stripped first.
_ckq_roster10() { _ckq_body; printf '\n'; _css_roster 10; }
_ckq_dyk() {
    _css_transcript; _css_rule
    printf ' Do you want to use the new layout?\n ❯ 1. Yes\n   2. No\n\n Enter to select · ↑/↓ to navigate · Esc to cancel\n'
}

expected() {
    local l
    for l in roster10 live_askuserquestion multiquestion tasklist do_you_want_footer; do printf '%s\tquestion\n' "$l"; done
}
actual() {
    _css_rows \
        "roster10=_ckq_roster10" \
        "live_askuserquestion=cat '$_ckq/claude-question-dialog.txt'" \
        "multiquestion=cat '$_ckq/claude-dialog-multiquestion.txt'" \
        "tasklist=cat '$_ckq/claude-dialog-tasklist.txt'" \
        "do_you_want_footer=_ckq_dyk"
}
