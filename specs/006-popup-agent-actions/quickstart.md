# Quickstart: Popup Actions for Agents

How to check feature 006 by hand and by test.

Run every live gate through `tmux run-shell '…'` (or from a popup), so it runs with the tmux server's environment (PATH, `TMUX`), the same environment the popup's actions get. Record each result in tasks.md.

## Prerequisites

- tmux 3.7b, fzf 0.74.2 and Claude Code 2.1.337 with vim editor mode on.
- Run `tmux run-shell 'command -v claude jq timeout ps fzf'`. All five must resolve (`ps` is used by kill only).
- At least two Claude panes started the normal way. Confirm with `tmux run-shell 'ps -o args= --ppid <pane_pid>'`, which should print `claude attach <id>`. Kill needs this line, or a pane title that matches exactly one session in its folder.
- One pi or opencode pane.
- A scratch folder for test sessions, so approving a Write prompt is harmless.

## Install / reload

`tmux source-file` the plugin's `tmuxai.tmux`. No option needs setting.

## Run the tests

`bash tests/run.sh`. The expectation:
- every pre-existing case passes unedited;
- the new `claude_screen_kind`, `claude_attach_id` and `reply_text_check` cases pass;
- the new lister case passes;
- the new `actions.sh` sandbox cases pass, including the round trip that feeds one capture to the real lister and to approve and expects one send;
- the `reply-check` cases, the `reply-mode` cases and `popup-reply-bindings` pass, and the existing `actions-reply-*` cases pass unedited;
- the existing `claude-restore-*` cases still pass after their matching logic moved into `lib.sh`.

## Live gates

- **L6, keys.** Open the popup.
  - `alt-a` on an idle Claude entry shows a refusal line.
  - `alt-r` turns the query line into `Reply to <project>> `, with the list and preview still visible; typing there does not filter.
  - `alt-x` shows the kill question; answer Enter to cancel.
  - tab, btab, ctrl-g, f2, ctrl-/, enter and esc behave as before outside reply mode (SC-007).
- **L5, outcome line.** Press `alt-a` on an idle Claude entry. "tmuxai: refused: <project> has no pending permission prompt" shows on the status line while the popup stays open. The list keeps refreshing and the arrow keys still move.
- **L9, guard.**
  1. Select a scratch pane's row.
  2. From another terminal, run `tmux run-shell 'tmux kill-pane -t <that pane>'`. The cursor lands on another row.
  3. Immediately press `alt-a`: nothing happens and no line appears.
  4. Wait several seconds and press `alt-a` again: still nothing, because the user has not moved the cursor.
  5. Move with tab and press `alt-a` at once: a refusal or approval line appears without waiting.
  6. **Reorder step.** With the cursor on a scratch pane, make another agent's state change so that the rows reorder while the scratch pane stays focused (for example let another working agent finish). Press `alt-a`. Record whether the keys still work. Expected: they do, because the focused pane did not change. If they do not, `focus` fired for the reorder: record that, and switch the guard to the `pane_ref` comparison described in research R13.

  Record in tasks.md whether `focus` fired in step 6. To learn the action name if the guard fails, temporarily bind `focus:transform-header:echo $FZF_ACTION` in a scratch fzf run with the same `every(1)` reload.
- **L7, cancel.** Press `alt-r`, type text, then press Ctrl-C: the query line returns to the filter it had before `alt-r`, the popup stays open, the same row stays selected, and one "reply cancelled, nothing sent" line shows. Then open the kill question and press Ctrl-C: the list stays, with one "kill cancelled" line.
  - In reply mode, Esc behaves like Ctrl-C.
  - Ctrl-Q cancels the reply with one line and closes the popup.
  - Ctrl-D on an empty reply does not close the popup.
  - Double-click in reply mode does nothing: the cursor does not jump, and nothing is sent.
  - Outside reply mode, Esc, Ctrl-C, Ctrl-Q, Ctrl-D on an empty query and double-click behave as before (Ctrl-D closes the popup, double-click jumps).
- **L8, prompt suggestions (blocks US1).** Finish ten turns in a scratch session and capture its pane after each, with `tmux run-shell 'tmux capture-pane -p -t <pane>'`. Record whether any suggested prompt text appears in the empty input. If it does, stop and ask the owner before building reply.
- **L3, Bash dialog.** Ask a scratch session to run a command that needs permission and is not auto-allowed by hooks. Save the capture as a fixture. Confirm `claude_screen_kind` gives `permission` and that the fingerprint is unchanged 2 s later.
- **L4, vim NORMAL.** At an idle prompt press Esc once, capture, and record any marker. Press `i` afterwards.
- **L10, narrow wrap and roster.** In a ~50-column scratch pane, trigger a Fetch or Write permission dialog and capture it. With 5 or more subagents running, capture a dialog again to see the real roster lines. Replace the reconstructed wrap and roster fixtures if the shapes differ. Re-run the suite.
- **L11, after each Claude upgrade.** Re-run `~/.claude/jobs/28b36125/tmp/ev/a.sh` or an equivalent probe on a throwaway `tmux -L` server. Confirm that the attach client's command line stops being `claude attach <id>` once the client navigates to the agent view and opens another session. This protects kill only.

