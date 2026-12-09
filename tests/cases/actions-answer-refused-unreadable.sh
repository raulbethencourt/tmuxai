#!/usr/bin/env bash
# Spec 007, plan case 22, unreadable; research R4. May already pass (the safe default): the older
# "☐"-chip dialog, the cursor-on-free-text reconstruction, the live free-text-focus capture and
# the focused-roster-row reconstruction each give "could not read ... without doubt", no prompt
# (stdout empty), nothing sent.
#
# RECONSTRUCTED (not captured): "cursor_on_free_text" and "roster_focus" are derived inline, the
# same way tests/cases/claude-question-options-freetext-focus.sh and ...-roster-focus.sh do.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
source "$repo_root/tests/fixtures/actions-sandbox.sh"
_aru_dir="$repo_root/tests/fixtures"

_aru_scenarios() { printf '%s\n' chip_dialog cursor_on_free_text live_freetext_focus roster_focus; }

_aru_screen() {
    case $1 in
        chip_dialog) cat "$_aru_dir/claude-question-dialog.txt" ;;
        cursor_on_free_text)
            sed -e 's/^  ❯ 1\. Apple (Recommended)$/    1. Apple (Recommended)/' \
                -e 's/^    5\. Type something else$/  ❯ 5. Type something else/' \
                "$_aru_dir/claude-ask-single-4opt-recommended-2.1.339.txt" ;;
        live_freetext_focus) cat "$_aru_dir/claude-ask-freetext-focus-2.1.339.txt" ;;
        roster_focus)
            cat "$_aru_dir/claude-ask-single-2opt-2.1.339.txt"
            printf '\n'
            _css_roster 3 | sed 's/^  ● main/❯ ● main/' ;;
    esac
}

expected() {
    local s
    for s in $(_aru_scenarios); do
        echo "== $s"
        as_expected_refusal "refused: could not read myproj's question without doubt; answer it in the pane"
        echo 'stdout-bytes=0'
    done
}

actual() {
    local s fix
    for s in $(_aru_scenarios); do
        as_setup || return 1
        fix="$AS_SB/screen.txt"
        _aru_screen "$s" >"$fix"
        as_capture "$fix"
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $s"
        as_summary
        printf 'stdout-bytes=%s\n' "$(as_stdout | wc -c)"
    done
}
