#!/usr/bin/env bash
# RED (spec 007, plan case 9, structure): a single-pick footer over a layout
# that is not L exactly gives "unreadable".
#
# RECONSTRUCTED (not captured): every variant is derived inline with sed from
# the live tests/fixtures/claude-ask-single-4opt-recommended-2.1.339.txt.
_cqo_dir="$repo_root/tests/fixtures"
_cqo_four="$_cqo_dir/claude-ask-single-4opt-recommended-2.1.339.txt"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

_cqo_v() { sed -E "$@" "$_cqo_four"; }

_cqo_cases() {
    printf '%s\n' no_header header_without_rule blank_between_options unknown_line_between_options \
        two_cursors no_cursor last_row_type_something last_row_typed_text checkbox_rows question_has_option_line
}
_cqo_build() {
    case "$1" in
        no_header) _cqo_v '/^  Ask · Fruit$/d' ;;
        header_without_rule) _cqo_v 's/^  Ask · Fruit$/\n  Ask · Fruit/' ;;
        blank_between_options) _cqo_v 's/^       Soft and creamy\.$/&\n/' ;;
        unknown_line_between_options) _cqo_v 's/^       Soft and creamy\.$/&\n    ↓ 2 more/' ;;
        two_cursors) _cqo_v 's/^    3\. Cherry$/  ❯ 3. Cherry/' ;;
        no_cursor) _cqo_v 's/^  ❯ 1\. /    1. /' ;;
        last_row_type_something) _cqo_v 's/^    5\. Type something else$/    5. Type something./' ;;
        last_row_typed_text) _cqo_v 's/^    5\. Type something else$/    5. my own answer/' ;;
        checkbox_rows) _cqo_v 's/^(  ❯ |    )([1-5])\. /\1\2. [ ] /' ;;
        question_has_option_line) _cqo_v 's/^  Which fruit\?$/&\n    1. Use Redis/' ;;
    esac
}

expected() {
    local l
    for l in $(_cqo_cases); do printf '%s\tunreadable\n' "$l"; done
}
actual() {
    local l
    for l in $(_cqo_cases); do _cqo_build "$l" | _cqo_row "$l"; done
}
