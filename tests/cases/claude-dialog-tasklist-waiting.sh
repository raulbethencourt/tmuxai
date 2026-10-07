#!/usr/bin/env bash
# Pins: waiting_matched claude still sees a blocking dialog when Claude draws
# its task list BELOW the dialog's footer (rule, blank, header, rows,
# optional overflow line), and does not over-strip or widen the window.
#
# Fixture provenance: claude-dialog-tasklist.txt is RECONSTRUCTED from the
# layout of a user screenshot, NOT a live capture. Every other screen here is
# synthesized inline from it or from claude-permission-dialog-bash.txt.
_cdt_dir="$repo_root/tests/fixtures"
_cdt_row() { printf '%s\t%s\n' "$1" "$2"; }

_cdt_rule='────────────────────────────────────────────────────────────'
_cdt_footer=' Enter to select · ↑/↓ to navigate · Esc to cancel'
_cdt_dialog=$' Which fix?\n\n ❯ 1. A\n   2. B\n\n'"$_cdt_footer"

# Prints rule, blank, then a task block: header "$1", n rows "$2", overflow "$3".
_cdt_tasks() {
    local i
    printf '%s\n\n%s\n' "$_cdt_rule" "$1"
    for ((i = 1; i <= $2; i++)); do
        if [ "$i" -eq 1 ]; then printf '  ◼ Task number %d\n' "$i"; else printf '  ◻ Task number %d\n' "$i"; fi
    done
    [ -z "${3:-}" ] || printf '   … +2 pending, 55 completed\n'
}

_cdt_w() { waiting_matched claude 2>&1; }

expected() {
    _cdt_row selector_fixture_tasklist 1
    _cdt_row permission_dialog_tasklist 1
    _cdt_row wrapped_row_no_inprogress_no_overflow 1
    _cdt_row tall_task_block 1
    _cdt_row prose_footer_above_tasklist_no_dialog 0
    _cdt_row task_header_prose_above_real_dialog 1
    _cdt_row idle_with_tasklist 0
    _cdt_row header_rows_then_footer_last 1
}

actual() {
    _cdt_row selector_fixture_tasklist "$(_cdt_w <"$_cdt_dir/claude-dialog-tasklist.txt")"

    _cdt_row permission_dialog_tasklist "$( { cat "$_cdt_dir/claude-permission-dialog-bash.txt"; echo; _cdt_tasks '  12 tasks (10 done, 1 in progress, 1 open)' 2 o; } | _cdt_w)"

    _cdt_row wrapped_row_no_inprogress_no_overflow "$( { printf '%s\n' "$_cdt_dialog"; _cdt_tasks '  9 tasks (7 done, 2 open)' 2; printf '    wrapped continuation of the previous task subject\n'; } | _cdt_w)"

    _cdt_row tall_task_block "$( { printf '%s\n' "$_cdt_dialog"; _cdt_tasks '  40 tasks (20 done, 1 in progress, 19 open)' 15 o; } | _cdt_w)"

    _cdt_row prose_footer_above_tasklist_no_dialog "$( { printf 'Earlier it showed:%s\n' "$_cdt_footer"; printf 'more prose\nmore prose\nmore prose\n\n'; _cdt_tasks '  5 tasks (3 done, 2 open)' 2 o; } | _cdt_w)"

    _cdt_row task_header_prose_above_real_dialog "$( { printf '  62 tasks (55 done, 1 in progress, 6 open)\nsome reply text\n\n'; printf '%s\n' "$_cdt_dialog"; } | _cdt_w)"

    _cdt_row idle_with_tasklist "$( { cat "$_cdt_dir/claude-idle-prompt.txt"; echo; _cdt_tasks '  5 tasks (3 done, 1 in progress, 1 open)' 2 o; } | _cdt_w)"

    _cdt_row header_rows_then_footer_last "$( { _cdt_tasks '  5 tasks (3 done, 1 in progress, 1 open)' 2; printf '%s\n' "$_cdt_footer"; } | _cdt_w)"
}
