#!/usr/bin/env bash
# RED (spec 006, case 28): approve on an AskUserQuestion screen (matching
# fingerprint): nothing sent, "only permission prompts".
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: only permission prompts can be approved from the popup"
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-question-dialog.txt"
    as_setup || return 1
    as_capture "$fix"
    as_run approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
}
