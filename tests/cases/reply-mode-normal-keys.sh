#!/usr/bin/env bash
# RED (inline reply box, case 17): outside reply mode the six keys print today's default actions with no tmux
# call, with or without a state dir; an unrelated key prints nothing; start without a state dir prints nothing.
# Critic W1: with no state file, normal is decided by FZF_INPUT_STATE=enabled, not by prompt bytes.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    local v
    for v in with-state-dir no-state-dir odd-prompt-enabled; do
        echo "== $v"
        printf 'enter=[accept]\ndouble-click=[accept]\nesc=[abort]\nctrl-c=[abort]\nctrl-q=[abort]\nctrl-d=[delete-char/eof]\nf2=[]\ntmux-calls=0\n'
    done
    printf '== start-no-state-dir\n[]\ntmux-calls=0\n'
}

actual() {
    local v k want
    for v in with-state-dir no-state-dir odd-prompt-enabled; do
        rm_setup || return 1
        [ "$v" = no-state-dir ] && rm_no_state_dir
        echo "== $v"
        for k in enter double-click esc ctrl-c ctrl-q ctrl-d f2; do
            if [ "$v" = odd-prompt-enabled ]; then rm_key "$k" 'q' 'some> ' enabled; else rm_key "$k" 'q' "$RM_NORMAL"; fi
            printf '%s=%s\n' "$k" "$(rm_stdout)"
        done
        printf 'tmux-calls=%s\n' "$(rm_ncalls)"
    done
    rm_setup || return 1
    rm_no_state_dir
    as_capture "$repo_root/tests/fixtures/claude-idle-prompt.txt"
    rm_fzf alt-r ga "$RM_NORMAL"
    rm_run start %1 12345 /dev/pts/9
    echo '== start-no-state-dir'
    rm_stdout; printf 'tmux-calls=%s\n' "$(rm_ncalls)"
}
