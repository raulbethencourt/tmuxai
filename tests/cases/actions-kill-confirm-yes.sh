#!/usr/bin/env bash
# RED (spec 006, case 42): with y (also YES with spaces) the prompt shows the stub
# list's name and the project, "stopping…" is printed, exactly one `claude stop <id>`.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

_ok() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: stopped "infra speckit" in myproj; resume with: claude attach 737aaf7a
send-keys=0
claude-stop=1
[stop] [737aaf7a]
question: Stop Claude session "infra speckit" in myproj? Every pane showing it stops too. [y/N]
stopping=1
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
expected() { _ok; _ok; }
_one() {
    as_setup || return 1
    as_sessions 737aaf7a "infra speckit"
    as_ps 'claude attach 737aaf7a'
    as_stdin "$1"
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
actual() { _one $'y\n'; _one $'  YeS \n'; }
