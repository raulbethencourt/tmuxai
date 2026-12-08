#!/usr/bin/env bash
# RED (inline reply box, case 4): Alt+R with the focus guard unmarked, or marked on another row, does nothing
# silently (no tmux call, no state file); a following Enter in normal mode is still accept.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    local i
    for i in unmarked other-row; do
        echo "== $i"
        echo '[]'; echo 'tmux-calls=0'; echo 'state=none'
        echo '[accept]'
    done
}

actual() {
    local i fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    for i in unmarked other-row; do
        rm_setup || return 1
        as_capture "$fix"
        [ "$i" = other-row ] && rm_mark %2
        rm_fzf alt-r ga "$RM_NORMAL"
        rm_run start %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $i"
        rm_stdout; printf 'tmux-calls=%s\n' "$(rm_ncalls)"; rm_state
        rm_key enter ga "$RM_NORMAL"
        rm_stdout
    done
}
