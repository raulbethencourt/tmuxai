#!/usr/bin/env bash
# RED (spec 006, case 41: /clear and 'done;' are refused: nothing sent, one refusal line each.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    as_expected_refusal 'refused: the reply has characters Claude would not take as plain text (control keys, a leading / ! # ? & @, an @mention, or a trailing \ or ;)'
    as_expected_refusal 'refused: the reply has characters Claude would not take as plain text (control keys, a leading / ! # ? & @, an @mention, or a trailing \ or ;)'
}

one() {
    local fix="$repo_root/tests/fixtures/claude-idle-prompt.txt"
    as_setup || return 1
    as_capture "$fix"
    as_stdin "$1"
    as_run reply %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    as_summary
}

actual() {
    one $'/clear\n'
    one $'done;\n'
}
