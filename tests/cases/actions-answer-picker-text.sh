#!/usr/bin/env bash
# RED (spec 007, plan case 15): the picker text on stdout is the question, then "1. Red" and
# "2. Blue", never the free-text row, and the prompt ends "(empty cancels): ".
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    printf 'question-then-options-in-order=yes\nfree-text-row=no\nprompt-tail=yes\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt" out q o1 o2
    as_setup || return 1
    as_capture "$fix"
    as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9   # EOF at the prompt
    out=$(as_stdout)
    q=$(printf '%s\n' "$out" | grep -n 'Which color?' | head -1 | cut -d: -f1)
    o1=$(printf '%s\n' "$out" | grep -n '^ *1\. Red *$' | head -1 | cut -d: -f1)
    o2=$(printf '%s\n' "$out" | grep -n '^ *2\. Blue *$' | head -1 | cut -d: -f1)
    if [ -n "$q" ] && [ -n "$o1" ] && [ -n "$o2" ] && [ "$q" -lt "$o1" ] && [ "$o1" -lt "$o2" ]; then
        echo 'question-then-options-in-order=yes'
    else echo 'question-then-options-in-order=no'; fi
    if printf '%s' "$out" | grep -q 'Type something else'; then echo 'free-text-row=yes'; else echo 'free-text-row=no'; fi
    if [ "$(as_stdout | tail -c 17)" = '(empty cancels): ' ]; then echo 'prompt-tail=yes'; else echo 'prompt-tail=no'; fi
}
