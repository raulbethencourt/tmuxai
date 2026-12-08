#!/usr/bin/env bash
# RED (inline reply box, case 18; critic W1, W4): "lost" states fail closed: nothing sent, one cancel line,
# reset actions (Ctrl-Q: abort), state file removed. With no state file the decision is FZF_INPUT_STATE
# (disabled = lost), never prompt bytes. Enter, Esc and Ctrl-C are covered in (a) and (b).
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    local k
    for k in enter esc ctrl-c; do
        echo "== a $k (state file, UI never applied start)"; rm_exp "$RM_RESET" 0 none "$RM_CANCEL"
        echo "== b $k (no state file, reply UI)";            rm_exp "$RM_RESET" 0 none "$RM_CANCEL"
        echo "== c $k (b, no state dir)";                    rm_exp "$RM_RESET" 0 none "$RM_CANCEL"
        echo "== f $k (no state file, normal prompt, search disabled)"; rm_exp "$RM_RESET" 0 none "$RM_CANCEL"
    done
    for k in ctrl-d double-click; do
        echo "== b $k"; rm_exp "$RM_RESET" 0 none "$RM_CANCEL"
    done
    echo "== d ctrl-q"; rm_exp abort 0 none "$RM_CANCEL"
    echo "== e other prompt"; rm_exp "$RM_RESET" 0 none "$RM_CANCEL"
}

actual() {
    local k
    for k in enter esc ctrl-c; do
        rm_setup || return 1; rm_start ga; rm_clear_calls
        rm_key "$k" ga "$RM_NORMAL" enabled
        echo "== a $k (state file, UI never applied start)"; rm_summary

        rm_setup || return 1
        rm_key "$k" hello "$RM_REPLY" disabled
        echo "== b $k (no state file, reply UI)"; rm_summary

        rm_setup || return 1; rm_no_state_dir
        rm_key "$k" hello "$RM_REPLY" disabled
        echo "== c $k (b, no state dir)"; rm_summary

        rm_setup || return 1
        rm_key "$k" ga "$RM_NORMAL" disabled
        echo "== f $k (no state file, normal prompt, search disabled)"; rm_summary
    done
    for k in ctrl-d double-click; do
        rm_setup || return 1
        rm_key "$k" hello "$RM_REPLY" disabled
        echo "== b $k"; rm_summary
    done
    rm_setup || return 1
    rm_key ctrl-q hello "$RM_REPLY" disabled
    echo "== d ctrl-q"; rm_summary
    rm_setup || return 1; rm_start ga; rm_clear_calls
    rm_key enter hello 'Reply to other> ' disabled
    echo "== e other prompt"; rm_summary
}
