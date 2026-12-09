#!/usr/bin/env bash
# RED (spec 007): reply with stdin `/compact` sends it literally then Enter, reported as submitted.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: reply submitted to myproj\n'
    printf 'send-keys=2\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [--] [/compact]\n[send-keys] [-t] [%%1] [Enter]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'/compact\n'
    as_run reply %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
}
