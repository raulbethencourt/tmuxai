#!/usr/bin/env bash
# RED (spec 007, plan case 17): Ctrl-C at the answer prompt sends nothing and prints
# 'answer cancelled, nothing sent'. Same harness as actions-reply-sigint-cancel.sh: fifo held
# open, perl resets SIGINT to default, bounded waits.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "answer cancelled, nothing sent"
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt" pid i
    as_setup || return 1
    as_capture "$fix"
    mkfifo "$AS_SB/in" || return 1
    exec 3<>"$AS_SB/in"   # held open, never written: the read blocks
    perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' -- \
        env -i LC_ALL=C.UTF-8 PATH="$AS_SB/bin:/usr/bin:/bin" HOME="$AS_SB/tmp" TMUX_TMPDIR="$AS_SB/tmp" \
        AS_SB="$AS_SB" bash "$repo_root/scripts/actions.sh" answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9 \
        <"$AS_SB/in" >"$AS_SB/stdout" 2>"$AS_SB/stderr" &
    pid=$!
    for ((i = 0; i < 100; i++)); do
        grep -q 'empty cancels' "$AS_SB/stdout" 2>/dev/null && break
        sleep 0.05
    done
    sleep 0.2
    kill -INT "$pid"
    for ((i = 0; i < 100; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 0.05; done
    kill -0 "$pid" 2>/dev/null && kill -KILL "$pid"
    wait "$pid"; AS_RC=$?
    exec 3>&-
    as_summary
}
