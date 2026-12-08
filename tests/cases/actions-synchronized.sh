#!/usr/bin/env bash
# Pins: scripts/actions.sh common checks — synchronized panes (case 33).
# Each verb ends in exactly one outcome line, nothing sent, no ps, empty stderr.
source "$repo_root/tests/fixtures/actions-sandbox.sh"


expected() {
    local v
    for v in reply approve kill; do
        echo "== $v"
        as_expected_refusal "refused: myproj has synchronized panes; keys would reach other panes too"
    done
}

actual() {
    local v
    for v in reply approve kill; do
        as_setup || return 1
        as_facts sync=1
        as_run "$v" %1 12345 /dev/pts/9
        echo "== $v"
        as_summary
    done
}

