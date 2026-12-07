#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — two rows in last with same title and dir fall back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-dup.txt" "agents-single.json" default; }
