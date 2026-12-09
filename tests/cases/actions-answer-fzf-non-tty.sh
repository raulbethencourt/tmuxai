#!/usr/bin/env bash
# RED guard (spec 007): stdin not a terminal, fzf on PATH: the typed path is used and fzf is never run.
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: sent option 2 "Blue" to myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [2]\nfzf-called=0\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf '1. Red'
    as_stdin $'2\n'
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
    [ -f "$AS_SB/fzf.args" ] && echo fzf-called=1 || echo fzf-called=0
}
