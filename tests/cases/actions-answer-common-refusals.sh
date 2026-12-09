#!/usr/bin/env bash
# Spec 007, plan case 23, FR-003. May already pass through the reused common_checks: a pi pane,
# copy mode, synchronized panes, a gone pane and a malformed ref each give the 006 outcome line,
# no prompt (stdout empty), nothing sent. The pane shows a readable 2-option question, so a missing
# refusal would print the picker.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

_arc_cases() { printf '%s\n' pi copy-mode synchronized gone malformed-ref; }

_arc_line() {
    case $1 in
        pi) echo "refused: myproj is not running Claude Code (actions are for Claude Code only)" ;;
        copy-mode) echo "refused: myproj is in copy mode; leave it and try again" ;;
        synchronized) echo "refused: myproj has synchronized panes; keys would reach other panes too" ;;
        *) echo "refused: that pane is gone" ;;
    esac
}

expected() {
    local c
    for c in $(_arc_cases); do
        echo "== $c"
        as_expected_refusal "$(_arc_line "$c")"
        echo 'stdout-bytes=0'
    done
}

actual() {
    local c ref fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    for c in $(_arc_cases); do
        as_setup || return 1
        as_capture "$fix"
        ref=%1
        case $c in
            pi) as_facts cmd=pi ;;
            copy-mode) as_facts in_mode=1 ;;
            synchronized) as_facts sync=1 ;;
            gone) as_facts fail=1 ;;
            malformed-ref) ref='%1;x' ;;
        esac
        as_run answer "$ref" "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $c"
        as_summary
        printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
    done
}
