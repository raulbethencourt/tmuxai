#!/usr/bin/env bash
# RED test: hooks only add to Claude panes. A non-claude (opencode) pane with
# pending/bg set is unaffected and never has the options queried; a Claude
# pane with the scraped waiting dialog stays waiting with no options set; and
# a Claude pane's options are fetched with exactly one query.

_cla_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
_cla_screen="$_cla_h/claude-idle-prompt.txt"
_cla_dialog="$_cla_h/claude-permission-dialog-bash.txt"
_cla_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _cla_row opencode_pending_ignored 'done 0'
    _cla_row opencode_bg_ignored 'done 0'
    _cla_row claude_scraped_waiting_no_options 'waiting 1'
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_cla_h/claude-hook-reader-helpers.sh"
    local now
    now=$(date +%s)
    _cla_row opencode_pending_ignored "$(_chr_lister_state opencode "$now||" "$_cla_screen")"
    _cla_row opencode_bg_ignored "$(_chr_lister_state opencode "||$now" "$_cla_screen")"
    _cla_row claude_scraped_waiting_no_options "$(_chr_lister_state claude '||' "$_cla_dialog")"
}
