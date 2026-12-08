#!/usr/bin/env bash
# RED (spec 006, case 34a): no attach line, title (glyph stripped) matches exactly one
# session in the folder and is unique among its panes: prompt shows name and project,
# one `claude stop` with that id.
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
    as_facts "title=✳ infra"
    as_pane_row %1 "$AS_SB/work/myproj" "✳ infra"
    as_pane_row %2 /elsewhere "infra"
    as_sessions 3c776427 infra aaaaaaaa other
    as_ps $'-zsh'
    as_stdin $'y\n'
    as_run kill %1 0 /dev/pts/9
    as_kill_report
}
