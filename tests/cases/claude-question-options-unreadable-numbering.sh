#!/usr/bin/env bash
# RED (spec 007, plan case 9, numbering and label): a single-pick footer whose
# option numbers or labels break data-model "N runs 1, 2, ... with no gap or
# repeat; label non-empty; at most 8" gives "unreadable".
#
# RECONSTRUCTED (not captured): every variant is derived inline with sed from
# the live tests/fixtures/claude-ask-single-4opt-recommended-2.1.339.txt; the
# 9-option screen is built from the same fixture's header and footer.
_cqo_dir="$repo_root/tests/fixtures"
_cqo_four="$_cqo_dir/claude-ask-single-4opt-recommended-2.1.339.txt"
# One row per scenario: label<TAB>verdict lines joined with "|", TAB shown as "~".
_cqo_row() { printf '%s\t%s\n' "$1" "$(claude_question_options 2>&1 | tr '\t' '~' | paste -sd"|")"; }

# Numbers 1, 3, 4, 5 then the free-text row as 6 (highest first so no row is renumbered twice).
_cqo_gap() {
    sed -e 's/^    5\. Type something else$/    6. Type something else/' -e 's/^    4\. Date$/    5. Date/' \
        -e 's/^    3\. Cherry$/    4. Cherry/' -e 's/^    2\. Banana$/    3. Banana/' "$_cqo_four"
}
# Numbers 1, 1, 3, 4 then the free-text row as 5.
_cqo_repeat() { sed 's/^    2\. Banana$/    1. Banana/' "$_cqo_four"; }
_cqo_empty_label() { sed 's/^    2\. Banana$/    2./' "$_cqo_four"; }
# Nine real options (over the cap of 8) and the free-text row as the two-digit row 10.
_cqo_nine() {
    local i
    sed -n '1,/^  Which fruit?$/p' "$_cqo_four"
    printf '  ❯ 1. Opt1\n'
    for i in 2 3 4 5 6 7 8 9; do printf '    %s. Opt%s\n' "$i" "$i"; done
    printf '    10. Type something else\n\n'
    sed -n '/to navigate/,$p' "$_cqo_four"
}

expected() {
    local l
    for l in gap repeat empty_label nine_options; do printf '%s\tunreadable\n' "$l"; done
}
actual() {
    _cqo_gap | _cqo_row gap
    _cqo_repeat | _cqo_row repeat
    _cqo_empty_label | _cqo_row empty_label
    _cqo_nine | _cqo_row nine_options
}
