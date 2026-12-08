#!/usr/bin/env bash
# RED (spec 006, kill_resolve_id strict rule): the target's own row must be listed with the same folder
# and title; a lone matching other pane is not enough. (a) own row absent, (b) own row in another folder.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

_refused() {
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
expected() { _refused; _refused; }

_one() {
    as_sessions 3c776427 infra
    as_ps '-zsh'; as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
actual() {
    as_setup || return 1                       # (a) own row absent
    as_facts "title=infra"
    as_pane_row %2 "$AS_SB/work/myproj" "infra"
    _one
    as_setup || return 1                       # (b) own row's folder differs
    as_facts "title=infra"
    as_pane_row %1 "$AS_SB/work/elsewhere" "infra"
    as_pane_row %2 "$AS_SB/work/myproj" "infra"
    _one
}
