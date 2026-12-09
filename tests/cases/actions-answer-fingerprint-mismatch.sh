#!/usr/bin/env bash
# RED (spec 007, plan case 19): the seen fingerprint differs from the capture's at the keypress:
# no prompt on stdout, nothing sent, 'changed since the last refresh'.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal "refused: myproj changed since the last refresh; nothing sent"
    echo 'stdout-bytes=0'
}

actual() {
    as_setup || return 1
    as_capture "$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_stdin $'1\n'
    as_run answer %1 12345 /dev/pts/9
    as_summary
    printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
}
