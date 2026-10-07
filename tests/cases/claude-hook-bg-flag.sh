#!/usr/bin/env bash
# Pins: claude_bg_flag NOW BG — 1 iff BG is a digit-only epoch and
# 0 <= NOW-BG <= 300.
_cb_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _cb_row age0 1
    _cb_row age1 1
    _cb_row age300 1
    _cb_row age301 0
    _cb_row future 0
    _cb_row empty 0
    _cb_row alpha 0
    _cb_row negative_text 0
    _cb_row invalid_now 0
}

actual() {
    _cb_row age0 "$(claude_bg_flag 1000 1000 2>&1)"
    _cb_row age1 "$(claude_bg_flag 1000 999 2>&1)"
    _cb_row age300 "$(claude_bg_flag 1000 700 2>&1)"
    _cb_row age301 "$(claude_bg_flag 1000 699 2>&1)"
    _cb_row future "$(claude_bg_flag 1000 1001 2>&1)"
    _cb_row empty "$(claude_bg_flag 1000 '' 2>&1)"
    _cb_row alpha "$(claude_bg_flag 1000 12ab 2>&1)"
    _cb_row negative_text "$(claude_bg_flag 1000 -5 2>&1)"
    _cb_row invalid_now "$(claude_bg_flag abc 990 2>&1)"
}
