#!/usr/bin/env bash
# RED (spec 006, case 43): empty answer, n, or EOF cancels: no `claude stop`, "kill cancelled".
source "$repo_root/tests/fixtures/actions-sandbox.sh"

_c() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: kill cancelled, nothing stopped
send-keys=0
claude-stop=0
question: Stop Claude session "infra" in myproj? Every pane showing it stops too. [y/N]
stopping=0
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
expected() { _c; _c; _c; }
_one() {
    as_setup || return 1
    as_sessions 737aaf7a infra
    as_ps 'claude attach 737aaf7a'
    [ "$1" = EOF ] || as_stdin "$1"
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
actual() { _one $'\n'; _one $'n\n'; _one EOF; }
