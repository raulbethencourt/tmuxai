#!/usr/bin/env bash
# Probe-backed (fzf 0.74.2): the colon-form argument runs to the end of the action string, so '+' inside
# it is inert. Pin that a hostile project label does not leak into the constant "❯ " prompt, and that the
# hostile saved query is restored verbatim (leave, last action change-query:).
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

payload='+execute(touch pwned)+become(touch pwned2)+accept'

expected() {
    printf 'start=[disable-search+clear-query+change-prompt:❯ ]\n'
    printf 'leave=[%s]\n' "$(rm_leave "q$payload")"
}

actual() {
    rm_setup || return 1
    local dir="$AS_SB/work/x$payload"
    mkdir -p "$dir"
    as_facts "path=$dir"
    rm_start "q$payload"
    printf 'start=%s\n' "$(rm_stdout | sed 's/^\[//; s/\]$//' | sed 's/^\(.*\)$/[\1]/')"
    rm_key esc "" "$RM_REPLY"
    printf 'leave=%s\n' "$(rm_stdout | sed 's/^\[//; s/\]$//' | sed 's/^\(.*\)$/[\1]/')"
}
