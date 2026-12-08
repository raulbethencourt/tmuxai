#!/usr/bin/env bash
# RED (spec 006, case 44): the resolved id differs after the answer: refused, no stop.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: refused: myproj no longer shows the same Claude session
send-keys=0
claude-stop=0
question: Stop Claude session "infra" in myproj? Every pane showing it stops too. [y/N]
stopping=0
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
actual() {
    as_setup || return 1
    as_sessions 737aaf7a infra 3c776427 other
    as_ps 'claude attach 737aaf7a'
    as_ps_then 'claude attach 3c776427'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
