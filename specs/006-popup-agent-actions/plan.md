# Implementation Plan: Popup Actions for Agents

**Branch**: none — spec directory `specs/006-popup-agent-actions` | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md) (amended 2026-12-07)

**Input**: the feature specification as amended on 2026-12-07 after plan review. Live evidence was gathered on 2026-12-07 against Claude Code 2.1.337, tmux 3.7b (mode-keys vi) and fzf 0.74.2, and is summarised in research.md with evidence paths.

## Summary

Three new fzf bindings in the existing popup act on the selected row:

- `alt-r` reply
- `alt-a` approve
- `alt-x` kill

Restart is deferred (research R8).

Each binding runs one new script, `scripts/actions.sh`, with four arguments:

- the verb;
- the row's pane reference;
- the row's hidden screen fingerprint, from the refresh the user is looking at;
- the invoking client.

The script first checks the pane:

- It reads the pane's facts in one tmux call: id, pid, copy mode, synchronized input and foreground command. The pane must still exist, run `claude`, be out of copy mode and not be synchronized.
- Approve and reply do not identify the Claude session and run no `ps` (owner decision B1, 2026-12-07). Their identity proof is the whole-screen fingerprint check.

After those checks:

- **Reply and approve** classify one capture of the pane with a pure recogniser and compare that capture's fingerprint to the row's. Only then do they send keys:
  - approve sends the literal `1`;
  - reply sends the literal text, then Enter.
- **Reply** checks the screen when the entry opens and again on the confirming key.
- **Kill** identifies the session. It takes the id from the pane's process line when that line is exactly `claude attach <8hex>`. Otherwise it applies spec 005's unambiguous title rule in full, through helpers shared with `claude-resume.sh` in `scripts/lib.sh`. A pane in Claude's agent view is refused. Kill shows the session's readable name and the project, asks a default-no question, re-resolves the same id, prints "stopping…" and runs `claude stop <id>`.

Every run ends with exactly one `tmuxai: …` line on the invoking client's tmux message line, naming the project.

A `focus` guard disables the three keys whenever a reload moved the cursor to another row. They stay off until the user moves the cursor (owner decision W2, 2026-12-07).

State detection does not change.

## Technical Context

**Language/Version**: bash 5, as in the rest of the plugin.

**Primary Dependencies**:
- tmux 3.7b and fzf 0.74.2, both already required.
- The Claude Code CLI (`claude stop`, `claude agents --json --all`), `jq` and `timeout`. All three are already used by spec 005's `scripts/claude-resume.sh`.
- `ps` from procps-ng. New on the popup path, used by kill only; see Complexity Tracking.

**Storage**: nothing new. The fingerprint travels inside the fzf row. No new file, tmux option or hook.

**Testing**: `tests/run.sh`, in three layers:
- pure `lib.sh` cases against live-captured or marked-reconstructed fixtures;
- sandbox cases that run `scripts/actions.sh` and `scripts/list-agents.sh` against stub `tmux`, `ps` and `claude` on PATH (real `jq`), the same pattern as the spec 004 and 005 cases;
- manual live checks, stated explicitly in quickstart.md (Constitution IV).

**Target Platform**: Linux, tmux plugin loaded from `tmuxai.tmux`. The popup runs under `run-shell -b`, so the actions inherit the tmux server's environment. Live gates are therefore run through `tmux run-shell`.

**Project Type**: tmux plugin (shell scripts plus fzf).

**Performance Goals**: the effect is visible within 2 s (SC-002). Approve and reply are a handful of tmux calls. Kill is bounded by `timeout 10` on each CLI call.

**Constraints**:
- No key binding outside fzf.
- Existing popup keys are unchanged.
- The owner's tmux root bindings (`M-h/j/k/l`, `C-h/j/k/l`) are avoided.
- Nothing is sent unless every check passes.
- One readable line per outcome. No raw error text.

**Scale/Scope**: one user, a few to ~20 agent panes, one action at a time.

## Constitution Check (gate, before Phase 0)

