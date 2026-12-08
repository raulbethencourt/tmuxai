#!/usr/bin/env bash
# RED (spec 006, case 26): approve on a permission screen with a matching
# fingerprint sends exactly one `send-keys -t %1 -l 1` (no Enter), ends in one
# outcome line naming the project, and never calls ps.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: approved once in myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [1]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch.txt" fp
    as_setup || return 1
    fp=$(pane_fingerprint <"$fix")
    as_capture "$fix"
    as_run approve %1 "$fp" /dev/pts/9
    as_summary
    as_sent
}
