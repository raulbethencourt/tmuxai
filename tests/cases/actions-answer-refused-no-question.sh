#!/usr/bin/env bash
# RED (spec 007, plan case 22, no question; research R4): the idle prompt and the working prompt
# give "has no question to answer", no prompt (stdout empty), nothing sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local f
    for f in claude-idle-prompt.txt claude-working-prompt.txt; do
        echo "== $f"
        as_expected_refusal "refused: myproj has no question to answer"
        echo 'stdout-bytes=0'
    done
}

actual() {
    local f fix
    for f in claude-idle-prompt.txt claude-working-prompt.txt; do
        fix="$repo_root/tests/fixtures/$f"
        as_setup || return 1
        as_capture "$fix"
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $f"
        as_summary
        printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
    done
}
