#!/usr/bin/env bash
# RED test: list-agents.sh ORs claude_pending_flag into waiting for Claude
# panes. A static idle Claude screen (unchanged for 100 s, no dialog text) is
# done today; the pending/pin options must turn it waiting. Output is
# "<state> <number of three-option display-message queries>" per scenario.

_clp_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
_clp_screen="$_clp_h/claude-idle-prompt.txt"
_clp_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _clp_row none 'done 1'
    _clp_row pending_now_no_pin 'waiting 1'
    _clp_row stale_pin_matches 'waiting 1'
    _clp_row stale_pin_other_fp 'done 1'
    _clp_row stale_no_pin 'done 1'
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_clp_h/claude-hook-reader-helpers.sh"
    local now fp old
    now=$(date +%s)
    fp=$(_chr_fp "$_clp_screen")
    old=$((now - 100))
    _clp_row none "$(_chr_lister_state claude '||' "$_clp_screen")"
    _clp_row pending_now_no_pin "$(_chr_lister_state claude "$now||" "$_clp_screen")"
    _clp_row stale_pin_matches "$(_chr_lister_state claude "$old|$old:$fp|" "$_clp_screen")"
    _clp_row stale_pin_other_fp "$(_chr_lister_state claude "$old|$old:$((fp + 1))|" "$_clp_screen")"
    _clp_row stale_no_pin "$(_chr_lister_state claude "$old||" "$_clp_screen")"
}
