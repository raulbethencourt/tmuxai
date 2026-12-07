#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — two agents with same name and cwd fall back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-single.txt" "agents-two.json" default; }
