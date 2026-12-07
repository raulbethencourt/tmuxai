#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — a braille spinner glyph in the title is stripped before matching.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_attach 3c776427; }

actual() { cr_run "last-spinner.txt" "agents-single.json" default; }
