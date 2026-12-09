#!/usr/bin/env bash
# RED (spec 007, plan case 25): send-keys fails: 'failed: could not send keys to myproj', and
# exactly one send attempt.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: failed: could not send keys to myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [1]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'1\n'
    as_sendkeys_fail 1
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
}
