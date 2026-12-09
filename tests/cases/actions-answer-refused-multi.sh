#!/usr/bin/env bash
# RED (spec 007, plan case 22, several picks; research R4): both live multi-pick captures give
# "allows several picks", no prompt (stdout empty), nothing sent.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

expected() {
    local f
    for f in claude-ask-multi-2.1.339.txt claude-ask-multi-submit-2.1.339.txt; do
        echo "== $f"
        as_expected_refusal "refused: myproj's question allows several picks; answer it in the pane"
        echo 'stdout-bytes=0'
    done
}

actual() {
    local f fix
    for f in claude-ask-multi-2.1.339.txt claude-ask-multi-submit-2.1.339.txt; do
        fix="$repo_root/tests/fixtures/$f"
        as_setup || return 1
        as_capture "$fix"
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $f"
        as_summary
        printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
    done
}
