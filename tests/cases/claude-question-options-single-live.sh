#!/usr/bin/env bash
# RED (spec 007, plan cases 1 to 4): claude_question_options over the LIVE
# single-pick fixtures (captured on Claude Code 2.1.339) gives "single", the
# question, then one N<TAB>label line per real option. The free-text row is
# never output. The attached-background capture has no rule below the footer.
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() {
    printf '%s\t%s\n' two_option 'single|Which color?|1~Red|2~Blue'
    printf '%s\t%s\n' four_option_recommended 'single|Which fruit?|1~Apple (Recommended)|2~Banana|3~Cherry|4~Date'
    printf '%s\t%s\n' four_option_cursor_on_2 'single|Which fruit?|1~Apple (Recommended)|2~Banana|3~Cherry|4~Date'
    printf '%s\t%s\n' attached_background 'single|Which color?|1~Red|2~Blue'
}
actual() {
    _cqo_row two_option < "$_cqo_dir/claude-ask-single-2opt-2.1.339.txt"
    _cqo_row four_option_recommended < "$_cqo_dir/claude-ask-single-4opt-recommended-2.1.339.txt"
    _cqo_row four_option_cursor_on_2 < "$_cqo_dir/claude-ask-single-4opt-cursor2-2.1.339.txt"
    _cqo_row attached_background < "$_cqo_dir/claude-ask-attached-bg-2.1.339.txt"
}
