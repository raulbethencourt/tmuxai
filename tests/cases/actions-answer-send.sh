#!/usr/bin/env bash
# RED (spec 007, plan case 13): answer on the 2-option capture with stdin 2 sends exactly one
# `send-keys -t %1 -l 2` (no Enter) and ends in one outcome line.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: sent option 2 "Blue" to myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [2]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'2\n'
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
}
