#!/usr/bin/env bash
# RED (spec 007, plan case 22, several parts; research R4): the tabbed live capture gives
# "has several parts", no prompt (stdout empty), nothing sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: myproj's question has several parts; answer it in the pane"
    echo 'stdout-bytes=0'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-tabs-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
}
