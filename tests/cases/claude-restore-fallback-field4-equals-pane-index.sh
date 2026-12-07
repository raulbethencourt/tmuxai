#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — a row whose window_active (field 4) equals the pane index but whose pane_index (field 6) differs is not this pane.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-field4-equals-index.txt" "agents-single.json" default 3; }
