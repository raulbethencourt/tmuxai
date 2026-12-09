#!/usr/bin/env bash
# RED (Alt+A picker): the capture changes between the pick and the send (dialog gone, and
# separately re-asked with other labels): nothing sent, "changed since the last refresh".
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    local c
    for c in gone relabelled; do
        echo "== $c"
        as_expected_refusal "refused: myproj changed since the last refresh; nothing sent"
    done
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch-2.1.339.txt" c other
    other=$(mktemp) || return 1
    sed -e 's/2\. Yes, and don.t ask again for example.org/2. Yes, and don'"'"'t ask again for other.org/' "$fix" >"$other"
    for c in gone relabelled; do
        as_setup || return 1
        as_capture "$fix"
        case $c in
            gone) as_capture_then "$repo_root/tests/fixtures/claude-idle-prompt.txt" ;;
            relabelled) as_capture_then "$other" ;;
        esac
        as_fake_fzf '2. Yes, and'" don't ask again for example.org"
        as_run_tty approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $c"
        as_summary
    done
    rm -f "$other"
}
