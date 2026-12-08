#!/usr/bin/env bash
# RED (inline reply box, case 5): Alt+R on a busy screen prints nothing, shows exactly one refusal line
# (from reply-check), writes no state file; a following Enter in normal mode is accept and adds no line.
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

expected() {
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: refused: myproj is not at an empty prompt (busy, draft text, or not in insert mode)\n'
    printf '[]\nstate=none\n[accept]\nlines-after-enter=0\n'
}

actual() {
    rm_setup || return 1
    rm_start ga claude-working-prompt.txt
    as_outcomes; rm_stdout; rm_state
    rm_clear_calls
    rm_key enter ga "$RM_NORMAL"
    rm_stdout
    printf 'lines-after-enter=%s\n' "$(as_outcomes | grep -c .)"
}
