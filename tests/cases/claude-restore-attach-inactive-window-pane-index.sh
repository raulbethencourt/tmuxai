#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — pane key is session/window/pane_index (fields 2,3,6), not window_active (field 4).
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_attach 3c776427; }

actual() { cr_run "last-inactive-window-pane3.txt" "agents-single.json" default 3; }
