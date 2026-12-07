#!/usr/bin/env bash
# Pins: scripts/claude-resume.sh — resurrect saves a path with a space as "a\ b", which never matches $PWD, so it falls back.
# Control: the same pane saved with the raw path attaches, so the escape is the only difference.
source "$repo_root/tests/fixtures/claude-restore/harness.sh"

expected() { cr_attach 3c776427; cr_fallback; }

actual() {
    CR_WORK_NAME="work dir" cr_run "last-single.txt" "agents-single.json" default
    CR_WORK_NAME="work dir" cr_run "last-spacepath.txt" "agents-single.json" default
}
