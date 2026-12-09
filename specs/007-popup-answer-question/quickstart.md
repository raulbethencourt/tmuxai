# Quickstart: Answer Claude Questions from the Popup

How to check feature 007 by hand and by test.

Run live checks through `tmux run-shell '…'` or from the popup, so they see the tmux server's environment, as in spec 006. Record each result in tasks.md.

## Prerequisites

- Spec 006 committed, including its focus-guard fix (spec Assumptions).
- tmux 3.7b, fzf 0.74.2, Claude Code 2.1.339.
- A scratch folder for test sessions. Throwaway tmux servers always start with `tmux -f /dev/null -L <name>`, never with the user's config (findings "Incident note": tmux-continuum restored real sessions into a throwaway server).
- **Who runs what.** Every check on the owner's own tmux server or real Claude sessions (L0, and the popup checks L1 to L7 and L9) is done by the user, by hand. Automated agents never touch that server or its Claude panes; they may only use throwaway servers as above. L8 runs on a throwaway server only, so an agent may run it there.
- Captures for fixtures or for the parser are taken with plain `tmux capture-pane -p -t <pane>`, the production form. Never `-J`, which keeps trailing spaces and joins wrapped lines.
- To raise a question on demand, ask the scratch session: `Use your AskUserQuestion tool to ask one single-select question "Which color?" with header Color and exactly 2 options: Red and Blue (each with a short description). Do nothing else.` Change the wording for 4 options, `multiSelect true`, or two questions in one call.

## Install / reload

`tmux source-file` the plugin's `tmuxai.tmux`. No option needs setting.

## Run the tests

`bash tests/run.sh`. The expectation:
- every pre-existing case passes unedited (SC-006, FR-014);
- the new `claude_question_options` cases pass on the live layout L fixtures (trailing spaces stripped) and on every reconstruction, including the cursor on the free-text row, the two L8 captures, a focused roster row and an option-shaped line in the question;
- the `claude_screen_kind` pin case passes (`question` for single-pick L, `other` for multi-pick and tabbed L);
- the new `actions.sh answer` sandbox cases pass, including the round trip and the Ctrl-C case;
- the popup source case finds the `alt-q` bind and the legend entry.

## Live checks (research.md "Live checks")

- **L0, layout gate (user only, before any code).** On your own tmux server, start a fresh Claude test session in the scratch folder for this check; do not use a working session. Raise one single-select question (the prompt under Prerequisites) in each launch kind you use: a plain foreground `claude`; a `claude --bg` session opened with `claude attach`; a job started from the agent view. The `☐`-chip fixture came from a job session, so do not skip that one. Capture the pane where each question shows with `tmux capture-pane -p -t <pane> > /tmp/l0-<kind>.txt`. Check each by eye: an `Ask · <header>` line under a rule, numbered options, `Type something else` as the last numbered row, no "Chat about this", footer `↑/↓ to navigate · Enter to select · Esc to cancel`. Answer each question in the pane afterwards. If any shows `☐ <header>` and "Chat about this" instead, stop: the plan is revisited before any code. Once `claude_question_options` exists, run each capture through it: each must print `single`, or step 4 of the implementation order does not start. The captures stay out of the repo unless you vet them for private content.

- **L1, key.** Open the popup and press `alt-?`: the legend shows `M-q answer`. Press `alt-q` on an idle Claude row: "has no question to answer". tab, btab, ctrl-g, f2, ctrl-/, enter, esc and the 006 keys behave as before.
- **L2, happy path.**
  1. Raise the 2-option question. Select its row, press `alt-q`. The popup shows the question and `1. Red`, `2. Blue`, and no "Type something else". Type `2`, Enter. Claude reports Blue, the line says `sent option 2 "Blue" to <project>`, the popup stays open, and the row leaves waiting on the next refresh.
  2. Raise the 4-option question with one option marked `(Recommended)`. In the pane, press Down once so the cursor sits on option 2. In the popup pick `4`. Claude reports option 4. The recommended label shows `(Recommended)` and nothing is preselected: Enter alone cancels.
  3. Hold time, no subagents. Raise the 2-option question in a session with no background subagents. `alt-q`, then wait about 30 s before typing `1`, Enter. Record whether it sent or refused "changed since the last refresh". A refusal is safe; repeated refusals with nothing visibly changing mean the fingerprint is unstable on a question (compare 006-L3, still open) and US1 is reopened.
