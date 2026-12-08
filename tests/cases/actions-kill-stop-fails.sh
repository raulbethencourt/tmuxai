#!/usr/bin/env bash
# RED (spec 006, case 45): `claude stop` exits non-zero: "failed: could not stop".
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: failed: could not stop "infra" (it may have already ended)
send-keys=0
claude-stop=1
[stop] [737aaf7a]
question: Stop Claude session "infra" in myproj? Every pane showing it stops too. [y/N]
stopping=1
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
actual() {
    as_setup || return 1
    as_sessions 737aaf7a infra
    as_ps 'claude attach 737aaf7a'
    as_stop_rc 1
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
