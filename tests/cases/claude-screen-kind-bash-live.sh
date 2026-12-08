#!/usr/bin/env bash
# Spec 006, gate L3 (T042): claude_screen_kind gives `permission` for a live
# Bash permission dialog captured from Claude Code v2.1.339 (curl, 4 options,
# footer "Tab to amend · ctrl+x r to report unwanted prompt · Esc to cancel").
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_ckbl="$repo_root/tests/fixtures"

expected() { printf 'bash_live\tpermission\n'; }
actual() { _css_rows "bash_live=cat '$_ckbl/claude-permission-dialog-bash-live.txt'"; }
