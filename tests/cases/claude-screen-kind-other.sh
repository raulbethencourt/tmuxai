#!/usr/bin/env bash
# RED (spec 006, research R1): claude_screen_kind gives `other` for everything
# that is not a safe permission dialog, question or empty prompt.
# Cases 6, 7, 8, 9c, 13-19 (13 cursor on option 2, 14 "Yes, and don't ask
# again", 15 not applicable here, 16 live working screen, 17 draft text,
# 18 no -- INSERT --, 19 empty input).
# RECONSTRUCTED (not captured, see L10): the three-line wrap, the dialog above
# a prompt block, the prose line below a dialog, the quoted dialog above a
# prompt with a roster, and the draft / no-INSERT prompt variants.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_cko="$repo_root/tests/fixtures"

_cko_wrap3() {
    _css_transcript; _css_rule
    printf ' Do you want to allow Claude to fetch this\n content from the example\n site?\n ❯ 1. Yes\n'
    _css_opts
}
_cko_above_prompt() { _css_dialog; printf '\n'; _css_promptblock; }
_cko_prose() { _css_dialog; printf '\n Claude is thinking about the answer.\n'; }
_cko_quoted_roster() { _css_dialog; printf '\n● That was the dialog I saw.\n\n'; _css_promptblock; _css_roster 6; }
_cko_cursor2() {
    _css_transcript; _css_rule
    printf ' Do you want to allow Claude to fetch this content?\n   1. Yes\n ❯ 2. Yes, and don'"'"'t ask again for example.org\n   3. No, and tell Claude what to do differently (esc)\n'
}
_cko_dontask() {
    _css_transcript; _css_rule
    printf ' Do you want to allow Claude to fetch this content?\n ❯ 1. Yes, and don'"'"'t ask again for example.org\n   2. Yes\n   3. No\n'
}
_cko_draft() { _css_transcript; _css_promptblock "" "half typed draft"; }
_cko_noinsert() { _css_transcript; _css_promptblock noinsert; }
_cko_empty() { :; }

expected() {
    local l
    for l in wrap3 dialog_above_prompt dialog_prose_below quoted_dialog_roster cursor_on_2 dont_ask_again working_live draft_text no_insert empty_input; do
        printf '%s\tother\n' "$l"
    done
}
actual() {
    _css_rows \
        "wrap3=_cko_wrap3" "dialog_above_prompt=_cko_above_prompt" \
        "dialog_prose_below=_cko_prose" "quoted_dialog_roster=_cko_quoted_roster" \
        "cursor_on_2=_cko_cursor2" "dont_ask_again=_cko_dontask" \
        "working_live=cat '$_cko/claude-working-prompt.txt'" \
        "draft_text=_cko_draft" "no_insert=_cko_noinsert" "empty_input=_cko_empty"
}
