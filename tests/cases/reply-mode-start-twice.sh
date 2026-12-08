#!/usr/bin/env bash
# RED (inline reply box, case 6): Alt+R while already in reply mode does nothing (no tmux call, state file
# unchanged, even with the guard on another row); Enter afterwards still sends to the first target.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    printf 'second-start=[]\ntmux-calls=0\nstate-unchanged=yes\n'
    rm_exp "$(rm_leave ga)" 2 none 'reply submitted to myproj'
    printf '[send-keys] [-t] [%%1] [-l] [--] [hello]\n[send-keys] [-t] [%%1] [Enter]\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt" before after
    rm_setup || return 1
    rm_start ga
    before=$(cksum <"$AS_SB/state/reply")
    rm_mark %2
    rm_clear_calls
    rm_fzf alt-r 'half reply' "$RM_REPLY"
    rm_run start %2 "$(pane_fingerprint <"$fix")" /dev/pts/9
    after=$(cksum <"$AS_SB/state/reply")
    printf 'second-start=%s\ntmux-calls=%s\n' "$(rm_stdout)" "$(rm_ncalls)"
    [ "$before" = "$after" ] && echo 'state-unchanged=yes' || echo 'state-unchanged=no'
    rm_clear_calls
    rm_send hello
    rm_summary
    as_sent
}
