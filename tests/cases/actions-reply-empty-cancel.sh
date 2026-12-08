#!/usr/bin/env bash
# RED (spec 006, case 38: empty line gives 'nothing sent'; EOF gives 'cancelled'.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "nothing sent (empty reply)"
    as_expected_refusal "reply cancelled, nothing sent"
}

one() { # [STDIN]
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    as_setup || return 1
    as_capture "$fix"
    [ $# -eq 0 ] || as_stdin "$1"
    as_run reply %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
}

actual() {
    one $'\n'
    one
}
