#!/usr/bin/env bash
# RED (strip_prompt_suggestion): a dim suggested reply after the marker and NBSP
# is dropped; the input line reads exactly marker plus NBSP. Everything else
# equals the plain capture. Live capture, Claude Code 2.1.339.
_spd="$repo_root/tests/fixtures"

expected() { sed 's/^\(❯\xc2\xa0\).*/\1/' "$_spd/claude-input-suggestion.plain.txt"; }
actual() { strip_prompt_suggestion < "$_spd/claude-input-suggestion.esc.txt"; }