| Principle | Verdict | Notes |
|---|---|---|
| I. Simplicity First | PASS | One new script, three pure functions, one hidden row field, one inline guard bind. No option and no persistent state. Restart was removed rather than built around a failed gate. |
| II. Fast Iteration | PASS | Three story-sized commits (approve, reply, kill), each reloadable and observable on its own. |
| III. tmux-Native, Dependency-Minimal | PASS, one recorded addition | Built on `send-keys`, `capture-pane`, `display-message`, `list-panes` (kill fallback), tmux formats (`pane_in_mode`, `pane_synchronized`) and fzf's own `execute`, `transform`, `unbind` and `rebind`. `ps` is new on the kill path only (Complexity Tracking). Spec 005's matching logic is reused, not duplicated. `jq`, `timeout` and `claude` are existing spec 005 dependencies. A missing tool degrades to one line. |
| IV. Verify in a Real Session | PASS by design | Pure logic and every refuse/send branch are automated. Live behaviour is listed as gates L3 to L11 and per-story steps in quickstart.md, all reported as manual. |
| V. Reversible, Single-User | PASS | fzf bindings die with the popup. No tmux binding, option, hook or file is added. `uninstall.tmux` is unchanged (FR-020, SC-009). |
| Constraint: errors as one line through tmux messaging | PASS | `display-message -c CLIENT -l` (R11). |
| Constraint: secrets | N/A | None handled. |

## Design at a glance

| Key | Action | Reads input | Checks before acting | Sends / calls |
|---|---|---|---|---|
| `alt-r` | reply | one line inside the popup (`execute`) | pane facts (exists, claude, not in a mode, not synchronized); at open: kind is `prompt` and fingerprint equals the seen one; text verdict `ok`; at confirm: facts, kind `prompt`, fingerprint equals the seen one. No session id, no `ps`. | `send-keys -l -- TEXT`, then `send-keys Enter` (a failed Enter says the text may remain in the input) |
| `alt-a` | approve | none (`execute-silent`) | pane facts; kind is `permission`; fingerprint equals the seen one. No session id, no `ps`. | `send-keys -l 1` (no Enter) |
| `alt-x` | kill | `y`/`N` inside the popup (`execute`) | pane facts; session id from the line `claude attach <8hex>`, else spec 005's unambiguous title rule; a `claude agents` pane refused; session listed by Claude; explicit yes; facts and the same id again | prints "stopping…", then `claude stop ID` |

The legend is a two-line `--header`: `M-r reply  M-a approve` / `M-x kill`.

Guard: a `focus` event caused by the refresh reload disables the three keys until the user moves the cursor (R13). The `every(1)` bind is unchanged.

## Spec amendments made in this phase (owner decisions and evidence, 2026-12-07)

- **Restart deferred.** US4, FR-010, FR-011 and the restart parts of FR-001, FR-016, FR-017, FR-018 and SC-004 are withdrawn. Evidence is in research R8.
- **FR-006 and FR-007.** "Waiting on a permission dialog" now reads "the pane's screen shows a permission dialog". The list's state can disagree, for example on the Write dialog (R1).
- **FR-016 and SC-002.** The outcome line appears on the invoking client's tmux message line while the popup stays open.
- **FR-008.** The kill confirmation names the session's readable name and the project.
- **FR-009 and FR-014.** Kill stops one session. Any other pane attached to that session shows it stopped too. FR-009 was verified live.
- **FR-012, FR-013 and FR-022 (owner decision B1).** Approve and reply identify nothing but the pane and its screen: the fingerprint check is their identity proof. The session-identity requirement is narrowed to kill.
- **FR-023 (owner decision W2).** The guard lasts until the user moves the cursor, not one refresh.
- **FR-013.** Reply also compares the screen when the entry opens.
- **New requirements:**
  - FR-021: copy mode and synchronized input are refused.
  - FR-022: the session must be identifiable without doubt.
  - FR-023: the moved-selection guard.
  - FR-024: unsafe reply text is refused.
- **Assumptions added:** footer churn refuses a reply (the conservative FR-013 reading); the small-terminal edge case is covered by the popup's floor.

## Critic re-review resolutions (2026-12-07)

