#!/usr/bin/env bash
# RED (Alt+A picker): terminal + fzf: options go to fzf as "N. label", the question is the header,
# the prompt names the project; picking 1 sends one literal 1 and keeps "approved once".
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: approved once in myproj\n'
    printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
    printf '[send-keys] [-t] [%%1] [-l] [1]\n'
    printf 'fzf-stdin:\n1. Yes\n2. Yes, and don'"'"'t ask again for example.org\n3. No, and tell Claude what to do differently (esc)\n'
    printf 'header-has-question=1\nprompt-has-project=1\nbind-1=1\nbind-3=1\nbind-4=0\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf '1. Yes'
    as_run_tty approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    as_sent
    printf 'fzf-stdin:\n'; cat "$AS_SB/fzf.in" 2>/dev/null
    printf 'header-has-question=%s\n' "$(grep -c 'Do you want to allow Claude to fetch this content?' "$AS_SB/fzf.args" 2>/dev/null)"
    printf 'prompt-has-project=%s\n' "$(grep -c myproj "$AS_SB/fzf.args" 2>/dev/null)"
    local d
    for d in 1 3 4; do printf 'bind-%s=%s\n' "$d" "$(grep -cE "(^|[=,])$d:" "$AS_SB/fzf.args" 2>/dev/null)"; done
}
