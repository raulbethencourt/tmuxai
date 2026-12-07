# Feature Specification: Claude Session Restore

**Feature Branch**: none — spec directory `specs/005-claude-session-restore` (no branch automation configured)

**Created**: 2026-12-07

**Status**: Implemented (working tree, not committed)

**Input**: After a reboot, reopen each Claude Code pane on its own background session.

## Problem Statement

tmux-resurrect restores panes and their working directories, and can re-run `claude` in them. A re-run `claude` starts a new session, so the conversation from before the reboot is out of reach. The session still exists as a Claude background session, but nothing links the restored pane to it.

## Solution Approach

tmux-resurrect's per-process restore hook (`@resurrect-processes`) runs `scripts/claude-resume.sh` in each restored pane that was running `claude`. The script:

1. Reads the pane's row from the last tmux-resurrect save file, using the pane's session, window and pane index.
2. Takes that row's title (Claude Code sets it to the session name) and checks that no other pane in the same folder has the same title.
3. Looks up the session in `claude agents --json --all` by name and folder.
4. Runs `claude attach <id>` when all of the above identify exactly one session. Otherwise it runs `claude agents --cwd <folder>`.

The script always ends by exec'ing `claude`. It never fails the restore.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The pane MUST attach to a session only when the match is unambiguous: exactly one pane row in the save file for that folder has the pane's title, and exactly one session has that name and cwd.
- **FR-002**: The pane's own row MUST be found by session, window and pane index. No row, or an empty title, falls back.
- **FR-003**: The session id MUST be 8 lowercase hex digits before it is used. Anything else falls back.
- **FR-004**: A leading status glyph (one non-ASCII UTF-8 character and a space) MUST be stripped from titles before comparison. The strip does not depend on the locale.
- **FR-005**: The save file is read from `@resurrect-dir` (with `~` and `$HOME` expanded), otherwise from `$XDG_DATA_HOME/tmux/resurrect` or `~/.local/share/tmux/resurrect`. A missing file falls back.
- **FR-006**: Any failure (tmux query, `claude agents`, `jq`, invalid JSON, no match) MUST fall back to `claude agents --cwd "$PWD"`.

### Key Entities

- **Save file**: tmux-resurrect's `last` file. Pane rows carry the session, window index, pane index, title and folder.
- **Session**: a Claude background session, identified by id, name and cwd in `claude agents --json`.

## Success Criteria *(mandatory)*

- **SC-001**: A restored pane whose session can be identified unambiguously reattaches to that session.
- **SC-002**: Every ambiguous or failed case opens the agents list for the pane's folder.
- **SC-003**: Behaviour is covered by the `tests/cases/claude-restore-*.sh` cases (attach, fallback, folder option, glyph and unicode handling).

## Assumptions

- Claude Code sets the pane title to the session name. This is the feature's main limit.
- Verified 2026-12-07 by a live dry run: `claude agents --json --all` returns `id`, `name` and `cwd` per session, and `claude attach <id>` accepts that id.
- Verified 2026-12-07 by a live dry run: tmux-resurrect's save file has tab-separated `pane` rows with the session, window index, pane index, title and folder (prefixed with `:`) in the fields the script reads.

## Known Limits

- Two panes with the same session name in the same folder are ambiguous. Both fall back to the list.
- Without a title that matches the session name, the pane falls back to the list.

## Out of Scope

- Saving sessions, which tmux-resurrect already does.
- Claude Code's own session storage and background session lifecycle.
- The status popup (specs 001 to 004).
