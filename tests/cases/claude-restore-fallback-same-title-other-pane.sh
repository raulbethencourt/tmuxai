#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — another pane with same title and dir makes it ambiguous: fall back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-twopanes-same-title.txt" "agents-single.json" default; }
