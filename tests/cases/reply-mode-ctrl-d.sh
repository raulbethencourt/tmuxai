#!/usr/bin/env bash
# RED (inline reply box, case 15): Ctrl-D in reply mode is delete-char only (never eof, so it cannot close the
# popup), touches neither tmux nor the state file; in normal mode it keeps fzf's delete-char/eof.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    printf '== reply\n[delete-char]\ntmux-calls=0\nstate=present\n== normal\n[delete-char/eof]\ntmux-calls=0\n'
}

actual() {
    rm_setup || return 1
    rm_start ga
    rm_clear_calls
    rm_key ctrl-d '' "$RM_REPLY"
    echo '== reply'
    rm_stdout; printf 'tmux-calls=%s\n' "$(rm_ncalls)"
    if [ -f "$AS_SB/state/reply" ]; then echo state=present; else echo state=none; fi
    rm_setup || return 1
    rm_key ctrl-d '' "$RM_NORMAL"
    echo '== normal'
    rm_stdout; printf 'tmux-calls=%s\n' "$(rm_ncalls)"
}
