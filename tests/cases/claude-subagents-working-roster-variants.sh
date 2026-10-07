#!/usr/bin/env bash
# Pins two review defects in working_matched claude:
#  1. The "← N agents" footer counts OTHER background sessions waiting for
#     input (Claude Code 2.1.292 fleet nudge), not this pane's subagents, so
#     an idle pane with that footer and no roster must give 0.
#  2. The roster main row has a 2-column pointer slot ("  " or "❯ "), then
#     "●" or "◯", then "main", optionally followed by right-aligned text
#     ("↑ N more"). All of those match; a column-0 assistant reply bullet
#     that is just "● main" does not.
#
# Fixture provenance: every screen below is DERIVED from the live-captured
# tests/fixtures/claude-idle-prompt.txt (agents footer and roster removed).
# The live roster main row is "  ● main" (two leading spaces) followed by
# "  ◯ sugar-tester  <activity>  3m 40s · ↓ 52.3k tokens"; the derived
# roster below mirrors that shape. The footer-only screen is the idle
# fixture with the live footer's "← 3 agents" appended, DERIVED.
_csv_dir="$repo_root/tests/fixtures"

_csv_row() { printf '%s\t%s\n' "$1" "$2"; }

# Idle screen + a roster whose main row is "$1" (DERIVED; no footer count).
_csv_roster() {
    cat "$_csv_dir/claude-idle-prompt.txt"
    printf '\n%s\n' "$1"
    printf '  ◯ sugar-tester  Reading mark_deleted in bnsInvoice_class.php   3m 40s · ↓ 52.3k tokens\n'
}

expected() {
    _csv_row footer_only_no_roster 0
    _csv_row main_plain_bullet 1
    _csv_row main_pointer 1
    _csv_row main_hollow 1
    _csv_row main_more_suffix 1
    _csv_row reply_bullet_col0 0
}

actual() {
    _csv_row footer_only_no_roster "$( { cat "$_csv_dir/claude-idle-prompt.txt"; printf '  -- INSERT -- ⏵⏵ auto mode on · ← 3 agents · 1 shell\n'; } | working_matched claude 2>&1)"
    _csv_row main_plain_bullet "$(_csv_roster '  ● main' | working_matched claude 2>&1)"
    _csv_row main_pointer "$(_csv_roster '❯ ● main' | working_matched claude 2>&1)"
    _csv_row main_hollow "$(_csv_roster '  ◯ main' | working_matched claude 2>&1)"
    _csv_row main_more_suffix "$(_csv_roster '  ● main     ↑ 2 more' | working_matched claude 2>&1)"
    _csv_row reply_bullet_col0 "$( { cat "$_csv_dir/claude-idle-prompt.txt"; printf '\n● main\n'; } | working_matched claude 2>&1)"
}
