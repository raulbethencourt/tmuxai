#!/usr/bin/env bash
# RED: the lister saw the "● " blink state, approve captures the two-space state
# of the same dialog: the fingerprints must still match and one "1" is sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'send-keys=1\n'
    printf '[send-keys] [-t] [%%1] [-l] [1]\n'
}

actual() {
    local d="$repo_root/tests/fixtures"
    as_setup || return 1
    as_capture "$d/claude-permission-dialog-bash-live.txt"
    as_run approve %1 "$(pane_fingerprint <"$d/claude-permission-dialog-bash-live-blink-on.txt")" /dev/pts/9
    printf 'send-keys=%s\n' "$(as_sent | grep -c .)"
    as_sent
}
