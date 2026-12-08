#!/usr/bin/env bash
# RED (inline reply box, case 16): a double-click in reply mode is ignored (no output, no tmux call, state kept,
# a later Enter still sends to the locked pane); in normal mode it is accept.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    printf '== reply\n[]\ntmux-calls=0\nstate=present\nsend-keys=2\n== normal\n[accept]\n'
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_clear_calls
    rm_key double-click 'hello' "$RM_REPLY"
    echo '== reply'
    rm_stdout; printf 'tmux-calls=%s\n' "$(rm_ncalls)"
    if [ -f "$AS_SB/state/reply" ]; then echo state=present; else echo state=none; fi
    rm_send hello
    printf 'send-keys=%s\n' "$(as_sent | grep -c .)"
    rm_setup || return 1
    rm_key double-click '' "$RM_NORMAL"
    echo '== normal'
    rm_stdout
}
