#!/usr/bin/env bash
# RED (spec 007, plan case 22, permission; research R4): a permission dialog gives the line that
# points to M-a, no prompt (stdout empty), nothing sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: myproj has a permission prompt open, not a question; use M-a to approve or jump to it"
    echo 'stdout-bytes=0'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch.txt"
    as_setup || return 1
    as_capture "$fix"
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
}