| Finding | Resolution | Decided by |
|---|---|---|
| B1 | Approve and reply need neither the session id nor `ps`. Their identity proof is the whole-screen fingerprint check, at the keypress, and for reply also when the entry opens and on confirm. FR-022 and the "same session" clause of FR-012 are narrowed to kill. Kill takes the id from the line `claude attach <8hex>`, else applies spec 005's unambiguous rule in full (glyph-stripped title matches exactly one session of that folder, and no other pane in the folder has that title), else refuses. The shared helper is `strip_status_glyph` and `session_id_by_name_cwd` in `scripts/lib.sh`, called by `claude-resume.sh` and `actions.sh`. A pane in the agent view (`claude agents`) is refused. Cases 29a, 34, 34a to 34e. | **Owner, 2026-12-07** |
| W2 | The `every(1)` chain loses its `rebind`. A reload-caused focus change unbinds the keys, and only a user-caused focus change rebinds them. fzf 0.74.2's man page documents `FZF_ACTION`. L9 gains a reorder step with a `pane_ref` comparison fallback. The single-quoting of the transform is noted in contracts. | **Owner, 2026-12-07** |
| W3, N8 | The roster block is stripped with the task list before the 12-line window is taken. The anchor check and the residue scan use that one window. Cases 9a to 9c. | Critic re-review |
| N4 | Sandbox round trip from the real lister to approve (case 26a). | Critic re-review |
| N5 | SC-005 reads "every action that starts produces exactly one line". A key pressed under the guard produces none. | Critic re-review |
| N6 | Partial send: text sent, Enter failed. The outcome says the text may remain in the input (cases 35a, 35b). | Critic re-review |

## Constitution Check (re-check, after Phase 1 design)

| Principle | Verdict | Notes |
|---|---|---|
| I | PASS | Rejected heavier options: <ul><li>an fzf query-mode state machine;</li><li>outcome temp files;</li><li>a `--listen` socket;</li><li>a narrower footer-excluding fingerprint (a second lister fingerprint);</li><li>a separate confirmation-parse function;</li><li>a size check;</li><li>restart via pane respawn.</li></ul> |
| II | PASS | Approve, then reply (after gate L8), then kill. Each ships alone. |
| III | PASS, recorded addition | `ps` only. |
| IV | PASS | Every refuse/send branch has a sandbox case. Every live-only behaviour has a named gate. |
| V | PASS | Nothing outlives the popup. |

## Project Structure

### Documentation (this feature)

```text
specs/006-popup-agent-actions/
├── spec.md              # amended 2026-12-07
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── interfaces.md
├── checklists/requirements.md
└── tasks.md             # next phase, not created here
```

### Source Code (repository root)

```text
scripts/
├── actions.sh           # NEW: reply | approve | kill
├── lib.sh               # + claude_screen_kind, claude_attach_id, claude_in_agent_view, reply_text_check,
│                        #   + strip_status_glyph and session_id_by_name_cwd (moved from claude-resume.sh, shared)
├── list-agents.sh       # + hidden row field 3 (fingerprint), joined after render_display
├── popup.sh             # + --header legend, + alt-r/alt-a/alt-x binds, + focus guard (every(1) unchanged)
├── preview.sh           # unchanged
└── claude-resume.sh     # sources lib.sh and calls the two shared helpers; behaviour unchanged
tests/
├── run.sh               # unchanged
├── cases/               # + new cases only; no existing case edited
└── fixtures/            # + live captures and marked reconstructions; + actions sandbox helper
README.md                # + "Actions" section
tmuxai.tmux, uninstall.tmux   # unchanged
```

**Structure Decision**: one new script next to `preview.sh`. Pure logic lives in `lib.sh`. The guard is an inline fzf `transform`. A script would spawn bash and source `lib.sh` on every cursor move, which is too slow for a one-word test.

### Implementation order

1. `list-agents.sh`: field 3, plus the new lister case. The full suite must stay green (no existing case is touched).
2. `lib.sh`: the pure functions, with their fixtures and cases written first. First move `strip_status_glyph` and `session_id_by_name_cwd` out of `claude-resume.sh` and confirm that the existing `claude-restore-*` cases still pass unedited.
3. `actions.sh`: the common checks and the approve path, with sandbox cases (including the lister round trip). Then `popup.sh`: the `alt-a` bind, the legend and the focus guard. Run live gates L5, L6 and L9.
4. Live gate L8. If it passes, build the reply path, its sandbox cases and the `alt-r` bind, then run L7.
5. The kill path (attach line, title fallback, agent-view refusal), its sandbox cases and the `alt-x` bind.
6. README "Actions" section: the keys, Claude Code only, the refusals, Ctrl-C cancels, and that kill affects every pane showing the same session and identifies it by the attach line or a unique title.

## Complexity Tracking

| Deviation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| `ps` process inspection on the kill path only, against 001 R2 "no process inspection" (the lister, approve and reply keep 001 R2) | The session id exists only in the attach client's command line, and that line is the only signal found that changes when the client navigates to the agent view (R5). Kill is the one action that needs the id. tmux exposes only the command name. | The pane title alone is not unique, so it is only a fallback under spec 005's full rule. `CLAUDE_AGENTS_SELECT` keeps a stale id. `claude agents --json` has no pane mapping. |

