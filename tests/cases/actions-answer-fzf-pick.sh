#!/usr/bin/env bash
# RED (spec 007): terminal stdin + fzf on PATH: the options go to fzf as "N. label" lines, the
# question is the header, the prompt names the project, digits 1..N are bound; the picked line
# is sent as one literal digit and ends in the usual outcome.
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: sent option 2 "Blue" to myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [2]\n'
    printf 'fzf-stdin:\n1. Red\n2. Blue\n'
    printf 'header-has-question=1\nprompt-has-project=1\nbind-1=1\nbind-2=1\nbind-3=0\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf '2. Blue'
    as_run_tty answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
    as_fzf_report
}
