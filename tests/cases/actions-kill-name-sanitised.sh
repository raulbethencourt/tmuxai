#!/usr/bin/env bash
# RED (spec 006, case 48): a session name holding an escape byte is shown sanitised
# in the prompt and in the outcome line (no raw ESC reaches the terminal or tmux).
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: stopped "a[31mb" in myproj; resume with: claude attach 737aaf7a
send-keys=0
claude-stop=1
[stop] [737aaf7a]
question: Stop Claude session "a[31mb" in myproj? Every pane showing it stops too. [y/N]
stopping=1
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
actual() {
    as_setup || return 1
    as_sessions 737aaf7a 'a\u001b[31mb'
    as_ps 'claude attach 737aaf7a'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
