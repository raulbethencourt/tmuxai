#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — a title with no glyph is used as-is.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_attach 3c776427; }

actual() { cr_run "last-noglyph.txt" "agents-single.json" default; }
