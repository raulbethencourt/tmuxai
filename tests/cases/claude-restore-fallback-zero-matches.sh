#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — no agent with this name and cwd falls back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-single.txt" "agents-none.json" default; }
