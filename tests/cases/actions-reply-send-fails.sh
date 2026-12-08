#!/usr/bin/env bash
# RED (spec 006, case 35b: text send fails: 'could not send keys', and no Enter call.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: failed: could not send keys to myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [--] [hello]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'hello\n'
    as_sendkeys_fail 1
    as_run reply %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
}
