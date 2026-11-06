# Interface Contracts: AI Agent Status Popup

The plugin's external surface is one key binding, four scripts with defined inputs and
outputs, one cache file, and the set of tmux commands it is allowed to issue. Everything
recorded here is something a later change must not break silently.

## 1. Plugin entry point

`tmuxai.tmux` at the repository root is the file a plugin manager runs. It installs exactly
one key binding, records in its own internal tracking option which key that was (section 8),
and returns. It starts nothing, writes nothing outside the cache directory, and leaves no
background process behind.

- Input: none. It reads a tmux option for which key to bind, falling back to a built-in default when that option is unset.
- Output: nothing on success. On failure, one readable line (FR-017).
- Postcondition: one binding exists and the internal tracking option holds the key that was bound. `uninstall.tmux`, run by hand — no plugin manager's clean command invokes it automatically — unbinds that exact key and clears the tracking option, removing exactly what this plugin itself created. It does not restore a binding that existed on that key before installation: the plugin never recorded what, if anything, was there before, so it has nothing to restore (FR-018).

## 2. The lister

`scripts/list-agents.sh` writes the current agent inventory to standard output and exits. It is
re-run on every refresh tick, so it must be fast and must never block.

- Input: none.
- Output: zero or more lines, one per agent instance, tab separated, with the pane reference as the first field so it can serve as the identity column for cursor tracking.
- Field order: pane reference, state, agent, session, window, pane, title, path.
- Row order: grouped by session (sorted lexically), then by window index and pane index within a session (both sorted numerically) — so a session's panes stay adjacent and the same set of rows always comes out in the same order regardless of the order tmux's own pane listing returned them in (FR-014).
  **SUPERSEDED in part** (owner decision, 2026-11-06, `specs/003-three-pane-layout/spec.md` FR-003 as amended 2026-11-06): rows are now ordered by project name, then git branch, then window and pane numerically, and are no longer grouped by session. The session name is no longer shown in any row. The input-order-independence guarantee above still holds.
- Empty output is valid and means no agents are running. The caller, not this script, renders the message FR-006 requires.
- Exit status is zero even when the inventory is empty. It is non-zero only when the inventory could not be gathered at all.
- Side effects: reads the tmux pane listing, captures content from detected agent panes only, and rewrites the cache file. It reads no process table and sends nothing to any pane (FR-015).

## 3. The preview

`scripts/preview.sh` takes one pane reference and writes that pane's recent output to standard
output.

- Input: a single pane reference, as its argument.
- Output: that pane's recent content, bounded to a fixed number of scrollback lines, with colour preserved.
- A pane that no longer exists, or that has produced nothing, yields a short human-readable line rather than an error or silence. This covers User Story 4's third scenario and FR-012.
- Side effects: none whatsoever on the observed pane. Capturing is a pure read (R6).

## 4. The popup

`scripts/popup.sh` is what the key binding runs. It owns the whole interaction.

- Preconditions, checked before anything is drawn: fzf is present, a tmux server is reachable, and the invoking client's terminal is at least 80 columns by 15 rows. A missing dependency or an undersized terminal produces one readable line and a non-zero exit, never a trace (FR-017).
- It records the invoking client before opening the popup, so that a later switch targets the right client (R7).
- It opens fzf inside a tmux popup, seeded by the lister, refreshing on a one-second timer, previewing through the preview script, with the cursor tracked by pane reference.
- On confirmation it receives the chosen pane reference on fzf's standard output and switches the recorded client to that pane.
- On dismissal it exits zero having changed nothing at all (FR-011).
- If the chosen pane has disappeared between the last refresh and the switch, it reports that in one line and leaves the client exactly where it was (FR-012).

## 5. The pure functions

`scripts/lib.sh` is sourceable with no side effects and issues no tmux command at load time.
This property is what makes the tests possible (R10), so it is a contract rather than a habit.

- Every function in it is a text transformation: text in through standard input or arguments, text out.
- It holds the Recognised Agent Set (data-model.md): one table naming each recognised agent and, alongside each name, the waiting signature that means that agent is blocked on the user.
- Sourcing it must never require a running tmux server, a terminal, or an existing cache file.

## 6. Cache file

One line-oriented file under the user's cache directory.

- Format: one record per line, tab separated: pane reference, fingerprint, moment of last change.
- Written in full on each tick; never appended to.
- Absent, empty, or unparseable content is not an error. Each unreadable record is treated as a first sighting of that pane.
- Deleting the file at any time is safe and costs at most two ticks (about two seconds) of state accuracy: every pane briefly reads as working — or as waiting, if it is already blocked on a prompt — through the same two-tick grace window `classify_state` applies to a genuine change (research.md R9), then settles into its accurate state.

## 7. tmux commands issued

These are the only tmux commands the plugin runs, and the only ones a reviewer should find in
it:

- Listing sessions, with no format string, used only as the popup's is-a-server-reachable precondition check.
- Listing panes across all sessions, with an explicit format string, used once per refresh tick to build the inventory.
- Capturing pane content, read-only, used twice with different bounds: one screenful (no `-S`/`-E`) per detected agent pane, to fingerprint its content for state classification (the lister); and a fixed slice of scrollback (`-S`), for the preview.
- Displaying a message, read-only, used three times, all in the popup: to record the invoking client before the popup opens; to read that client's terminal dimensions for the too-small check before anything is drawn; and to confirm a selected pane still exists, and read its current session and window, before switching to it.
- Switching the client, selecting a window, selecting a pane — one call each, and only in response to a confirmed selection.
- Binding one key (the entry point) and unbinding one key (`uninstall.tmux`).
- Reading the user's key-binding option (the entry point); reading, setting, and clearing the plugin's own internal tracking option that records exactly which key ended up bound (the entry point sets it, `uninstall.tmux` reads and then clears it — section 8).
- Drawing the popup itself: fzf's own `--tmux` mode issues tmux's own popup command on the plugin's behalf. This is the one command none of the four scripts calls directly, but every run of `scripts/popup.sh` depends on it, so it belongs on this list too.

Anything that sends keys to a pane, resizes a pane, or enables a monitoring option falls
outside this contract and violates FR-015 or FR-016.

Every command above is invoked with its targets as separate arguments — never assembled into
a string and handed to a shell, and never through `eval` — and every pane target is the
pane's own stable identifier (`#{pane_id}`), never a session or window name, which a user can
rename at any time.

## 8. Options

| Option | Purpose | Default |
|---|---|---|
| key binding (`@tmuxai-key`) | Which key opens the popup | A built-in default, documented in the README |
| internal tracking option (`@tmuxai-bound-key`) | Not user-facing configuration. The plugin's own note to itself of exactly which key it bound, written when it loads and read (then cleared) by `uninstall.tmux`, so unbinding always targets the key that was actually bound rather than a since-changed `@tmuxai-key` or built-in default | Unset until the plugin loads; cleared again on unload (FR-018) |

No other option is part of the user-facing configuration surface. Popup size is not one of
them: it is a built-in constant in `scripts/popup.sh`, clamped to the terminal, and no tmux
option is consulted for it. This is the deliberate limit of the configuration surface under
Principle I; a second user-facing option waits for a second concrete need, and popup size has
not presented one.
