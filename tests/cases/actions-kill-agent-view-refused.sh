#!/usr/bin/env bash
# RED (spec 006, case 34): a `claude agents` process line means the pane is in the
# agent view: refused, no prompt, no stop, even when the title is also a session name.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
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
actual() {
    as_setup || return 1
    as_facts "title=2 awaiting input · claude agents"
    as_pane_row %1 "$AS_SB/work/myproj" "2 awaiting input · claude agents"
    as_sessions 3c776427 "2 awaiting input · claude agents"
    as_ps $'/home/u/.local/bin/claude agents\nclaude agents'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
