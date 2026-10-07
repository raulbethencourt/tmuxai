#!/usr/bin/env bash
# Pins: strip_claude_tasklist's task-shape whitelist covers the shapes Claude
# Code 2.1.292 actually renders: completed rows drawn with a check mark, the
# non-Unicode fallback figures, every overflow-line variant, and an indented
# activity line under an in-progress row. Each is "dialog + rule + blank +
# task block" and must still be seen as waiting, under UTF-8 and LC_ALL=C.
# Guards: an idle pane and prose-quoted footers must stay 0 with these rows.
_cts_dir="$repo_root/tests/fixtures"
_cts_row() { printf '%s\t%s\n' "$1" "$2"; }

_cts_rule='────────────────────────────────────────────────────────────'
_cts_footer=' Enter to select · ↑/↓ to navigate · Esc to cancel'
_cts_dialog=$' Which fix?\n\n ❯ 1. A\n   2. B\n\n'"$_cts_footer"

# Screen: dialog, rule, blank, then the block lines given as arguments.
_cts_screen() {
    printf '%s\n\n%s\n\n' "$_cts_dialog" "$_cts_rule"
    printf '%s\n' "$@"
}

# Same screen, evaluated under the given locale ($1), block lines after.
_cts_in() {
    local loc="$1"
    shift
    ( export LC_ALL="$loc"; _cts_screen "$@" | waiting_matched claude 2>&1)
}

_cts_cases() {
    # name|header|row lines...  (rows separated by a newline inside one string)
    _cts_names=(completed_check fallback_figures overflow_completed_only
        overflow_mixed overflow_pending_only activity_line)
    _cts_blocks_completed_check=$'  3 tasks (1 done, 1 in progress, 1 open)\n  ✔ First\n  ◼ Second\n  ◻ Third'
    _cts_blocks_fallback_figures=$'  3 tasks (1 done, 1 in progress, 1 open)\n  √ First\n  ■ Second\n  □ Third'
    _cts_blocks_overflow_completed_only=$'  60 tasks (57 done, 1 in progress, 2 open)\n  ◼ Second\n  ◻ Third\n   … +57 completed'
    _cts_blocks_overflow_mixed=$'  20 tasks (10 done, 7 in progress, 3 open)\n  ◼ Second\n   … +2 in progress, 3 pending, 10 completed'
    _cts_blocks_overflow_pending_only=$'  9 tasks (1 done, 1 in progress, 7 open)\n  ◼ Second\n  ◻ Third\n   … +4 pending'
    _cts_blocks_activity_line=$'  3 tasks (1 done, 1 in progress, 1 open)\n  ✔ First\n  ◼ Second\n    Reading lib.sh…\n  ◻ Third'
}
_cts_cases

expected() {
    local n
    for n in "${_cts_names[@]}"; do
        _cts_row "${n}_utf8" 1
        _cts_row "${n}_C" 1
    done
    _cts_row idle_prompt_below_checked_tasklist 0
    _cts_row prose_footer_above_checked_tasklist 0
}

actual() {
    local n var block
    local -a lines
    for n in "${_cts_names[@]}"; do
        var="_cts_blocks_$n"
        block="${!var}"
        mapfile -t lines <<<"$block"
        _cts_row "${n}_utf8" "$(_cts_in C.utf8 "${lines[@]}")"
        _cts_row "${n}_C" "$(_cts_in C "${lines[@]}")"
    done

    _cts_row idle_prompt_below_checked_tasklist "$( {
        printf '%s\n\n%s\n\n' "$_cts_dialog" "$_cts_rule"
        printf '%s\n' '  3 tasks (1 done, 1 in progress, 1 open)' '  ✔ First' '  ◼ Second' '  ◻ Third' ''
        cat "$_cts_dir/claude-idle-prompt.txt"
    } | waiting_matched claude 2>&1)"

    _cts_row prose_footer_above_checked_tasklist "$( {
        printf 'Earlier it showed:%s\n' "$_cts_footer"
        printf 'more prose\nmore prose\nmore prose\n\n'
        printf '%s\n\n' "$_cts_rule"
        printf '%s\n' '  3 tasks (1 done, 1 in progress, 1 open)' '  ✔ First' '  ◼ Second' '  ◻ Third'
    } | waiting_matched claude 2>&1)"
}
