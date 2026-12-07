---

description: "Task list for Claude session restore"

---

# Tasks: Claude Session Restore

**Input**: `/specs/005-claude-session-restore/` — spec.md

**Tests**: Each behaviour has a `tests/cases/claude-restore-*.sh` case. The harness (`tests/fixtures/claude-restore/harness.sh`) runs the script in a sandbox with stub `tmux` and `claude` on `PATH`. No existing test file is modified.

## Paths

- Built: `scripts/claude-resume.sh`, `README.md` (section "Restore Claude sessions after a reboot")
- New: `tests/cases/claude-restore-*.sh` (20 cases), `tests/fixtures/claude-restore/` (harness, save-file and agents fixtures)

---

## Phase 1: Implementation

- [x] T001 `scripts/claude-resume.sh`: find the pane's row in the resurrect save file, match its title against the folder's other panes, look up the session in `claude agents --json --all`, then `exec claude attach <id>` or fall back to `claude agents --cwd`.
- [x] T002 Strip the leading status glyph from titles under `LC_ALL=C` before comparison.
- [x] T003 Resolve the save file from `@resurrect-dir` (`~` and `$HOME` expanded), else the XDG default.

## Phase 2: Tests

- [x] T004 Attach cases: single match; pane found in an inactive window by its pane index.
- [x] T005 Fallback cases (12): no row for the pane; missing save file; empty title; zero matches; two matches; duplicate rows in the save file; same title in another pane of the folder; empty agent list; `claude agents` fails; invalid JSON; invalid id; pane index equal to field 4.
- [x] T006 Option and title cases: `@resurrect-dir` as `$HOME` and as `~`; XDG data home; braille spinner glyph stripped; title without glyph; unicode name with spaces.

## Phase 3: Documentation

- [x] T007 `README.md`: section with the `@resurrect-processes` line, requirements and known limits.
- [x] T008 `specs/005-claude-session-restore/spec.md` and `tasks.md`.

## Phase 4: Verification

- [ ] T009 Run the `claude-restore` cases and record the result.
- [ ] T010 Live check: reboot (or kill the server) with tmux-resurrect and the `@resurrect-processes` line set; confirm a single-match pane reattaches and an ambiguous pane opens the agents list.

---

## Dependencies

- Phase 4 follows Phases 1 to 3.
- Commits are made only on the owner's explicit confirmation.
