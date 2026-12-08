#!/usr/bin/env bash
# RED (spec 006, owner decision 2026-12-08: input line holds non-dim typed text: nothing sent, one refusal line.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: myproj is not at an empty prompt (busy, draft text, or not in insert mode)"
}

actual() {
    local plain="$repo_root/tests/fixtures/claude-idle-prompt-typed.txt"
    local esc="$repo_root/tests/fixtures/claude-idle-prompt-typed-esc.txt"
    as_setup || return 1
    as_capture "$plain"
    as_capture_esc "$esc"
    as_stdin $'hello\n'
    as_run reply %1 "$(pane_fingerprint <"$plain")" /dev/pts/9
    as_summary
}