## Verify each user story by hand

### Story 1 — reply (after L8)
1. Have a scratch session end its turn with a prose question. Select it and press `alt-r`: the query line reads `Reply to <project>> `, and the list and preview stay visible. Type a line and press Enter. The line is submitted in that pane, the status line says "reply submitted to <project>", and the filter returns to what it was before `alt-r`.
2. `alt-r`, then Enter on an empty line: nothing is sent, and the status line says "nothing sent (empty reply)".
3. `alt-r`, type text, then Ctrl-C: nothing is sent, the status line says "reply cancelled, nothing sent", the filter returns, and the same row is still selected.
4. While the session is working (spinner visible), `alt-r` is refused before any prompt.
5. With a permission dialog open, `alt-r` is refused and the line names M-a. With a question dialog open, it is refused and points to jumping.
6. Press `alt-r` on an idle entry. From another terminal, type one character into that pane, then confirm the reply: "changed since the last refresh", nothing sent. Remove the character afterwards.
7. Replies `/clear` and `done;` are refused, nothing sent.
8. Type a reply and, before confirming, open the same pane's Claude on another session in that pane (Left to the agent view, open another session). Confirm: "changed since the last refresh", nothing sent. The screen differs, which is the identity proof.

**Known limits of reply mode (risks to check, not bugs).**
- A multi-line paste: the first newline acts as Enter, so the first line is sent if it passes every check, and the filter is restored. The rest of the paste lands in the filter, and a further newline in normal mode acts as Enter and jumps to the first match, as it does today. Paste one line only.
- Alt+A, Alt+X and the preview follow the cursor while a reply is open. Only the reply's target is locked, so moving the cursor does not change where the reply goes.
- Two panes in the same folder show the same `Reply to <project>> ` label. The reply still goes to the pane that was selected at `alt-r`, so check the row before typing.

### Story 2 — approve
1. Trigger a Fetch dialog, then a Write dialog in a scratch session. Each time press `alt-a`. The agent proceeds, the same prompt appears again next time (no always-allow rule), and the line says "approved once in <project>".
2. With an AskUserQuestion dialog open, `alt-a` sends nothing and says only permission prompts can be approved.
3. On a working entry and on a done entry, `alt-a` sends nothing and says there is no pending permission prompt.
4. Put the pane in copy mode (prefix `[`) while its dialog is open, then press `alt-a`: refused with "copy mode", nothing sent. Turn on `synchronize-panes` for its window and press `alt-a`: refused with "synchronized". Turn it off afterwards.

### Story 3 — kill
1. On a working scratch session, press `alt-x`. The question shows the session's name and the project. Answer Enter: "kill cancelled" and the agent keeps working. Answer `n`: same result.
2. Press `alt-x`, answer `y`. "stopping…" appears and the line says `stopped "<name>" in <project>; resume with: claude attach <id>`. The pane shows "Session <id> has exited…" and its shell. Every other pane attached to the same session shows the same.
3. `claude attach <id>` reopens the conversation (SC-008).
4. Fallback: in a pane whose process line is not exactly `claude attach <id>` but whose title is the session's name and unique in its folder, `alt-x` shows the same question and stops that session. Give two panes in one folder the same title: `alt-x` is refused with "cannot tell which Claude session".

### Claude-only and identity
- On a pi or opencode entry, each key sends nothing and says actions are for Claude Code only (SC-006).
- In a Claude pane, press Left to reach the agent view, and also after opening another session from it: `alt-x` is refused with "cannot tell which Claude session", even though the title may look like a session name. `alt-a` and `alt-r` are refused because the screen is not a permission dialog or an empty prompt.
- Pane gone: open the kill question, close that pane from another terminal, then answer `y`. Expect "that pane is gone", with nothing stopped.

## Verify the non-negotiables

- **SC-003.** Watch every other agent pane during all stories; none receives a keystroke. The sandbox cases prove that the refusal branches send nothing.
- **SC-004.** Story 3 step 1, L7 and the sandbox cases.
- **SC-005.** Each action that starts above produces exactly one status-line message and no raw error text. A key pressed while the guard is active (L9) produces none.
- **SC-009.** Before loading the plugin, save `tmux list-keys`, `tmux show-options -g` and `tmux show-options -p -t <a claude pane>`. Load it, use each action once, run `tmux run-shell <plugin_dir>/uninstall.tmux` and compare: the outputs are identical. No `actions.sh` process remains.

## Report

State which checks were automated (the suite) and which were manual (the gates and the steps above), as Constitution IV requires.

## What is deliberately not here

- restart (deferred, research R8);
- actions on pi or opencode;
- always-allow;
- answering question dialogs;
- multi-line replies;
- bulk actions;
- any change to state detection.

