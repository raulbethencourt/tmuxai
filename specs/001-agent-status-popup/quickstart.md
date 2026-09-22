# Quickstart: AI Agent Status Popup

How to install the plugin, run its tests, and verify by hand that each user story actually
works. The script interfaces are in [contracts/interfaces.md](./contracts/interfaces.md); the
reasoning behind the design is in [research.md](./research.md).

## Prerequisites

Verified present on the target machine at the time of planning:

| Requirement | Needed for | Verified version |
|---|---|---|
| tmux 3.3 or newer | Popup mode, pane enumeration, content capture | 3.7b |
| fzf 0.73.0 or newer | The `--tmux` popup mode (added 0.53.0) and the `every(N)` timer-driven reload (added 0.73.0) it is bound to for the refresh; also the list, the preview, and cursor tracking | 0.74.2 |
| bash 5 | The scripts themselves | present |

At least one of claude, pi or opencode must be running somewhere on the tmux server for the
interesting scenarios. All three were verified running on the target machine during planning,
each reporting its own name as its pane's command.

## Install

Add the repository as a plugin in the tmux configuration and let the plugin manager fetch it,
or point the plugin manager at a local checkout while developing. Then reload the tmux
configuration. Installation must never require a build step.

To confirm the install: the configured key opens a popup, and nothing else about the session
has changed.

## Run the tests

The runner lives at `tests/run.sh` and takes no arguments. It needs no tmux server and no fzf,
by design: it exercises only the pure functions against recorded fixtures.

Expected outcome: every case reports a pass and the runner exits zero. A failing case prints
the expected and the actual text for that case alone.

## Refresh the fixtures

Fixtures under `tests/fixtures/` are recorded real output: a pane listing from a server with
several sessions, containing at least one pane per supported agent alongside ordinary shell
panes that must not be matched. Re-record them when tmux's output format changes or a new
agent launcher appears. Never hand-edit a fixture into a shape the real tools would not
produce — a fixture that cannot occur in reality tests nothing.

## Verify each user story by hand

The constitution requires a live-session check for the parts that talk to tmux. These are
those checks, each mapping to a user story in the spec.

### Story 1 — the inventory

Start agents in three different sessions. From a fourth, unrelated pane, press the key.

Expect all three listed, each naming its agent, session, window and pane, and nothing else
listed at all. Then stop every agent and press the key again: expect an explicit statement
that no agents are running, not an empty box.

### Story 2 — the states

With the popup open and an agent actively producing output, expect that entry to read as
working. Leave the popup open and wait for the agent to stop: expect the entry to change to
done on its own within about three seconds, with no keystroke from you. Trigger a prompt that
blocks a claude or pi agent on a decision: expect that entry to read as waiting, distinctly
from both other states. opencode has no confirmed waiting signature in this slice
(scripts/lib.sh), so a blocked opencode pane is expected to read as done instead — that is the
known limitation, not a bug to chase.

Then start a new agent in another session while the popup is still open: expect it to appear
without the popup being reopened.

### Story 3 — the jump

With several entries listed, move the cursor and confirm the highlight follows. Select an
entry in a different session and confirm: expect the popup to close and the client to land in
exactly that pane.

Reopen and dismiss without choosing: expect to be back where you started with nothing changed.

Then close a listed pane from elsewhere while the popup is open, and confirm that entry:
expect one readable line saying it is gone, and no movement.

### Story 4 — the preview

Select an agent that has produced output and request the preview: expect that pane's recent
output. Dismiss it: expect the list back with the same entry still selected. Request a preview
for an agent that has produced nothing: expect a short message, not a broken window.

## Verify the non-negotiables

These are the checks that catch the ways this feature could do harm rather than merely fail.
They matter more than the feature checks above.

**Nothing is disturbed.** Record the content of an agent pane. Open the popup, let it refresh
for a minute, preview that pane several times, then dismiss. Record again. The content and the
agent's state must be identical, and the agent must not have received a keystroke (SC-007,
FR-015).

**Nothing is left running.** Hold the popup open for ten minutes, then close it. No process
belonging to the plugin may remain, and the cache file must contain only panes that currently
exist (SC-009, FR-019).

**It comes out cleanly.** `uninstall.tmux`, not a configuration reload, is what unbinds the
key: run `tmux run-shell <plugin_dir>/uninstall.tmux` by hand, before or instead of removing
the plugin — no plugin manager's clean command invokes it automatically. Reloading the tmux
configuration on its own does not remove the binding. Afterward the key binding tmuxai created
must be gone; a binding that existed on that key before tmuxai was installed is not restored,
since the plugin never recorded what, if anything, was there before (FR-018).

**It fails readably.** Make fzf temporarily unavailable on the path and press the key. Expect
one readable line naming the missing dependency, and no trace (FR-017).

## What is deliberately not here

Starting, stopping, restarting or answering an agent from the popup. This feature is
observation and navigation only (FR-016). Anything that writes into an agent pane is a scope
change, not a tweak.
