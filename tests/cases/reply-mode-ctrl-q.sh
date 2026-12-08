#!/usr/bin/env bash
# RED (inline reply box, case 14): Ctrl-Q in reply mode shows the cancel line and aborts (popup closes);
# in normal mode it is a plain abort with no tmux call.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    echo '== reply'
    rm_exp 'abort' 0 none "$RM_CANCEL"
    echo '== normal'
    printf '[abort]\ntmux-calls=0\n'
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_clear_calls
    rm_key ctrl-q 'typed text' "$RM_REPLY"
    echo '== reply'
    rm_summary
    rm_setup || return 1
    rm_key ctrl-q 'ga' "$RM_NORMAL"
    echo '== normal'
    rm_stdout; printf 'tmux-calls=%s\n' "$(rm_ncalls)"
}
