#!/usr/bin/env bash
# RED (spec 007, plan case 24): a label holding ESC or BEL (reconstruction of the 2-option
# capture): neither the picker stdout nor the outcome line carries such a byte.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local b
    for b in ESC BEL; do
        echo "== $b"
        echo 'sent=1'
        echo 'control-bytes-in-stdout=0'
        echo 'control-bytes-in-outcome=0'
    done
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt" b recon byte
    recon=$(mktemp) || return 1
    for b in ESC BEL; do
        case $b in ESC) byte=$'\033' ;; BEL) byte=$'\a' ;; esac
        # Put the byte inside option 2's label. Sent text and label are not under test here,
        # only that no control byte reaches the terminal or the message line.
        awk -v b="$byte" '{ sub(/2\. Blue/, "2. Bl" b "ue") } 1' "$fix" >"$recon"
        as_setup || return 1
        as_capture "$recon"
        as_stdin $'2\n'
        as_run answer %1 "$(pane_fingerprint <"$recon")" /dev/pts/9
        echo "== $b"
        printf 'sent=%s\n' "$(as_sent | grep -c .)"
        printf 'control-bytes-in-stdout=%s\n' "$(as_stdout | LC_ALL=C grep -a -c $'[\001-\010\013-\037\177]')"
        printf 'control-bytes-in-outcome=%s\n' "$(as_outcomes | LC_ALL=C grep -a -c $'[\001-\010\013-\037\177]')"
    done
    rm -f "$recon"
}
