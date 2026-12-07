#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — claude agents --json failing falls back.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "last-single.txt" "FAIL" default; }
