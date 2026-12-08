#!/usr/bin/env bash
# RED (spec 006, case 34e): an exact attach line wins over an ambiguous title.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: stopped "alpha" in myproj; resume with: claude attach 737aaf7a
send-keys=0
claude-stop=1
[stop] [737aaf7a]
question: Stop Claude session "alpha" in myproj? Every pane showing it stops too. [y/N]
stopping=1
esc-in-stdout=0
stderr=empty
exit=0
OUT
}
actual() {
    as_setup || return 1
    as_facts "title=dup"
    as_pane_row %1 "$AS_SB/work/myproj" "dup"
    as_pane_row %2 "$AS_SB/work/myproj" "dup"
    as_sessions 737aaf7a alpha 3c776427 dup aaaaaaaa dup
    as_ps $'-zsh\nclaude attach 737aaf7a'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
