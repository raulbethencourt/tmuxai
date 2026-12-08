#!/usr/bin/env bash
# RED: approve on a 2.1.339 AskUserQuestion screen (reordered footer): refused as
# a question, nothing sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: only permission prompts can be approved from the popup"
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-question-dialog-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_run approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
}
