#!/usr/bin/env bash
# Pins: scripts/actions.sh common checks — pane gone (case 30): empty facts, bad ref shapes, id mismatch.
# Each verb ends in exactly one outcome line, nothing sent, no ps, empty stderr.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local v c
    for v in reply approve kill; do
        for c in empty-id no-pane bad-ref-abc bad-ref-injection other-id; do
            echo "== $v $c"
            as_expected_refusal "refused: that pane is gone"
        done
    done
}

actual() {
    local v c ref
    for v in reply approve kill; do
        for c in empty-id no-pane bad-ref-abc bad-ref-injection other-id; do
            as_setup
            ref=%1
            case $c in
                empty-id) as_facts id= ;;
                no-pane) as_facts fail=1 ;;
                bad-ref-abc) ref=abc ;;
                bad-ref-injection) ref="%1;x" ;;
                other-id) as_facts id=%2 ;;
            esac
            as_run "$v" "$ref" 12345 /dev/pts/9
            echo "== $v $c"
            as_summary
        done
    done
}

