#!/usr/bin/env bash
# RED (spec 007, plan case 18): on the 2-option capture, 3 (the free-text number), 0, 12, x and
# an escape sequence are refused, nothing sent, and the input is not echoed (stdout is the same
# as for a cancelled run).
source "$repo_root/tests/fixtures/actions-sandbox.sh"

fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
inputs=('3' '0' '12' 'x' $'\033[A')

expected() {
    local i
    for i in "${!inputs[@]}"; do
        echo "== $i"
        as_expected_refusal "refused: that is not one of the listed option numbers; nothing sent"
        echo 'echoed=no'
    done
}

actual() {
    local i base
    as_setup || return 1
    as_capture "$fix"
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9   # EOF: stdout is picker + prompt only
    base=$(as_stdout)
    for i in "${!inputs[@]}"; do
        as_setup || return 1
        as_capture "$fix"
        as_stdin "${inputs[i]}"$'\n'
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $i"
        as_summary
        if [ "$(as_stdout)" = "$base" ]; then echo 'echoed=no'; else echo 'echoed=yes'; fi
    done
}
