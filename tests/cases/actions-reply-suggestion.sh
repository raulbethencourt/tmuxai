#!/usr/bin/env bash
# RED (spec 006, owner decision 2026-12-08: input line holds only a dim suggestion (plain capture shows it, -e capture wraps it in SGR 2): reply submits like case 35. Fingerprint is of the plain text, suggestion included.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: reply submitted to myproj\n'
    printf 'send-keys=2\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [--] [hello]\n[send-keys] [-t] [%%1] [Enter]\n'
}

actual() {
    local plain="$repo_root/tests/fixtures/claude-idle-prompt-suggestion.txt"
    local esc="$repo_root/tests/fixtures/claude-idle-prompt-suggestion-esc.txt"
    as_setup || return 1
    as_capture "$plain"
    as_capture_esc "$esc"
    as_stdin $'hello\n'
    as_run reply %1 "$(pane_fingerprint <"$plain")" /dev/pts/9
    as_summary
    as_sent
}
