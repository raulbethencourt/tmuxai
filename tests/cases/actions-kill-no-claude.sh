#!/usr/bin/env bash
# RED (spec 006, case 46): claude absent from PATH: "the claude command was not found", no prompt.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    cat <<'OUT'
outcome client=/dev/pts/9 literal=yes: tmuxai: failed: the claude command was not found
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
    as_no_claude
    as_ps 'claude attach 737aaf7a'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
