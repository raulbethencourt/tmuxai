#!/usr/bin/env bash
# RED (spec 007, plan case 9, research R3 rules 3 and 6; gate L8 / task T004).
#
# T004 BRANCH: 1. Down onto "Type something else" moves the "❯" onto that row
# (option 4 loses it) and the footer becomes the INSERT variant ("-- INSERT --
# · ↑/↓ to navigate · Enter to submit · ctrl+g to edit in Nvim"). So:
#   - claude-ask-freetext-focus-2.1.339.txt (live, Claude Code 2.1.340) gives
#     "unreadable" (cursor on the free-text row; footer is not the single-pick one);
#   - claude-ask-last-option-2.1.339.txt (live, 2.1.340) has the cursor on the
#     last real option 4 and the normal footer, so it gives "single" with 4 options.
#
# RECONSTRUCTED (not captured): the first row is derived inline with sed from
# the live 4-option fixture: "  ❯ 5. Type something else", option 1 as
# "    1. Apple (Recommended)".
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() {
    printf '%s\t%s\n' reconstructed_cursor_on_free_text unreadable
    printf '%s\t%s\n' live_freetext_focus unreadable
    printf '%s\t%s\n' live_last_option 'single|Which fruit?|1~Apple (Recommended)|2~Banana|3~Cherry|4~Date'
}
actual() {
    sed -e 's/^  ❯ 1\. Apple (Recommended)$/    1. Apple (Recommended)/' \
        -e 's/^    5\. Type something else$/  ❯ 5. Type something else/' \
        "$_cqo_dir/claude-ask-single-4opt-recommended-2.1.339.txt" | _cqo_row reconstructed_cursor_on_free_text
    _cqo_row live_freetext_focus < "$_cqo_dir/claude-ask-freetext-focus-2.1.339.txt"
    _cqo_row live_last_option < "$_cqo_dir/claude-ask-last-option-2.1.339.txt"
}
