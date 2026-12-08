#!/usr/bin/env bash
# RED (spec 006, gate L7: Ctrl-C at the reply prompt prints 'reply cancelled, nothing sent'.)
# fzf's execute leaves actions.sh in the terminal's foreground group, so Ctrl-C reaches it
# as SIGINT. A background job of a non-interactive shell starts with SIGINT ignored and
# cannot re-trap it, so perl resets the disposition to default and execs the sandboxed run.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "reply cancelled, nothing sent"
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt" pid i
    as_setup || return 1
    as_capture "$fix"
    mkfifo "$AS_SB/in" || return 1
    exec 3<>"$AS_SB/in"   # held open, never written: the reply read blocks
    perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' -- \
        env -i LC_ALL=C.UTF-8 PATH="$AS_SB/bin:/usr/bin:/bin" HOME="$AS_SB/tmp" TMUX_TMPDIR="$AS_SB/tmp" \
        AS_SB="$AS_SB" bash "$repo_root/scripts/actions.sh" reply %1 "$(pane_fingerprint <"$fix")" /dev/pts/9 \
        <"$AS_SB/in" >"$AS_SB/stdout" 2>"$AS_SB/stderr" &
    pid=$!
    # Bounded wait (5s) for the prompt text: the script is then at, or about to enter, its read.
    for ((i = 0; i < 100; i++)); do
        grep -q 'empty cancels' "$AS_SB/stdout" 2>/dev/null && break
        sleep 0.05
    done
    sleep 0.2   # let the read builtin start after the prompt is printed
    kill -INT "$pid"
    # Bounded wait for exit so a script that ignores SIGINT cannot hang the suite.
    for ((i = 0; i < 100; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 0.05; done
    kill -0 "$pid" 2>/dev/null && kill -KILL "$pid"
    wait "$pid"; AS_RC=$?
    exec 3>&-
    as_summary
}