- **L3, Ctrl-C.** `alt-q`, then Ctrl-C at the prompt. One "answer cancelled, nothing sent" line, the same row selected, the question still open in the pane.
- **L4, changed screen.** `alt-q` on a question. Before confirming, answer it in the pane from another client, then type `1`, Enter in the popup: "changed since the last refresh", nothing reaches the chat input. Repeat, this time letting the agent ask again with other options before confirming: same result.
- **L5, refusals.** Raise a multi-pick question, then a two-question call, then a permission dialog. `alt-q` on each: "allows several picks", "has several parts", "has a permission prompt open … use M-a". On a working row: "has no question to answer". Then open Claude's agent view (`claude agents`) with a session waiting on a question, capture it with plain `capture-pane -p`, and press `alt-q` on that row: "has no question to answer" or "could not read … without doubt". If it would proceed to the picker instead, cancel, and the parser is fixed before shipping. Keep the capture as a fixture if it holds nothing private. Watch the pane each time: nothing arrives.
- **L6, guard.** Repeat 006-L9 steps 1 to 5 with `alt-q`: inert after a reload moved the selection, live again after the user moves.
- **L7, older layout.** Only if a `☐ <header>` question with "Chat about this" is seen again: capture it, confirm `alt-q` refuses it as unreadable, and in a scratch session test whether its digit submits at once. Report before extending the parser.
- **L8, free-text focus (gate before the parser; throwaway server only).** An agent may run this, but only on a throwaway `tmux -f /dev/null -L <name>` server, never on your own server or its Claude panes. In a scratch session there, raise the 4-option question. Press Down until the cursor is on option 4 and capture with plain `capture-pane -p` (last-option capture). Press Down once more, so "Type something else" has focus, and capture again (free-text-focus capture). Press Esc; no digit is sent. If the second capture shows `❯` on the `Type something else` row, research R3 rule 3 stands. If the `❯` stays on option 4, compare the two captures with `cmp` and apply the matching branch of R3 rule 6 (identical captures: the cursor on the last option is refused). Copy both captures into `tests/fixtures/` (trailing spaces stripped, research R8); the free-text-focus one must give `unreadable`.
- **L9, roster and narrow pane.** With 5 or more background subagents running, raise a question and capture. In a ~60-column pane, raise a question with a long question and long labels and capture. `alt-q` parses each or refuses as unreadable. Replace the reconstructed fixtures if the shapes differ, then re-run the suite. With the subagents still running, `alt-q` on the question and confirm: it is refused with "changed since the last refresh" (at the keypress or at the confirm), and nothing arrives in the pane. Answering while subagents run is a stated limit of this slice (owner's decision); the 006 fingerprint is not reworked.

## Verify each user story by hand

### Story 1 — pick one option
1. L2 steps 1 and 2.
2. `alt-q`, then Enter on an empty line: "answer cancelled, nothing sent"; the question stays open.
3. `alt-q`, type `3` on the 2-option question (the free-text number): refused, nothing sent.
4. L4.

### Story 2 — clear refusals
1. L5.
2. On a pi or opencode row: "actions are for Claude Code only".
3. With the pane in copy mode, or with `synchronize-panes` on: refused with the 006 lines.

## Verify the non-negotiables

- **SC-003.** Watch every other agent pane during the checks; none receives a key. The sandbox cases prove the refusal branches send nothing. A change in the tens of milliseconds between the confirm-time capture and the send is not covered (accepted residual race, research R5).
- **SC-004.** L2, plus the sandbox case that confirms every option position of the 4-option capture.
- **SC-005.** L5, plus the sandbox refusal cases.
- **SC-006.** L1 and the unedited existing suite.
- **FR-015.** As 006 SC-009: save `tmux list-keys` and `tmux show-options -g`, load the plugin, answer once, run `uninstall.tmux`, compare. No `actions.sh` process remains.

## Report

State which checks were automated (the suite) and which were manual (L0 to L9 and the story steps), as Constitution IV requires.

## What is deliberately not here

- the `☐`-chip layout (refused until L7);
- tabbed and multi-pick questions;
- the free-text option and "Chat about this", and any question whose pane cursor sits on the free-text row;
- protection against a change in the tens of milliseconds between the last capture and the send (tmux has no atomic check-and-send);
- questions in Claude's agent list view;
- answering while background subagents run (refused as "the screen changed"; owner's decision);
- any change to state detection, reply, approve or kill.
