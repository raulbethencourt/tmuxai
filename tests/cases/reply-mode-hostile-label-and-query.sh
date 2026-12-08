#!/usr/bin/env bash
# Probe-backed (fzf 0.74.2): the colon-form argument runs to the end of the action string, so '+' inside
# it is inert. Pin that both colon-form outputs end with the hostile text verbatim: the project label
# (start, last action change-prompt:) and the saved query (leave, last action change-query:).
source "$repo_root/tests/fixtures/reply-mode-sandbox.sh"

payload='+execute(touch pwned)+become(touch pwned2)+accept'

expected() {
    printf 'start=[disable-search+clear-query+change-prompt:Reply to x%s> ]\n' "$payload"
    printf 'leave=[%s]\n' "$(rm_leave "q$payload")"
}

actual() {
    rm_setup || return 1
    local dir="$AS_SB/work/x$payload"
    mkdir -p "$dir"
    as_facts "path=$dir"
    rm_start "q$payload"
    printf 'start=%s\n' "$(rm_stdout | sed 's/^\[//; s/\]$//' | sed 's/^\(.*\)$/[\1]/')"
    rm_key esc '' "Reply to x$payload> "
    printf 'leave=%s\n' "$(rm_stdout | sed 's/^\[//; s/\]$//' | sed 's/^\(.*\)$/[\1]/')"
}
