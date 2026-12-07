#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — an id not matching ^[0-9a-f]{8}$ falls back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-single.txt" "agents-badid.json" default; }
