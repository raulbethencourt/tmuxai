#!/usr/bin/env bash
# Pins (FR-023): after a focus event on a different row disarmed the guard,
# later focus events must not re-arm it; only mark may. The first focus event
# with no prior record still records.
expected() {
    printf 'first-focus-records ok\nrepeat-focus-stays-disarmed ok\nthree-focus-stays-disarmed ok\nmark-rearms ok\n'
}

actual() {
    local g="$repo_root/scripts/focus-guard.sh" d
    d=$(mktemp -d) || return 1
    trap "rm -rf '$d'" EXIT
    run() { # run LABEL EXPECT(ok|fail) "verb ref" ... ; last step is the check
        local label=$1 want=$2 step rc; shift 2
        rm -rf "$d"; mkdir "$d"
        for step in "$@"; do
            # shellcheck disable=SC2086
            env -i PATH=/usr/bin:/bin TMUXAI_STATE_DIR="$d" bash "$g" $step >/dev/null 2>&1; rc=$?
        done
        if { [ "$rc" -eq 0 ] && [ "$want" = ok ]; } || { [ "$rc" -ne 0 ] && [ "$want" = fail ]; }
        then echo "$label ok"; else echo "$label fail"; fi
    }
    run first-focus-records ok "focus %1" "check %1"
    run repeat-focus-stays-disarmed fail "mark %1" "focus %2" "focus %2" "check %2"
    run three-focus-stays-disarmed fail "mark %1" "focus %2" "focus %2" "focus %2" "check %2"
    run mark-rearms ok "mark %1" "focus %2" "focus %2" "focus %2" "mark %2" "check %2"
}
