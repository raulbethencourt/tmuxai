#!/usr/bin/env bash
# RED (spec 006, case 29a, approve half; owner decision B1): process lines that
# would defeat kill's check (`claude agents`, or no attach line) change nothing
# for approve: ps is never called and the key is still sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local v
    for v in agents no-attach; do
        echo "== $v"
        printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: approved once in myproj\n'
        printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
        printf '[send-keys] [-t] [%%1] [-l] [1]\n'
    done
}

actual() {
    local v fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch.txt" text
    for v in agents no-attach; do
        as_setup || return 1
        case $v in agents) text='claude agents' ;; *) text='claude' ;; esac
        as_ps "$text"
        as_capture "$fix"
        as_run approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $v"
        as_summary
        as_sent
    done
}
