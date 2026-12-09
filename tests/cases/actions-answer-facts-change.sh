#!/usr/bin/env bash
# RED (spec 007, plan case 21): pane facts change after the prompt (copy mode, synchronized,
# gone, command zsh): nothing sent, the 006 outcome line for each.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local c
    for c in copy-mode synchronized gone zsh; do
        echo "== $c"
        case $c in
            copy-mode) as_expected_refusal "refused: myproj is in copy mode; leave it and try again" ;;
            synchronized) as_expected_refusal "refused: myproj has synchronized panes; keys would reach other panes too" ;;
            gone) as_expected_refusal "refused: that pane is gone" ;;
            zsh) as_expected_refusal "refused: myproj is not running Claude Code (actions are for Claude Code only)" ;;
        esac
    done
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt" c
    for c in copy-mode synchronized gone zsh; do
        as_setup || return 1
        as_capture "$fix"
        case $c in
            copy-mode) as_facts_then in_mode=1 ;;
            synchronized) as_facts_then sync=1 ;;
            gone) as_facts_then fail=1 ;;
            zsh) as_facts_then cmd=zsh ;;
        esac
        as_stdin $'1\n'
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $c"
        as_summary
    done
}
