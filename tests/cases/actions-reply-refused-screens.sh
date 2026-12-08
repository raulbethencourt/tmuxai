#!/usr/bin/env bash
# RED (spec 006, cases 36, 37: refusals at open, before any prompt is printed (stdout stays empty), nothing sent.)
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local l
    for l in "refused: myproj is not at an empty prompt (busy, draft text, or not in insert mode)" \
             "refused: myproj changed since the last refresh; nothing sent" \
             "refused: myproj has a permission prompt open; use M-a to approve or jump to it" \
             "refused: myproj has a question open; jump to it to answer"; do
        as_expected_refusal "$l"; echo 'stdout-bytes=0'
    done
}

one() { # SCREEN_FIXTURE SEEN_FP_OR_EMPTY (empty = fingerprint of the screen)
    local fix="$repo_root/tests/fixtures/$1" fp=${2-}
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'hello\n'
    [ -n "$fp" ] || fp=$(pane_fingerprint <"$fix")
    as_run reply %1 "$fp" /dev/pts/9
    as_summary
    printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
}

actual() {
    one claude-working-prompt.txt
    one claude-idle-prompt.txt 1
    one claude-permission-dialog-fetch.txt
    one claude-question-dialog.txt
}
