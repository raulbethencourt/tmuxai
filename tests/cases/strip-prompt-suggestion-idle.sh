#!/usr/bin/env bash
# RED (strip_prompt_suggestion): an escape-preserving capture of an idle empty
# input box strips to the plain capture byte for byte. Live Claude Code 2.1.339
# captures; the only raw difference is a styled trailing space on wrapped lines,
# which tmux's plain capture drops, so the function must trim trailing spaces.
_spi="$repo_root/tests/fixtures"

expected() { cat "$_spi/claude-input-idle.plain.txt"; }
actual() { strip_prompt_suggestion < "$_spi/claude-input-idle.esc.txt"; }
