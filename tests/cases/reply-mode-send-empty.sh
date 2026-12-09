#!/usr/bin/env bash
# RED (inline reply box, case 11): Enter with an empty or blank reply sends nothing, silently, no tmux call:
# leave actions, state file gone.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    local t
    for t in empty blank tabs; do
        echo "== $t"
        rm_exp "$(rm_leave ga)" 0 none
        echo 'tmux-calls=0'
    done
}

actual() {
    local t q
    for t in empty blank tabs; do
        q=''; [ "$t" = blank ] && q='   '; [ "$t" = tabs ] && q=$'\t \t'
        rm_setup || return 1
        rm_start ga
        rm_clear_calls
        rm_send "$q"
        echo "== $t"
        rm_summary; printf 'tmux-calls=%s\n' "$(rm_ncalls)"
    done
}
