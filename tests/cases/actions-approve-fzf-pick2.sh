#!/usr/bin/env bash
# RED (Alt+A picker): picking option 2 sends one literal 2 (no Enter) and the outcome names the label.
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: sent option 2 "Yes, and don'"'"'t ask again for example.org" to myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [2]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf "2. Yes, and don't ask again for example.org"
    as_run_tty approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
}
