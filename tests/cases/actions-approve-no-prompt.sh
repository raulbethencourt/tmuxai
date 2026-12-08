#!/usr/bin/env bash
# RED (spec 006, case 29): approve on an idle prompt and on a working screen
# (matching fingerprints): nothing sent, "no pending permission prompt".
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local f
    for f in claude-idle-prompt.txt claude-working-prompt.txt; do
        echo "== $f"
        as_expected_refusal "refused: myproj has no pending permission prompt"
    done
}

actual() {
    local f fix
    for f in claude-idle-prompt.txt claude-working-prompt.txt; do
        fix="$repo_root/tests/fixtures/$f"
        as_setup || return 1
        as_capture "$fix"
        as_run approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $f"
        as_summary
    done
}
