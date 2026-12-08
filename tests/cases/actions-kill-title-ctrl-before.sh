#!/usr/bin/env bash
# Guard (spec 006, case 34a): a same-folder pane listed BEFORE the target whose title holds
# ESC bytes is a different title (no duplicate, no crash): kill resolves normally.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: stopped "infra" in myproj; resume with: claude attach 3c776427
send-keys=0
claude-stop=1
[stop] [3c776427]
question: Stop Claude session "infra" in myproj? Every pane showing it stops too. [y/N]
stopping=1
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
actual() {
    as_setup || return 1
    as_facts "title=infra"
    as_pane_row %2 "$AS_SB/work/myproj" $'\e[31mother\e[0m'
    as_pane_row %1 "$AS_SB/work/myproj" "infra"
    as_sessions 3c776427 infra
    as_ps '-zsh'; as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
