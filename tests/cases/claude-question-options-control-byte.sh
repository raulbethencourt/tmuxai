#!/usr/bin/env bash
# RED (spec 007, plan case 11): a label holding a control byte (0x01) still
# gives "single", with the label exactly as read. Cleaning is the caller's job
# (_tmuxai_sanitize_field, task T030), not the parser's.
#
# RECONSTRUCTED (not captured): derived inline from the live 2-option fixture.
_cqo_dir="$repo_root/tests/fixtures"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

expected() { printf '%s\t%s\n' label_with_control_byte "$(printf 'single|Which color?|1~Red|2~Bl\001ue')"; }
actual() {
    sed 's/^    2\. Blue$/    2. Bl\x01ue/' "$_cqo_dir/claude-ask-single-2opt-2.1.339.txt" | _cqo_row label_with_control_byte
}
