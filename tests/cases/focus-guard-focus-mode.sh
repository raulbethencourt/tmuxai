#!/usr/bin/env bash
# Pins (FR-023): a focus event on a row other than the recorded one disarms the
# keys; on the recorded row it keeps them armed; with nothing recorded it records.
expected() {
    printf 'mark-focusOther-checkOld fail\nmark-focusOther-checkNew fail\nmark-focusSame-check ok\nfocus-empty-check ok\nmark-focusOther-mark-check ok\n'
}

actual() {
    local g="$repo_root/scripts/focus-guard.sh" d
    d=$(mktemp -d) || return 1
    trap "rm -rf '$d'" EXIT
    seq() { # seq LABEL "verb ref" ... ; last step is the check, result printed
        local label=$1 step rc; shift
        rm -rf "$d"; mkdir "$d"
        for step in "$@"; do
            # shellcheck disable=SC2086
            env -i PATH=/usr/bin:/bin TMUXAI_STATE_DIR="$d" bash "$g" $step >/dev/null 2>&1; rc=$?
        done
        if [ "$rc" -eq 0 ]; then echo "$label ok"; else echo "$label fail"; fi
    }
    seq mark-focusOther-checkOld "mark %1" "focus %2" "check %1"
    seq mark-focusOther-checkNew "mark %1" "focus %2" "check %2"
    seq mark-focusSame-check "mark %1" "focus %1" "check %1"
    seq focus-empty-check "focus %1" "check %1"
    seq mark-focusOther-mark-check "mark %1" "focus %2" "mark %2" "check %2"
}
