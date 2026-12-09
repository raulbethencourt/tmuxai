#!/usr/bin/env bash
# RED (Alt+A picker): a screen that is not a permission dialog (question, idle prompt, empty)
# prints nothing and succeeds.
expected() {
    printf 'question: out=[] rc=0\nidle: out=[] rc=0\nempty: out=[] rc=0\n'
}
actual() {
    local d="$repo_root/tests/fixtures" out rc
    out=$(claude_permission_options <"$d/claude-ask-single-2opt-2.1.339.txt" 2>&1); rc=$?
    printf 'question: out=[%s] rc=%s\n' "$out" "$rc"
    out=$(claude_permission_options <"$d/claude-idle-prompt.txt" 2>&1); rc=$?
    printf 'idle: out=[%s] rc=%s\n' "$out" "$rc"
    out=$(claude_permission_options </dev/null 2>&1); rc=$?
    printf 'empty: out=[%s] rc=%s\n' "$out" "$rc"
}
