#!/usr/bin/env bash
# RED (spec 006, case 27): approve on a permission screen whose fingerprint
# differs from the one seen: nothing sent, "changed since the last refresh".
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: myproj changed since the last refresh; nothing sent"
}

actual() {
    as_setup || return 1
    as_capture "$repo_root/tests/fixtures/claude-permission-dialog-fetch.txt"
    as_run approve %1 12345 /dev/pts/9
    as_summary
}
