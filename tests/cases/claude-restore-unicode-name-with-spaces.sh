#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — spaces and non-ASCII in the session name still match.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_attach 0a1b2c3d; }

actual() { cr_run "last-unicode.txt" "agents-unicode.json" default; }
