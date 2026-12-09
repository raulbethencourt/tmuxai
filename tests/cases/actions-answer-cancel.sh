#!/usr/bin/env bash
# RED (spec 007, plan case 16): an empty line, spaces only, or EOF at the prompt: nothing sent,
# 'answer cancelled, nothing sent'.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local c
    for c in empty-line spaces eof; do
        echo "== $c"
        as_expected_refusal "answer cancelled, nothing sent"
    done
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt" c
    for c in empty-line spaces eof; do
        as_setup || return 1
        as_capture "$fix"
        case $c in
            empty-line) as_stdin $'\n' ;;
            spaces) as_stdin $'   \n' ;;
            eof) ;;
        esac
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $c"
        as_summary
    done
}
