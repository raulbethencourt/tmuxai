#!/usr/bin/env bash
# RED (spec 006, research R1): claude_screen_kind gives `permission` for a
# bottom-anchored tool-permission dialog with the cursor on option 1 "Yes".
# Cases 1-5, 9, 9a. Live fixtures: fetch, write. Existing: bash, edit.
# RECONSTRUCTED (not captured, see L10): the two-line wrapped question and the
# task-list / roster shapes below a dialog, built in claude-screen-shapes.sh.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_ckp="$repo_root/tests/fixtures"

_ckp_wrap2() {
    _css_transcript; _css_rule
    printf ' Fetch\n\n Do you want to allow Claude to fetch this content from the\n example site?\n ❯ 1. Yes\n'
    _css_opts
}
_ckp_tasklist() { _css_dialog; printf '\n'; _css_tasklist; }
_ckp_roster2() { _css_dialog; printf '\n'; _css_roster 3; }
# 10 roster rows: without the roster strip option 1 is 13+ lines from the end.
_ckp_roster10() { _css_dialog; printf '\n'; _css_roster 10; }

expected() {
    local l
    for l in fetch_live write_live bash edit wrap2 tasklist roster3 roster10; do printf '%s\tpermission\n' "$l"; done
}
actual() {
    _css_rows \
        "fetch_live=cat '$_ckp/claude-permission-dialog-fetch.txt'" \
        "write_live=cat '$_ckp/claude-permission-dialog-write.txt'" \
        "bash=cat '$_ckp/claude-permission-dialog-bash.txt'" \
        "edit=cat '$_ckp/claude-permission-dialog-edit.txt'" \
        "wrap2=_ckp_wrap2" "tasklist=_ckp_tasklist" "roster3=_ckp_roster2" "roster10=_ckp_roster10"
}
