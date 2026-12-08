#!/usr/bin/env bash
# RED (strip_prompt_suggestion): text really typed in the input (not dim) is
# kept; output equals the plain capture. Live capture, Claude Code 2.1.339.
_spt="$repo_root/tests/fixtures"

expected() { cat "$_spt/claude-input-typed.plain.txt"; }
actual() { strip_prompt_suggestion < "$_spt/claude-input-typed.esc.txt"; }
