#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — missing last file falls back to the folder list.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_fallback; }

actual() { cr_run "" "agents-single.json" default; }
