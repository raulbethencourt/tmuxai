# Implementation Plan: Answer Claude Questions from the Popup

**Branch**: none — spec directory `specs/007-popup-answer-question` | **Date**: 2026-12-08 | **Spec**: [spec.md](./spec.md)

**Input**: the feature specification of 2026-12-08 and the live captures in `captures/` (Claude Code 2.1.339, summarised in `captures/findings.md`). The code base is spec 006 as it stands, uncommitted, with its focus-guard fix in progress.

**Revision**: 2026-12-08, after the critic's BLOCK. The pane's cursor must be on an option row (a cursor on the free-text row is refused); a residual send race is recorded as an accepted risk; a gating live check L0 comes before any code; the fingerprint hold time is measured in L2 and L9; routing reads `claude_screen_kind` for permission dialogs only; the success line says "sent option N"; fixtures match production capture. Details in research.md (revision note at its top).

**Second revision**: 2026-12-08, after the critic's second review (REVISE, no blockers) and the owner's decisions. Live check L8 now gates the parser, and its captures become fixtures; a `❯ ` focus marker on a subagent roster row is refused; answering while subagents run is refused as a stated limit (owner's decision (a)); L0 uses a fresh test session in each launch kind; the race gap and the `Enter to confirm` footer are worded precisely. The spec amendments below are approved.

## Summary

One new fzf binding in the existing popup, `alt-q`, answers a waiting single-pick Claude question:

- It runs `scripts/actions.sh answer {1} {3} <client>` behind the same focus-guard check as the 006 keys.
- `actions.sh` runs the 006 `common_checks`. It captures the pane once and requires its fingerprint to equal the row's. It refuses a permission dialog (the unchanged `claude_screen_kind`), and otherwise routes on one new pure function, `claude_question_options`, which reads the question and its numbered options from the live layout and refuses on any doubt, including the pane's cursor not being on an option row.
- The popup terminal shows the question and the real options, numbered as on screen, and reads one line. The user types the option's number and Enter. Enter alone, EOF or Ctrl-C cancels. Nothing is preselected.
- The pane facts, fingerprint and classification are checked again. Then `send-keys -l <digit>` is sent, with no Enter: on the live layout, with the cursor on an option row, the digit selects and submits that option by absolute number. The line reads `sent option N "<label>" to <project>`.
- tmux has no atomic check-and-send: a change in the tens of milliseconds between the last capture and the send is not detectable. Nothing else runs in that gap. This is an accepted risk (research R5).
- While background subagents run, their roster timers change the screen, so answering is refused as "the screen changed". This is a stated limit of this slice (owner's decision (a), research R6).
- Tabbed questions, multi-pick questions, permission dialogs, screens with no question and any layout that is not read without doubt are refused with one line.

Every run ends with one `tmuxai: …` line, as in 006. State detection, reply, approve and kill do not change.

## Technical Context

**Language/Version**: bash 5, as in the rest of the plugin.

**Primary Dependencies**: tmux 3.7b and fzf 0.74.2, both already required. No new tool. No `ps`, `jq` or `claude` call on this path.

**Storage**: nothing new. The fingerprint already travels in fzf row field 3 (spec 006).

**Testing**: `tests/run.sh`, in three layers, as in 006:
- pure `lib.sh` cases over live captures copied into `tests/fixtures/` and over marked inline reconstructions;
- sandbox cases that run `scripts/actions.sh answer` against the stubs of `tests/fixtures/actions-sandbox.sh` (unchanged), plus one source case on `popup.sh`;
- manual live checks L0 to L9, stated in quickstart.md (Constitution IV). L0 gates all implementation and L8 gates the parser. Checks on the owner's own tmux server are done by the user only; agents use throwaway servers only.

**Target Platform**: Linux, tmux plugin loaded from `tmuxai.tmux`. The popup runs under `run-shell -b`; live checks go through `tmux run-shell`.

**Project Type**: tmux plugin (shell scripts plus fzf).

**Performance Goals**: the pick reaches the agent within 2 s of the confirm (SC-002). The path is two captures, two pane-fact reads, two awk runs and one `send-keys`.

**Constraints**:
- No key binding outside fzf. Existing popup keys are unchanged (SC-006).
- One digit 1..count is the only key ever sent, and only while the pane's cursor is on an option row. Never Enter, never an arrow, never the free-text row's number.
- `claude_screen_kind` is unchanged (FR-014).
- One readable line per outcome. No raw error text.

**Scale/Scope**: one user, a few to ~20 agent panes, questions of 2 to at most 8 options.

## Constitution Check (gate, before Phase 0)

| Principle | Verdict | Notes |
|---|---|---|
| I. Simplicity First | PASS | One pure function, one verb in the existing script, one bind, one legend entry. No new file under `scripts/`, no option, no state. The picker is a plain `read` prompt, not a nested fzf. One layout is answered, not two. |
| II. Fast Iteration | PASS | Two small commits: the parser with its cases, then the verb, bind and legend with theirs. Each reloads into a live popup. |
| III. tmux-Native, Dependency-Minimal | PASS | `capture-pane`, `display-message`, `send-keys` and fzf's `execute`. No new dependency. |
| IV. Verify in a Real Session | PASS by design | Every parse rule and every refuse/send branch has an automated case. Live behaviour is listed as L0 to L9 and reported as manual; L0 confirms the layout in a fresh test session of each launch kind before any code; L8 settles the free-text focus shape before the parser. |
| V. Reversible, Single-User | PASS | The bind dies with the popup. No tmux binding, option, hook or file is added (FR-015). |
| Constraint: errors as one line through tmux messaging | PASS | The 006 `outcome` helper. |
| Constraint: secrets | N/A | None handled. The copied fixtures hold a scratch path and test prompts only. |

## Design at a glance

| Step | When | What | Refusal |
|---|---|---|---|
| guard | `alt-q` | `focus-guard.sh check {1}` (006 R13) | none: the key does nothing |
| common checks | keypress | pane shape, facts, project (006) | gone, not Claude, copy mode, synchronized |
| `answer_screen_check` | keypress | capture once; fingerprint equals `{3}`; `permission` kind refused, else route by `claude_question_options` (research R4) | changed; permission (points to M-a); no question; several parts; several picks; could not read (incl. cursor not on an option row, focus marker on a roster row) |
| picker | after the checks | print question and options 1..N; `read_answer` one line | cancelled (empty, EOF, Ctrl-C); bad number |
| common checks | after Enter | as above | as above |
| `answer_screen_check` | after Enter | as above; the number must be in this read's list | as above |
| send | last | `send-keys -t PANE -l N`, then `sent option N "<label>" to <project>` | failed: could not send keys |

Key: `alt-q`, legend `M-q answer` (research R1, R7). Between the confirm-time capture and the send there is no tmux-level atomicity; the residual race is accepted (research R5). Nothing else runs between the last check and the send.

## Spec amendments (approved by the owner on 2026-12-08; applied to spec.md separately)

- **Assumptions, layouts.** The answerable layout is the one captured live on 2.1.339 (layout L: `Ask · <header>`, numbered options, `Type something else` as the last numbered row, no "Chat about this", footer `↑/↓ to navigate · Enter to select · Esc to cancel`), on foreground and attached background sessions alike. The `☐`-chip layout of the repo fixtures is refused as "could not read" until live check L7 proves its key behaviour (research R3, R5). FR-005's "Chat about this" clause then holds trivially.
- **Assumptions, delivery.** Decided: one literal digit, the option's number, no Enter (research R5, findings Q3).
- **Assumptions, tabbed detection.** On layout L a tabbed screen is recognised by its `←/→ to switch` footer; the older `Tab/Arrow keys to navigate` footer is still recognised.
- **FR-001.** The key is `alt-q`.
- **FR-006.** "Choose and confirm" is typing the option's number and pressing Enter; Enter alone cancels.
- **Assumptions, layout confirmed in fresh test sessions.** Layout L was captured only on throwaway servers. Live check L0, done by the user on his own server in a fresh test session (not a working one) before implementation, confirms it in each launch kind he uses: plain foreground, `claude attach` of a `--bg` session, and a job started from the agent view (the `☐`-chip fixture came from a job session). A `☐`-chip result in any of them reopens the plan.
- **Edge Cases, focus on the free-text row.** When "Type something else" has focus in the pane (the cursor on that row, or however gate L8 shows that focus), the question is refused as "could not read without doubt": a digit there could become free text (research R3 rules 3 and 6).
- **Edge Cases, focus on the subagent roster.** When the `❯ ` focus marker sits on a subagent roster row below the dialog, the question is refused as "could not read without doubt": a digit's target is then unknown (research R3 rule 1).
- **Edge Cases, option-shaped question text.** A question whose text contains a line shaped like an option row is refused as "could not read without doubt".
- **FR-009 and SC-003, residual race.** The last check and the send are two tmux commands, and tmux has no atomic check-and-send. A change in the tens of milliseconds between the confirm-time capture and the send (the fingerprint pipeline and the awk runs; nothing else runs there), for example the question closing and a permission dialog opening, cannot be detected. SC-003's "zero keystrokes reach … a pane whose screen changed" holds for every change before that last capture. Accepted risk (research R5).
- **FR-011 and acceptance scenario 1.2.** The success outcome is "sent", not "answered": `sent option N "<label>" to <project>`. It proves the digit was sent to a matching screen, not that Claude took it.
- **FR-014, note.** Reply's question refusal ("jump to it to answer") and approve's stay unchanged, so they do not mention the answer key. That is what FR-014 asks for.
- **SC-001.** Corrected count: the prefix and the popup key (2 with the default binding), the moves to select the agent's row, the answer key, the option's number, Enter. That is 5 keystrokes plus the row moves, for any option.
- **Assumptions and Out of Scope, subagents running (owner's decision (a)).** The picker may stay open for seconds. Any change on the screen meanwhile refuses the answer as "the screen changed", and it must be repeated. While background subagents run, their roster timers change the screen, so answering is refused this way: a stated limit of this slice. Spec 006's fingerprint is not reworked. Live check L9 confirms the refusal wording and that nothing is sent; L2 measures a hold without subagents (depends on 006-L3).
- **Out of Scope, agent view.** In Claude's agent view (`claude agents`) the answer key refuses (no question, or could not read); live check L5 confirms.

## Constitution Check (re-check, after Phase 1 design)

| Principle | Verdict | Notes |
|---|---|---|
| I | PASS | Rejected heavier options: a nested fzf picker; a y/N step after the pick; extending `claude_screen_kind` with new kinds; requiring `question` and `single` together (redundant); parsing the `☐`-chip layout without live evidence; shortening labels to the terminal width; any machinery against the residual send race, which tmux cannot close. |
| II | PASS | Parser first, then the action. |
| III | PASS | No addition. |
| IV | PASS | Every refusal reason, every option position of the 4-option capture, the free-text focus shape (L8's captures), a focused roster row and the Ctrl-C path have a case. Live-only behaviour has a named check; L0 gates the code and L8 the parser. |
| V | PASS | Nothing outlives the popup. |

## Project Structure

### Documentation (this feature)

```text
specs/007-popup-answer-question/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── interfaces.md
├── captures/            # live evidence, findings.md
├── checklists/requirements.md
└── tasks.md             # next phase, not created here
```

### Source Code (repository root)

```text
scripts/
├── actions.sh           # + verb `answer`, answer_screen_check, answer(); 006 verbs untouched
├── lib.sh               # + claude_question_options (pure); claude_screen_kind unchanged
├── popup.sh             # + alt-q execute bind behind the guard check, + "M-q answer" in --header
├── focus-guard.sh       # unchanged (fix in progress under 006)
├── list-agents.sh       # unchanged
└── preview.sh           # unchanged
tests/
├── cases/               # + new cases only; no existing case edited
└── fixtures/            # + eight live copies and the two L8 captures (claude-ask-*-2.1.339.txt, trailing spaces stripped); actions-sandbox.sh unchanged
README.md                # Actions section: + alt-q line; approve's "answer those in the pane" points to alt-q
tmuxai.tmux, uninstall.tmux   # unchanged
```

**Structure Decision**: no new file under `scripts/`. The parser sits next to `claude_screen_kind` in `lib.sh`, and the verb sits next to the 006 verbs in `actions.sh`, reusing `common_checks`, `read_answer`, `outcome` and `pane_fingerprint`.

### Implementation order

1. **Precondition**: spec 006 is committed with its focus-guard fix (spec Assumptions). 007 work starts after that, so its diff does not mix with 006's.
2. **Gates, before the parser.**
   - **L0, by the user**: in a fresh test session on his own server, one question in each launch kind he uses, captured and checked by eye for layout L. A `☐`-chip result stops here and the plan is revisited.
   - **L8, on a throwaway `tmux -f /dev/null -L <name>` server only**: an agent may run it there, never on the owner's tmux server or his Claude panes. It records whether focus on "Type something else" moves the `❯` onto that row. Its result fixes R3 rules 3 and 6 before step 3, and its two captures become fixtures.
3. Fixtures (the eight copies and the two L8 captures, trailing spaces stripped, research R8) and the `claude_question_options` cases, written first (RED). Then the function. Then the `claude_screen_kind` pin case. The full suite stays green. The user runs each L0 capture through the function: each `single`, or stop before step 4.
4. `actions.sh`: `answer` in the verb list, `answer_screen_check`, `answer()`. Its sandbox cases first.
5. `popup.sh`: the `alt-q` bind and the legend entry, with the source case. Live checks L1 to L6, including the 30 s hold of L2 and the agent-view capture of L5.
6. README: one `alt-q` bullet in "Actions", and approve's "answer those in the pane" now says "use `alt-q`".
7. L7 and L9 as the chance arises (L9 confirms the refusal while subagents run); replace reconstructed fixtures if live shapes differ.

## Complexity Tracking

No violations. One small, deliberate repetition: `claude_question_options` matches the same rule and roster line shapes that `claude_screen_kind` matches, inside its own awk, because sharing them would mean editing `claude_screen_kind` (FR-014).

## Testable Behaviors

Types: **unit** is a pure `lib.sh` case. **sandbox** runs `actions.sh answer` against the stub tmux of `actions-sandbox.sh` and asserts the recorded calls, stdout and the outcome line. **source** greps `popup.sh`. **manual** is a live check, reported as manual.

`claude_question_options` (unit):
1. Live 2-option capture gives `single`, question `Which color?`, then `1 Red` and `2 Blue`. No "Type something else" line.
2. Live 4-option capture gives `single` with `1 Apple (Recommended)`, `2 Banana`, `3 Cherry`, `4 Date`.
3. The same question with the pane's cursor on option 2 gives the same output as 2.
4. Live attached-background capture (footer is the last line, no rule below it) gives the same output as 1.
5. Live multi-pick captures, cursor on an option and cursor on Submit, each give `multi`.
6. Live tabbed capture gives `tabs`. The existing `claude-dialog-multiquestion.txt` gives `tabs`.
7. The answered capture, the idle prompt, the working prompt, a permission dialog and empty input each give `none`.
8. The older fixtures `claude-question-dialog.txt` and `claude-question-dialog-2.1.339.txt`, and `claude-dialog-tasklist.txt`, each give `unreadable`.
9. Reconstructions from the 4-option capture, each `unreadable`:
   - option numbers 1, 3, 4, 5 (gap);
   - 1, 1, 3, 4 (repeat);
   - an empty label (`    2.`);
   - no `Ask · ` header;
   - the header without a rule directly above it;
   - a blank line between two options;
   - an unknown line between options (for example `    ↓ 2 more`);
   - two rows with `❯ `, and no row with `❯ `;
   - the cursor on the free-text row: `  ❯ 5. Type something else`, with option 1 as `    1. Apple (Recommended)` (research R3 rule 3). L8's free-text-focus capture, a live fixture, also gives `unreadable`; if L8 shows the cursor staying on the last option, so does its last-option capture (R3 rule 6);
   - the last numbered row changed to `Type something.` or to typed text;
   - checkbox rows (`1. [ ] …`, `5. [ ] Type something else`) under the single-pick footer;
   - an option-shaped line inside the question text: `    1. Use Redis` between `  Which fruit?` and option 1;
   - from the 2-option capture: case 10's roster rows after the footer, with the main row `❯ ● main` instead of `  ● main` (the focus marker on a roster row, the shape `tests/cases/claude-subagents-working-roster-variants.sh` pins; research R3 rule 1).
10. Reconstructions from the 2-option capture, each `single`: the question wrapped onto two lines (joined with one space); five roster rows after the footer, none starting with `❯ `; a task-list block after the footer.
11. A reconstructed label holding a control byte gives `single` with the label as read (cleaning is the caller's job, case 24).

`claude_screen_kind` pin (unit, FR-014 guard; answer reads only `permission`, reply and approve read the rest):
12. The single-pick L fixtures give `question`; the multi-pick and tabbed L fixtures give `other`.

`actions.sh answer` (sandbox). Every case asserts exactly one `display-message -c CLIENT -l …`, empty stderr, exit 0 and zero `ps` calls.
13. 2-option capture, matching fingerprint, stdin `2`: exactly one `send-keys -t %1 -l 2`, no Enter. Outcome `sent option 2 "Blue" to myproj`.
14. 4-option capture with the cursor on 2: for each of `1`, `2`, `3`, `4`, exactly one `send-keys -t %1 -l <n>` and `sent option <n> "<label>"` with the matching label (SC-004).
15. The picker text on stdout: the question, then `1. Red` and `2. Blue`, no `Type something else`, and the prompt ending `(empty cancels): `.
16. Stdin empty line, spaces only, or EOF: no send, `answer cancelled, nothing sent`.
17. Ctrl-C at the prompt (pattern of `actions-reply-sigint-cancel.sh`): no send, `answer cancelled, nothing sent`.
18. Stdin `3` on the 2-option capture (the free-text number), `0`, `12`, `x`, and an escape sequence: no send, `refused: that is not one of the listed option numbers; nothing sent`.
19. Seen fingerprint mismatched at the keypress: no prompt on stdout, no send, `changed since the last refresh`.
20. Capture changes after the prompt (`as_capture_then` the answered capture, and separately a reconstructed re-ask with other labels): no send, `changed since the last refresh`.
21. Facts change after the prompt (`as_facts_then` copy mode, synchronized, gone, command `zsh`): no send, the 006 line for each.
22. Refusals at the keypress, no prompt and no send:
    - permission fixture: the permission line naming `M-a`;
    - idle prompt and working prompt: `has no question to answer`;
    - multi-pick captures: `allows several picks`;
    - tabbed capture: `has several parts`;
    - older `☐`-chip fixture: `could not read … without doubt`;
    - the cursor-on-free-text reconstruction: `could not read … without doubt`.
23. Common refusals at the keypress (pi, copy mode, synchronized, gone, malformed ref `%1;x`): the 006 lines, no prompt, no send.
24. A label holding ESC or BEL: stdout and the outcome line contain no such byte.
25. `send-keys` fails (`as_sendkeys_fail 1`): `failed: could not send keys to myproj`, exactly one send attempt.
26. Round trip (pattern of `actions-approve-roundtrip.sh`): the 2-option capture through the real `list-agents.sh`; its field 3 passed to `answer` with stdin `1` gives exactly one `send-keys -t %1 -l 1`.

`popup.sh` (source):
27. `alt-q` is bound once, with `execute(` (not `execute-silent`), the guard prefix in the form popup.sh gives `alt-r`, `alt-a` and `alt-x` today (`${guard_q} check {1} && `), and `actions.sh answer {1} {3}`. The header contains `M-q answer`. No other bind uses `alt-q`.

Manual (quickstart.md; checks on the owner's server are done by the user only):
28. L0 (gating, before code): in a fresh test session, a question in each launch kind the owner uses is layout L, and later parses as `single`. L8 (gating, before the parser, throwaway server only): the free-text focus shape is captured and R3 rules 3 and 6 follow it.
29. L1: key, legend, every existing key unchanged (SC-006).
30. L2: picks reach the agent for a 2-option and a 4-option question with the pane's cursor moved; popup stays open; outcome visible; row leaves waiting; a 30 s hold without subagents, result recorded.
31. L3: Ctrl-C in the real `--tmux` popup.
32. L4: answered or re-asked in the pane while the picker is open, refused.
33. L5: every refusal reason, plus the agent view (`none` or `unreadable`), nothing reaches the pane (SC-005).
34. L6: guard holds for `alt-q`.
35. L7 and L9: older layout; roster and narrow pane; with subagents running, the answer is refused as "changed" and nothing is sent.
36. FR-015: uninstall leaves nothing behind.
