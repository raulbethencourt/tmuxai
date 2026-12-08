#!/usr/bin/env bash
# RED (spec 006, gate L7, kill half): Ctrl-C at the [y/N] question prints
# 'kill cancelled, nothing stopped', never runs `claude stop`, exits 0.
# Same technique as actions-reply-sigint-cancel.sh: perl resets SIGINT to default
# (a background job starts with it ignored) and execs the sandboxed run.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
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

actual() {
    local pid i
    as_setup || return 1
    as_sessions 737aaf7a infra
    as_ps 'claude attach 737aaf7a'
    mkfifo "$AS_SB/in" || return 1
    exec 3<>"$AS_SB/in"   # held open, never written: the answer read blocks
    perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' -- \
        env -i LC_ALL=C.UTF-8 PATH="$AS_SB/bin:/usr/bin:/bin" HOME="$AS_SB/tmp" TMUX_TMPDIR="$AS_SB/tmp" \
        AS_SB="$AS_SB" bash "$repo_root/scripts/actions.sh" kill %1 0 /dev/pts/9 \
        <"$AS_SB/in" >"$AS_SB/stdout" 2>"$AS_SB/stderr" &
    pid=$!
    # Bounded wait (5s) for the question: the script is then at, or about to enter, its read.
    for ((i = 0; i < 100; i++)); do
        grep -aq '\[y/N\]' "$AS_SB/stdout" 2>/dev/null && break
        sleep 0.05
    done
    sleep 0.2   # let the read builtin start after the question is printed
    kill -INT "$pid"
    # Bounded wait for exit so a script that ignores SIGINT cannot hang the suite.
    for ((i = 0; i < 100; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 0.05; done
    kill -0 "$pid" 2>/dev/null && kill -KILL "$pid"
    wait "$pid"; AS_RC=$?
    exec 3>&-
    as_kill_report
}
