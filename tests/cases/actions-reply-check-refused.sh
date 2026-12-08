#!/usr/bin/env bash
# RED (inline reply box, case 2): `reply-check` refusals end in exactly one outcome line, empty stdout, nothing sent:
# draft text on the input line, a fingerprint mismatch, a vanished pane.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local l
    for l in "draft" "mismatch" "gone"; do
        echo "== $l"
        case $l in
            draft)    as_expected_refusal "refused: myproj is not at an empty prompt (busy, draft text, or not in insert mode)" ;;
            mismatch) as_expected_refusal "refused: myproj changed since the last refresh; nothing sent" ;;
            gone)     as_expected_refusal "refused: that pane is gone" ;;
        esac
        echo 'stdout-bytes=0'
    done
}

actual() {
    local fix="$repo_root/tests/fixtures" c fp
    for c in draft mismatch gone; do
        as_setup || return 1
        fp=$(pane_fingerprint <"$fix/claude-idle-prompt.txt")
        as_capture "$fix/claude-idle-prompt.txt"
        case $c in
            draft) as_capture "$fix/claude-idle-prompt-typed.txt"; as_capture_esc "$fix/claude-idle-prompt-typed-esc.txt"
                   fp=$(pane_fingerprint <"$fix/claude-idle-prompt-typed.txt") ;;
            mismatch) fp=1 ;;
            gone) as_facts fail=1 ;;
        esac
        as_run reply-check %1 "$fp" /dev/pts/9
        echo "== $c"
        as_summary
        printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
    done
}
