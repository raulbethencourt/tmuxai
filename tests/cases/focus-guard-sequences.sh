#!/usr/bin/env bash
# Pins: focus-guard.sh mark/first/check sequences; first never overwrites,
# mark always does; every step is silent.
expected() {
    printf 'first-check ok\nfirst-first-check fail\nmark-mark-check ok\nfirst-mark-check ok\n'
}

actual() {
    local g="$repo_root/scripts/focus-guard.sh" d
    d=$(mktemp -d) || return 1
    trap "rm -rf '$d'" EXIT
    seq() { # seq LABEL "verb ref" ... ; last step is the check, result printed
        local label=$1 step out rc; shift
        rm -rf "$d"; mkdir "$d"
        for step in "$@"; do
            # shellcheck disable=SC2086
            out=$(env -i PATH=/usr/bin:/bin TMUXAI_STATE_DIR="$d" bash "$g" $step 2>&1); rc=$?
        done
        if [ "$rc" -eq 0 ] && [ -z "$out" ]; then echo "$label ok"; else echo "$label fail"; fi
    }
    seq first-check "first %1" "check %1"
    seq first-first-check "first %1" "first %2" "check %2"
    seq mark-mark-check "mark %1" "mark %2" "check %2"
    seq first-mark-check "first %1" "mark %3" "check %3"
}
