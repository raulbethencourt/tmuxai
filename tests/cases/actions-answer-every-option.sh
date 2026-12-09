#!/usr/bin/env bash
# RED (spec 007, plan case 14, SC-004): 4-option capture with the pane cursor on option 2;
# each of 1..4 sends exactly that digit, once, and names the matching label.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

fix="$repo_root/tests/fixtures/claude-ask-single-4opt-cursor2-2.1.339.txt"

# Labels as the fixture shows them, read from the fixture so the case never drifts.
_aae_label() { sed -n "s/^  *[❯ ] *$1\\. \\(.*[^ ]\\) *\$/\\1/p" "$fix" | head -1; }

expected() {
    local n
    for n in 1 2 3 4; do
        echo "== $n"
        printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: sent option %s "%s" to myproj\n' "$n" "$(_aae_label "$n")"
        printf 'send-keys=1\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
        printf '[send-keys] [-t] [%%1] [-l] [%s]\n' "$n"
    done
}

actual() {
    local n
    for n in 1 2 3 4; do
        as_setup || return 1
        as_capture "$fix"
        as_stdin "$n"$'\n'
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $n"
        as_summary
        as_sent
    done
}
