#!/usr/bin/env bash
# RED (spec 007): fzf exiting 130 (Esc / Ctrl-C) is a cancel: one outcome line, nothing sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    as_expected_refusal "answer cancelled, nothing sent"
    printf 'fzf-called=1\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf
    as_run_tty answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
    [ -f "$AS_SB/fzf.args" ] && echo fzf-called=1 || echo fzf-called=0
}
