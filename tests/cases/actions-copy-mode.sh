#!/usr/bin/env bash
# Pins: scripts/actions.sh common checks — pane in copy mode (case 32).
# Each verb ends in exactly one outcome line, nothing sent, no ps, empty stderr.
source "$repo_root/tests/fixtures/actions-sandbox.sh"


expected() {
    local v
    for v in reply approve kill; do
        echo "== $v"
        as_expected_refusal "refused: myproj is in copy mode; leave it and try again"
    done
}

actual() {
    local v
    for v in reply approve kill; do
        as_setup || return 1
        as_facts in_mode=1
        as_run "$v" %1 12345 /dev/pts/9
        echo "== $v"
        as_summary
    done
}

