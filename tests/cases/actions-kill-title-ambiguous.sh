#!/usr/bin/env bash
# RED (spec 006, cases 34b, 34c, 34d): ambiguous or unmatched title fallback is
# refused with no prompt and no stop: (b) same title in another pane of the folder,
# (c) two sessions share name and folder, (d) title matches nothing / is empty.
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
expected() { _refused; _refused; _refused; _refused; }

_one() { # TITLE, then pane-row/session setup done by caller after as_setup
    as_ps '-zsh'; as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
actual() {
    as_setup || return 1                       # 34b
    as_facts "title=infra"
    as_pane_row %1 "$AS_SB/work/myproj" "infra"
    as_pane_row %2 "$AS_SB/work/myproj" "✳ infra"
    as_sessions 3c776427 infra
    _one
    as_setup || return 1                       # 34c
    as_facts "title=infra"
    as_pane_row %1 "$AS_SB/work/myproj" "infra"
    as_sessions 3c776427 infra aaaaaaaa infra
    _one
    as_setup || return 1                       # 34d, no match
    as_facts "title=nobody"
    as_pane_row %1 "$AS_SB/work/myproj" "nobody"
    as_sessions 3c776427 infra
    _one
    as_setup || return 1                       # 34d, empty title
    as_facts "title="
    as_pane_row %1 "$AS_SB/work/myproj" ""
    as_sessions 3c776427 infra
    _one
}
