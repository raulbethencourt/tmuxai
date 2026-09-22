# Implementation Plan: AI Agent Status Popup

**Branch**: none — spec directory `specs/001-agent-status-popup` | **Date**: 2026-09-22 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-agent-status-popup/spec.md`

## Summary

One key binding opens a popup listing every pane on the local tmux server that is running
claude, pi or opencode, each tagged working, waiting or done, refreshing once per second.
The user moves a cursor through the list, can preview the selected pane's recent output,
and presses enter to jump to it.

The design is a handful of shell scripts plus fzf. tmux enumerates panes, names the agent
running in each, and reads their content; a small cache file carries the only state that
must survive between refresh ticks; fzf supplies the popup frame, the cursor, scrolling,
the preview window and the one-second reload.

## Technical Context

**Language/Version**: bash, targeting the bash 5 present on the target machine. POSIX shell
constructs preferred; bash-only features used where they earn their keep.

**Primary Dependencies**: tmux, verified locally at 3.7b. fzf, verified locally at 0.74.2.
Nothing else: no process-inspection tooling, no language runtime, no package manager, no
framework. Removing the process-tree walk after measurement (R2) removed the only reason this
plugin would have needed anything beyond tmux, fzf and standard shell utilities.

**Storage**: one state file under the user's cache directory, holding one line per observed
agent pane: a fingerprint of its last captured content and the moment that fingerprint last
changed. Rewritten each refresh tick. No database, no daemon, nothing that outlives the popup.

**Testing**: a dependency-free shell test runner committed to the repository. The pure
functions — pane-list parsing, agent matching, state classification — read recorded
fixture text and are exercised with no tmux server running.

**Target Platform**: Linux, one local tmux server, one user.

**Project Type**: tmux plugin, installable by a tmux plugin manager, shell only.

**Performance Goals**: a refresh tick completes comfortably inside one second on a server
with 40 panes. A tick issues one pane listing regardless of how many panes exist, plus one
content capture per detected agent pane only. No process table is read.

**Constraints**: strictly read-only toward observed panes. No process survives the popup
closing. Failures produce one readable line. Unloading the plugin leaves no binding, hook or
option behind.

**Scale/Scope**: tens of panes, a handful of agents, one machine. Explicitly not multi-user,
not remote, not multi-server.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Gate | Verdict |
|---|---|---|
| I. Simplicity First | No abstraction without a second use case; fewest moving parts | PASS. Six small shell files total — `tmuxai.tmux` and `uninstall.tmux` at the repository root, plus the four scripts under `scripts/` (interfaces.md sections 2-5) — one cache file, one external tool. No configuration framework, no plugin layer, no indirection. The Recognised Agent Set is one table in one file. |
| II. Fast Iteration Over Ceremony | Small changes, reloadable in a live session | PASS. Every script runs standalone from a shell, so most changes are testable without reloading tmux at all; the binding is re-read by sourcing the entry script. |
| III. tmux-Native and Dependency-Minimal | Built on tmux primitives; any dependency justified in writing | DEVIATION, recorded in Complexity Tracking below. Pane enumeration, content capture and client switching are all tmux primitives. The selection interface is not: fzf is added deliberately. |
| IV. Verify in a Real Session Before Done | Automated tests for tmux-independent logic; declared manual check for glue | PASS by design. Parsing and classification are deliberately separated from every tmux call so they can be tested against fixtures; the popup, preview and jump are verified by hand in a live session. |
| V. Reversible, Single-User Scope | Small reversible steps; clean unload | PASS. No persistent server state. The only artifact outside the repository is a cache file that is safe to delete at any moment. Unloading removes the binding. |

Post-design re-check appears at the end of this document.

## Project Structure

### Documentation (this feature)

```text
specs/001-agent-status-popup/
├── spec.md              # Written by /speckit-specify
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   └── interfaces.md
├── checklists/
│   └── requirements.md  # Written by /speckit-specify
└── tasks.md             # Written later by /speckit-tasks, not by this command
```

### Source Code (repository root)

```text
tmuxai.tmux              # Plugin entry point: reads options, installs one key binding
uninstall.tmux           # Clean unload: unbinds the recorded key, clears the tracking option
scripts/
├── popup.sh             # Opens the popup, runs fzf, acts on the chosen pane
├── list-agents.sh       # Emits one line per agent pane; re-run every refresh tick
├── preview.sh           # Emits the selected pane's recent output for the preview window
└── lib.sh               # Shared pure functions plus the Recognised Agent Set
tests/
├── run.sh               # Dependency-free test runner
├── fixtures/            # Recorded pane-list text
└── cases/               # One file per behaviour under test
```

**Structure Decision**: A flat plugin layout, matching the convention of a single entry
script named after the plugin at the repository root with helper scripts beside it. There is
no source and library split, because there is no library to share: `lib.sh` exists only so the
pure functions have a home the tests can source without tmux being involved. No per-feature
nesting either, because the constitution's simplicity-first stance makes a second feature's
structure a problem to solve when a second feature exists.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Runtime dependency on fzf, beyond tmux and a shell (Principle III) | fzf supplies, as configuration rather than as code, every interactive requirement in the spec: a scrolling keyboard-navigable list (FR-008, FR-013), a live preview window (FR-010), a one-second self-refresh through its timer event bound to a synchronous reload (FR-007), and cursor stability across refreshes by tracking an identity column — without which FR-007's refresh would actively sabotage FR-008's selection every second. | Hand-rolling this in shell means a raw key-read loop, viewport scrolling, flicker-free redraw, cursor identity across reloads, and a split preview renderer: several hundred lines of terminal handling, and precisely the code most likely to be subtly wrong. tmux's own menu facility can neither preview nor refresh. tmux's tree chooser, the one native facility with a live preview, cannot run inside a popup at all. The user was shown this tradeoff explicitly and chose fzf. The dependency stays contained: one invocation in one script, checked for at startup, with a single readable line if it is missing (FR-017). |

## Post-Design Constitution Re-Check

Re-evaluated after Phase 1. No new violations. The design added one cache file, which the
constitution's environment constraints permit explicitly, and no daemon or background
process: the refresh loop is fzf's own and dies with the popup, satisfying FR-019 and SC-009.
The fzf dependency remains the single recorded deviation, unchanged in scope from the
pre-design assessment.
