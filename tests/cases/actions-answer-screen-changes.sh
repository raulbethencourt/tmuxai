#!/usr/bin/env bash
# RED (spec 007, plan case 20): the capture changes after the prompt (the answered screen, and
# separately a re-ask with other labels): nothing sent, 'changed since the last refresh'.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local c
    for c in answered re-ask; do
        echo "== $c"
        as_expected_refusal "refused: myproj changed since the last refresh; nothing sent"
    done
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt" c reask
    reask=$(mktemp) || return 1
    sed -e 's/1\. Red/1. Green/' -e 's/2\. Blue/2. Black/' "$fix" >"$reask"
    for c in answered re-ask; do
        as_setup || return 1
        as_capture "$fix"
        case $c in
            answered) as_capture_then "$repo_root/tests/fixtures/claude-ask-answered-2.1.339.txt" ;;
            re-ask) as_capture_then "$reask" ;;
        esac
        as_stdin $'1\n'
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $c"
        as_summary
    done
    rm -f "$reask"
}
