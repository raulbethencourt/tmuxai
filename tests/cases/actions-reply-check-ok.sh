#!/usr/bin/env bash
# RED (inline reply box, case 1): `reply-check` on an idle prompt with a matching fingerprint prints the
# project label on stdout, shows no outcome line, sends nothing, asks ps nothing, exits 0.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'send-keys=0\nps=0\nstderr=empty\nexit=0\nstdout=[myproj]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    as_setup || return 1
    as_capture "$fix"
    as_run reply-check %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_outcomes
    printf 'send-keys=%s\nps=%s\n' "$(as_sent | grep -c .)" "$(as_calls ps | grep -c .)"
    if [ -s "$AS_SB/stderr" ]; then echo 'stderr=non-empty'; else echo 'stderr=empty'; fi
    printf 'exit=%s\nstdout=[%s]\n' "$AS_RC" "$(as_stdout)"
}
