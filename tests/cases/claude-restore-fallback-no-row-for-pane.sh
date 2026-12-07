#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — no row in last for this pane falls back to the folder list.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-nomatch.txt" "agents-single.json" default; }
