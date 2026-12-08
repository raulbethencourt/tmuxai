#!/usr/bin/env bash
# RED (spec 006, case 35a: text send ok, Enter send fails: one outcome line, no further send-keys.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: failed: the text reached myproj but Enter was not sent; the text may remain in its input\n'
    printf 'send-keys=2\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'hello\n'
    as_sendkeys_fail 2
    as_run reply %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
}
