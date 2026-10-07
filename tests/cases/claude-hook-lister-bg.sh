#!/usr/bin/env bash
# RED test: list-agents.sh ORs claude_bg_flag into working for Claude panes.
# Static idle screen is done today; a fresh bg epoch must make it working, a
# 301 s old one must not.

_clb_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
_clb_screen="$_clb_h/claude-idle-prompt.txt"
_clb_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _clb_row bg_now 'working 1'
    _clb_row bg_100s 'working 1'
    _clb_row bg_301s 'done 1'
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_clb_h/claude-hook-reader-helpers.sh"
    local now
    now=$(date +%s)
    _clb_row bg_now "$(_chr_lister_state claude "||$now" "$_clb_screen")"
    _clb_row bg_100s "$(_chr_lister_state claude "||$((now - 100))" "$_clb_screen")"
    _clb_row bg_301s "$(_chr_lister_state claude "||$((now - 301))" "$_clb_screen")"
}
