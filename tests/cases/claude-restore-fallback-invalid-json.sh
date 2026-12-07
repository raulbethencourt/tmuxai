#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — invalid JSON from claude agents falls back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-single.txt" "agents-invalid.json" default; }
