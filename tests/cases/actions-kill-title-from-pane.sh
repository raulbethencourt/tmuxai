#!/usr/bin/env bash
# Regression (spec 006, kill_resolve_id hardening): the target's own bulk row must match its direct title; a
# lone match in another pane (target row says "other") is refused, no stop.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: refused: cannot tell which Claude session myproj shows (agent view, or no single matching session); reattach it with claude attach to kill it
send-keys=0
claude-stop=0
question: 
stopping=0
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
actual() {
    as_setup || return 1
    as_facts "title=✳ infra"
    as_pane_row %1 "$AS_SB/work/myproj" "other"
    as_pane_row %2 "$AS_SB/work/myproj" "infra"
    as_sessions 3c776427 infra aaaaaaaa other
    as_ps $'-zsh'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