## Testable Behaviors

Types: **unit** is a pure `lib.sh` case. **sandbox** runs `actions.sh` or `list-agents.sh` against stub tmux, ps and claude, and asserts the recorded calls and output. **manual** is a live check, reported as manual.

`claude_screen_kind` (unit):
1. Live Fetch permission dialog gives `permission`.
2. Live Write permission dialog (footer ` Esc to cancel · …`, last option `3. No`) gives `permission`.
3. Existing Bash fixture (reconstructed; L3) gives `permission`.
4. Existing Edit fixture gives `permission`.
5. A Fetch dialog whose question wraps onto two lines (reconstructed narrow-pane fixture; L10) gives `permission`.
6. The same dialog wrapped onto three lines gives `other`.
7. A Fetch dialog with the live prompt block below it (rule, `❯`+NBSP, rule, status line, `-- INSERT --`) gives `other`.
8. A Fetch dialog with a prose line below it gives `other`.
9. A Fetch dialog followed by a task-list block gives `permission`. So does one followed by 1 to 3 roster lines (`  ● main`, `  ◯ name …`).
9a. A Fetch dialog followed by 5 or more roster rows gives `permission`. The fixture is built so that option 1 falls outside the 12-line window unless the roster is stripped first (critic finding W3/N8).
9b. A question dialog followed by 5 or more roster rows gives `question`, for the same reason.
9c. A dialog quoted above a live prompt, with 5 or more roster rows below, gives `other`.
10. Live AskUserQuestion dialog gives `question`.
11. Existing multi-question and task-list question fixtures give `question`.
12. A question worded "Do you want to …?" with ` ❯ 1. Yes` and an Enter-to-select footer gives `question`.
13. A permission dialog with the cursor on option 2 gives `other`.
14. Option 1 reading "Yes, and don't ask again…" gives `other`.
15. Existing idle fixture gives `prompt`. So does the live idle capture with the `← 3 agents` footer.
16. Live working screen (spinner `✶ Thundering… (17s · …)` above an empty prompt) gives `other`.
17. A prompt line with draft text gives `other`.
18. An empty prompt with no `-- INSERT --` line gives `other`.
19. Empty input gives `other`.

`claude_attach_id` (unit):
20. `claude attach 737aaf7a` gives `737aaf7a`. A zsh line plus that line gives the same.
21. Each of these gives empty:
    - `claude agents`
    - `/home/u/.local/bin/claude attach 737aaf7a`
    - two attach lines
    - uppercase hex
    - 9 hex characters
    - a trailing extra argument
    - `claude attach myname`
    - plain `claude`

`claude_in_agent_view`, `strip_status_glyph` and `session_id_by_name_cwd` (unit):
21a. `claude_in_agent_view` succeeds for `claude agents` and `/home/u/.local/bin/claude agents --cwd /x`, and fails for `claude attach 737aaf7a`, a zsh line and empty input.
21b. `strip_status_glyph` removes one leading non-ASCII character plus a space, under any locale, and leaves an ASCII-led title unchanged (the existing `claude-restore-*` cases also cover this through `claude-resume.sh`).
21c. `session_id_by_name_cwd` prints the id for exactly one match, and nothing for zero matches, two matches, a wrong cwd or an id that is not 8 lowercase hex.

