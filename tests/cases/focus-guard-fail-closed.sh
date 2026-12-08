#!/usr/bin/env bash
# Pins: focus-guard.sh check fails closed (exit non-zero, no output) when the
# state dir is unset/empty/missing, nothing is recorded, or another ref is.
expected() {
    local c
    for c in unset empty missing nothing-recorded other-recorded; do
        printf '%s rc=nonzero out=empty\n' "$c"
    done
}

actual() {
    local g="$repo_root/scripts/focus-guard.sh" d out rc
    d=$(mktemp -d) || return 1
    trap "rm -rf '$d'" EXIT
    run() { # run LABEL [env assignment...] -- args
        local label=$1; shift
        out=$(env -i PATH=/usr/bin:/bin "$@" 2>&1); rc=$?
        printf '%s rc=%s out=%s\n' "$label" "$([ "$rc" -ne 0 ] && echo nonzero || echo 0)" "${out:-empty}"
    }
    run unset bash "$g" check %1
    run empty TMUXAI_STATE_DIR= bash "$g" check %1
    run missing TMUXAI_STATE_DIR="$d/nope" bash "$g" check %1
    run nothing-recorded TMUXAI_STATE_DIR="$d" bash "$g" check %1
    env -i PATH=/usr/bin:/bin TMUXAI_STATE_DIR="$d" bash "$g" mark %2 >/dev/null 2>&1
    run other-recorded TMUXAI_STATE_DIR="$d" bash "$g" check %1
}
