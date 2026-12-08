#!/usr/bin/env bash
# RED (spec 006, case 39: the capture changes between open and confirm: nothing sent, 'changed since the last refresh'.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: myproj changed since the last refresh; nothing sent"
}

actual() {
    local a="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    local b="$repo_root/tests/fixtures/claude-idle-prompt-agents-footer.txt"
    as_setup || return 1
    as_capture "$a"
    as_capture_then "$b"
    as_stdin $'hello\n'
    as_run reply %1 "$(pane_fingerprint <"$a")" /dev/pts/9
    as_summary
}