`reply_text_check` (unit):
22. `ok` for `hello`, `mail a@b.c`, `fix it; then test` and accented text.
23. `empty` for `''` and spaces only.
24. `refused` for each of these:
    - ESC, tab, newline, DEL and U+0085;
    - a first non-space character from `/ ! # ? & @`;
    - an `@` at the start of a later word;
    - a last non-space character of `\` or `;`.

Lister (sandbox):
25. Every row has exactly 3 tab fields. Field 3 equals `state.tsv` field 2 for the same pane. The row order is unchanged.

`actions.sh` (sandbox). Every case asserts exactly one `display-message -c CLIENT -l …` and empty stderr.
26. Approve on a permission screen with a matching fingerprint: exactly one `send-keys -t %1 -l 1`, no Enter. The line names the project. The `ps` stub is never called.
26a. Round trip (critic finding N4): the same stub capture is given to the real `list-agents.sh` and to `actions.sh approve`. The lister's field 3 for that pane is passed as the fingerprint. Exactly one `send-keys -t %1 -l 1` is recorded.
27. Approve with a mismatched fingerprint: no send-keys, "changed since the last refresh".
28. Approve on a question screen: no send-keys, "only permission prompts".
29. Approve on an idle prompt: no send-keys, "no pending permission prompt".
29a. Approve and reply with process lines that would defeat kill's check (`claude agents`, or no attach line): `ps` is never called, and approve still sends when the screen and fingerprint match (owner decision B1).
30. Any verb where the pane is gone (empty facts) or the ref is malformed (`abc`, `%1;x`): no send-keys and no claude call, "that pane is gone".
31. Any verb on foreground `pi`: nothing sent, "Claude Code only".
32. Any verb with `pane_in_mode` = 1: nothing sent, "copy mode".
33. Any verb with `pane_synchronized` = 1: nothing sent, "synchronized".
34. Kill whose process lines hold `/…/claude agents` and no exact attach line, with a pane title such as `2 awaiting input · claude agents`: no prompt, no `claude stop`, "cannot tell which Claude session". The pane is refused, not matched, even when the title is also a listed session name.
34a. Kill with no attach line, a pane title `<glyph> my-session` that is unique in its folder and matches exactly one session of that name and folder: the prompt shows the name and project, and `claude stop` is called once with that session's id.
34b. Kill with no attach line where another pane in the same folder has the same title: refused, no prompt, no stop.
34c. Kill with no attach line where two sessions share the name and folder: refused, no prompt, no stop.
34d. Kill with no attach line where the title matches no session, or the title is empty: refused, no prompt, no stop.
34e. Kill with an exact attach line and an ambiguous title: the attach line wins and the kill proceeds.
35. Reply with stdin `hello`, a prompt screen and matching fingerprints: `send-keys -t %1 -l -- hello`, then `send-keys -t %1 Enter`, in that order, once each. Outcome "reply submitted to <project>".
35a. Reply where the text send succeeds and the Enter send fails (N6): exactly one outcome line, saying the text reached the pane but Enter was not sent and the text may remain in its input. No further send-keys call.
35b. Reply where the text send itself fails: "could not send keys", and no Enter call.
36. Reply on a working screen, or with the fingerprint mismatched at open: refused before any prompt is printed, nothing sent.
37. Reply on a permission screen: refused before any prompt, the message names `M-a`.
38. Reply with an empty line: "nothing sent". With EOF: "cancelled".
39. Reply where the capture changes between open and confirm (this is the identity proof when the session was switched): nothing sent, "changed since the last refresh".
41. Reply text `/clear` or `done;`: nothing sent, one refusal line.
42. Kill with `y`:
    - the prompt shows the session's name from the stub session list and the project;
    - "stopping…" is printed;
    - exactly one `claude stop <id>` call;
    - outcome "stopped".
43. Kill with an empty answer, `n` or EOF: no `claude stop`, "kill cancelled".
44. Kill where the resolved id changes after the answer (attach line changes, or the fallback no longer matches): no `claude stop`.
45. Kill where `claude stop` fails: "failed: could not stop".
46. Kill with `claude` absent from PATH: "the claude command was not found", no prompt.
47. Kill where the id is absent from the session list: refused, no prompt, no stop.
48. Kill where the session name holds an escape byte: the prompt shows it sanitised.

Manual (quickstart.md):
49. L6: the alt keys reach fzf, and every existing key behaves as before (SC-007).
50. L5: the outcome line is visible while the popup is open.
51. L9: the keys stay disabled after a reload-caused move until the user moves the cursor, and user moves enable them at once. Reorder step: another agent's state change reorders the rows while the selected pane stays focused. Record whether `focus` fires. Expected: the keys stay enabled. Fallback if focus fires: compare the focused `pane_ref` with the last one seen, so only a `pane_ref` change counts as a move.
52. L7: Ctrl-C cancels inside the real `--tmux` popup.
53. L8: prompt suggestions (blocks US1).
54. Approve on live Fetch, Write and Bash (L3) dialogs; no always-allow rule is created.
55. Reply happy path, cancel and refusals; a session switch between open and confirm is refused.
56. Kill leaves the session resumable, and every pane attached to it shows it stopped. Kill refused in the agent view; the title fallback works on a unique title.
57. L10: narrow-pane wrap and real roster lines; L11: id rewrite (re-run per Claude upgrade).
58. Uninstall leaves nothing behind (SC-009).
