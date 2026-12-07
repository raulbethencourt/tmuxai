#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — empty pane title falls back to the folder list.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-emptytitle.txt" "agents-single.json" default; }
