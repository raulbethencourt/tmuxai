#!/usr/bin/env bash
# RED: claude_screen_kind on Claude Code 2.1.339 footers. Permission footers are
# a " · " list with "Esc to cancel" anywhere (write, fetch); the question footer
# is reordered. Fixtures are derived from the existing captures, footer swapped.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_ck339="$repo_root/tests/fixtures"

expected() { printf 'write_2.1.339\tpermission\nfetch_2.1.339\tpermission\nquestion_2.1.339\tquestion\n'; }
actual() {
    _css_rows \
        "write_2.1.339=cat '$_ck339/claude-permission-dialog-write-2.1.339.txt'" \
        "fetch_2.1.339=cat '$_ck339/claude-permission-dialog-fetch-2.1.339.txt'" \
        "question_2.1.339=cat '$_ck339/claude-question-dialog-2.1.339.txt'"
}
