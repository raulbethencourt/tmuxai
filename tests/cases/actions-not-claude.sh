#!/usr/bin/env bash
# Pins: scripts/actions.sh common checks — not Claude (case 31): foreground pi.
# Each verb ends in exactly one outcome line, nothing sent, no ps, empty stderr.
source "$repo_root/tests/fixtures/actions-sandbox.sh"


expected() {
    local v
    for v in reply approve kill; do
        echo "== $v"
        as_expected_refusal "refused: myproj is not running Claude Code (actions are for Claude Code only)"
    done
}

actual() {
    local v
    for v in reply approve kill; do
        as_setup || return 1
        as_facts cmd=pi
        as_run "$v" %1 12345 /dev/pts/9
        echo "== $v"
        as_summary
    done
}

