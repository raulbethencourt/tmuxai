#!/usr/bin/env bash
# Pins: scripts/actions.sh refuses an EMPTY pane_synchronized fact like sync=1
# (fail closed), for every verb. Sibling of actions-synchronized.sh.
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
        as_facts sync=
        as_run "$v" %1 12345 /dev/pts/9
        echo "== $v"
        as_summary
    done
}
