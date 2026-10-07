#!/usr/bin/env bash
# Pins: claude_stop_bg_state (claude-plugin/hook-lib.sh, standalone: no
# scripts/lib.sh, jq or python) reads a Stop payload on stdin and prints
# running | none | absent.
# Fixtures: tests/fixtures/claude-hook-stop-*.json (placeholder values,
# shaped like Claude Code 2.1.292 Stop payloads).
_cs_fix="$repo_root/tests/fixtures"
_cs_row() { printf '%s\t%s\n' "$1" "$2"; }
_cs_load() { [ -f "$repo_root/claude-plugin/hook-lib.sh" ] && source "$repo_root/claude-plugin/hook-lib.sh"; }
_cs_run() { claude_stop_bg_state <"$_cs_fix/claude-hook-stop-$1.json" 2>&1; }

expected() {
    _cs_row running_subagent running
    _cs_row shell_only none
    _cs_row empty_list none
    _cs_row key_absent absent
    _cs_row subagent_completed none
    _cs_row escaped_in_description none
    _cs_row escaped_key_in_message absent
    _cs_row pretty_printed running
    _cs_row whitespace_colon running
    _cs_row whitespace_tab running
    _cs_row mixed running
}

actual() {
    _cs_load
    _cs_row running_subagent "$(_cs_run running-subagent)"
    _cs_row shell_only "$(_cs_run shell-only)"
    _cs_row empty_list "$(_cs_run empty-list)"
    _cs_row key_absent "$(_cs_run absent)"
    _cs_row subagent_completed "$(_cs_run subagent-completed)"
    _cs_row escaped_in_description "$(_cs_run escaped-in-description)"
    _cs_row escaped_key_in_message "$(_cs_run absent-escaped)"
    _cs_row pretty_printed "$(_cs_run pretty)"
    _cs_row whitespace_colon "$(_cs_run whitespace-variants)"
    _cs_row whitespace_tab "$(_cs_run whitespace-tab)"
    _cs_row mixed "$(_cs_run mixed)"
}
