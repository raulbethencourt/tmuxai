#!/usr/bin/env bash
# Pins: working_matched claude (main-row regex with multibyte bullets) and
# waiting_matched claude (selector footer, fixed-string grep) give the same
# answers under LC_ALL=C as under UTF-8; the sidebar may run via tmux
# run-shell with a C/POSIX locale.
_clc_dir="$repo_root/tests/fixtures"
_clc_row() { printf '%s\t%s\n' "$1" "$2"; }

_clc_hollow() { cat "$_clc_dir/claude-idle-prompt.txt"; printf '\n  ◯ main\n  ◯ sugar-tester  Reading x   3m 40s · ↓ 52.3k tokens\n'; }
_clc_footer() { printf ' Which?\n\n Enter to select · ↑/↓ to navigate · Esc to cancel\n'; }

expected() {
    _clc_row roster_C 1
    _clc_row roster_utf8 1
    _clc_row hollow_C 1
    _clc_row hollow_utf8 1
    _clc_row footer_C 1
    _clc_row reply_bullet_C 0
}

actual() {
    _clc_row roster_C "$( export LC_ALL=C; working_matched claude <"$_clc_dir/claude-subagents-running.txt" 2>&1)"
    _clc_row roster_utf8 "$( export LC_ALL=C.utf8; working_matched claude <"$_clc_dir/claude-subagents-running.txt" 2>&1)"
    _clc_row hollow_C "$( export LC_ALL=C; _clc_hollow | working_matched claude 2>&1)"
    _clc_row hollow_utf8 "$( export LC_ALL=C.utf8; _clc_hollow | working_matched claude 2>&1)"
    _clc_row footer_C "$( export LC_ALL=C; _clc_footer | waiting_matched claude 2>&1)"
    _clc_row reply_bullet_C "$( export LC_ALL=C; { cat "$_clc_dir/claude-idle-prompt.txt"; printf '\n● main\n'; } | working_matched claude 2>&1)"
}
