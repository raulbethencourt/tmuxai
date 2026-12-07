#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — one name+cwd match attaches to its id.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_attach 3c776427; }

actual() { cr_run "last-single.txt" "agents-single.json" default; }
