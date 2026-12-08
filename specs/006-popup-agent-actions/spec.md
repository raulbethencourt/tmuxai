# Feature Specification: Popup Actions for Agents

**Feature Branch**: none — spec directory `specs/006-popup-agent-actions` (no branch automation configured)

**Created**: 2026-12-07

**Status**: Draft, amended 2026-12-07 after plan review (owner decisions and live evidence recorded in `research.md`)

**Input**: User description: "Popup actions for the agent status popup: from the popup, act on the selected agent without leaving it. First slice covers four actions: reply to agent, quick approve, kill agent, restart agent. Spec 001 deferred writing into agent panes as the riskiest capability, so safety is a core requirement."

*Amended 2026-12-07 (owner decision):* this slice now covers three actions: reply, quick approve and kill. Restart is deferred, because live testing showed that restarting the session leaves the pane's viewer exited (see Out of Scope).

*Amended 2026-12-07 (owner decisions B1 and W2, after the critic's re-review):* approve and reply no longer identify the Claude session. Their identity proof is the whole-screen check (FR-013). Only kill identifies the session (FR-022). After an automatic selection move, the action keys stay off until the user moves the cursor (FR-023).

## Problem Statement

The popup tells the user which agents need them. Today, jumping to the chosen agent's pane is the only way to act on it.

For the most common answers, the jump costs a session switch and several keystrokes, and the user leaves the list they were working from. Those answers are:
- a question at the end of a turn;
- a permission prompt that only needs a yes;
- a session that should be stopped.

Spec 001 kept the popup purely observational and forbade sending input to any agent, because writing into an agent pane is the riskiest capability. This feature lifts that restriction for Claude Code panes only, for three named actions, and keeps every safety check in front of those writes. Gathering information stays observational.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Reply to a Claude agent that asked a question (Priority: P1)

Claude Code ends a turn by asking the user something and waits at its input prompt. The user sees the entry in the popup, opens a short reply entry on it, types a one-line answer and confirms. The answer is sent to that Claude pane and submitted, and the user never leaves the popup.

**Why this priority**: answering an agent's question is the most frequent reason to act on an entry, and this action most often removes the need to jump at all. It carries the most typed input, so it is the first slice to prove the safety checks.

**Independent Test**: start a Claude agent that asks a question and stops at its input prompt. Open the popup, select that entry, open the reply entry, type a line and confirm. Verify that the line appears in that Claude pane as a submitted message and that the popup reports it was sent. Then cancel a second reply and verify that nothing reaches the pane.

**Acceptance Scenarios**:

1. **Given** a Claude entry is selected and its pane is at its input prompt, **When** the user opens the reply entry, types a single line and confirms, **Then** that line is submitted to that pane and the popup reports the reply as sent.
2. **Given** the reply entry is open, **When** the user confirms with no text, **Then** nothing is sent and the popup reports that nothing was sent.
3. **Given** the reply entry is open with text typed, **When** the user cancels, **Then** nothing is sent and the popup returns to the list with the same entry selected.
4. **Given** a Claude entry is selected and its pane is showing a permission dialog or a question dialog, **When** the user tries to open the reply entry, **Then** the reply is refused, nothing is sent, and the popup explains in one line that the pane has a dialog open and that quick approve or jump should be used instead.
5. *(Added 2026-12-07.)* **Given** a Claude entry is selected and its agent is busy working, **When** the user tries to open the reply entry, **Then** the reply is refused before any text is typed, and the popup explains why in one line.

*Amended 2026-12-08:* the reply entry is the popup's own query line. Opening it turns the query into `Reply to <project>> ` with the list and preview still visible; Enter sends, and Esc or Ctrl-C restores the previous filter and keeps the popup open (`contracts/interfaces.md`, Reply mode).

---

### User Story 2 — Approve a pending permission prompt with one key (Priority: P2)

A Claude agent is blocked on a permission dialog. The user sees it in the popup and presses one action key on that entry. The dialog is answered with the allow-this-once option. The agent carries on, and the entry changes state in the list without the popup being closed.

**Why this priority**: permission prompts are the commonest blocker and the fastest win, since they usually need only a yes. This action is separable from reply and is the second slice to deliver.

**Independent Test**: trigger a Claude permission dialog that blocks an agent. Open the popup, select that entry and press the quick approve key. Verify that:
- the agent proceeds;
- the entry leaves the waiting state on the next refresh;
- the popup reports the approval in one line.

Then select an entry that is working or done, and verify that the key sends nothing and reports why.

**Acceptance Scenarios**:

1. **Given** a Claude entry's pane shows a permission dialog, **When** the user presses the quick approve key, **Then** the allow-this-once option is chosen in that pane, the popup stays open, and the popup reports the approval.
2. **Given** a Claude entry's pane shows a permission dialog, **When** the user presses quick approve, **Then** the always-allow option is never chosen.
3. **Given** a Claude entry's pane shows a multi-choice question dialog rather than a permission dialog, **When** the user presses quick approve, **Then** nothing is sent and the popup explains in one line that only permission prompts can be approved from the popup.
4. **Given** a Claude entry's pane shows no permission dialog (for example it is working or done), **When** the user presses quick approve, **Then** nothing is sent and the popup explains in one line that there is no pending permission prompt.

*Amended 2026-12-07 (owner decision):* the scenarios above originally read "is waiting on a permission dialog". They now read "the pane shows a permission dialog". The list's waiting state and the dialog on screen can disagree, and the dialog on screen is what quick approve acts on.

---

### User Story 3 — Stop a Claude agent from the popup (Priority: P3)

The user decides an agent should stop, for example because it is going the wrong way. The user selects the entry, asks to kill it and must explicitly confirm. The agent's background session is stopped, so it stops working. The session remains resumable later, and the pane returns to its shell.

**Why this priority**: stopping an agent is useful but rarer than answering or approving. It is also destructive to the running work, so it needs the confirmation step and comes after the lower-risk actions.

**Independent Test**: start a Claude agent that is working. Open the popup, select it, request kill and confirm with yes. Verify that:
- the agent stops;
- the session still appears as resumable;
- the popup reports the kill in one line.

Then repeat with the default answer (no, or cancel) and verify that the agent keeps running.

**Acceptance Scenarios**:

1. **Given** a Claude entry is selected, **When** the user requests kill, **Then** a confirmation naming the session and its project is shown with the default answer set to no, and nothing is stopped until the user explicitly answers yes.
2. **Given** the kill confirmation is shown, **When** the user answers yes, **Then** the agent's background session stops, the session can still be resumed later, and the popup reports the kill in one line.
3. **Given** the kill confirmation is shown, **When** the user answers no, cancels, or presses the dismiss key, **Then** nothing is stopped and the popup reports that nothing changed.
4. **Given** a Claude entry was killed, **When** the next refresh happens, **Then** the entry no longer shows as working.

---

### User Story 4 — Restart a Claude agent in the same pane — *Deferred 2026-12-07 (owner decision)*

This story is removed from this slice. Live testing showed that restarting the background session works, but the pane's viewer exits to the shell within a second, so "Claude runs again in the same pane" does not hold without further work on the pane itself. The evidence and possible follow-up approaches are recorded in `research.md` R8. The original story text is kept in the repository history (this spec as first drafted on 2026-12-07).

---

### Edge Cases

- **The pane is closed** between the list being drawn and the user confirming an action. Nothing is sent, and the user is told the pane no longer exists.
- **The pane stops running Claude Code** before the action, for example because Claude exited and the pane returned to its shell. Nothing is sent, and the user is told the action is for Claude Code only.
- **The selected entry changes during a refresh**, so the selected pane is not the one the user is looking at. The action targets only the entry the user confirmed, and it is refused if that pane is no longer the one the user selected.
  - *Amended 2026-12-07:* when a refresh moves the selection to another entry without a keypress (for example because the selected pane disappeared), the action keys do nothing until the user moves the cursor. No action starts, so no outcome line appears.
  - *Accepted limit (owner approval, 2026-12-08):* a mouse click, or typing a filter, that lands the cursor on another row also turns the action keys off until the user moves with a recording key. This is fail-closed and narrows FR-023's second sentence; FR-023 is not rewritten.
- **A permission dialog is answered or disappears** between the user seeing it and pressing quick approve. The pane's visible content no longer matches what the user saw, so nothing is sent and the user is told the screen changed.
- **The pane's content changes after the reply entry opens** but before the user confirms. The reply is refused and nothing is sent, because the screen changed since the user saw it.
  - *Added 2026-12-07:* this includes changes to Claude's own status and footer lines while the user types; the reply must then be typed again (see Assumptions).
- **The reply text contains characters a dialog could interpret.** A reply is refused whenever a dialog is showing, so typed characters cannot choose a dialog option.
- *(Added 2026-12-07.)* **The reply text would not arrive as plain typed text**: control characters, text Claude reads as a command, a file mention or a line continuation, or a trailing character the terminal layer would drop. The reply is refused with one line and nothing is sent.
- **The user presses an action key on a pi or opencode entry.** Nothing is sent to the pane, and a single line says the action is available for Claude Code only.
- *(Added 2026-12-07.)* **The pane is in a scrolling or copy mode**, where keys would be read as mode commands, or **its input is mirrored to other panes**. Every action is refused with one line and nothing is sent.
- *(Added 2026-12-07; narrowed the same day by owner decision.)* **The pane shows Claude's agent list, or a session opened from that list.** Kill is refused with one line, because the session it shows cannot be identified without doubt. Approve and reply are refused because the screen is not a permission dialog or an empty prompt, and the whole-screen check (FR-013) catches any switch of session.
- **A kill is confirmed for a session that has already ended.** Nothing is stopped that the user did not ask for, and the popup reports that the session was no longer running.
- *(Added 2026-12-07.)* **Other panes show the same Claude session as the killed one.** They show the session as stopped too, because the session itself stops. The confirmation says so.
- **A confirmation or reply entry is open when the list refreshes.** The entry stays open on the same target, and the target is re-checked when the user acts.
- **The terminal is too small to show the reply entry or the confirmation.** *Amended 2026-12-07:* the popup does not open below its minimum size (spec 001), and at that size the entry and the confirmation always fit, so no separate check is made.
- *(Added 2026-12-07.)* **A reply's text is typed but submitting it fails.** The pane may keep the text in its input. The outcome line says so, and nothing more is sent.
- **An action fails for an unexpected reason.** The user gets a single readable line, and nothing further is sent.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The popup MUST offer three actions on the selected entry: reply, quick approve and kill. Each MUST have a key that does not conflict with any existing popup binding (navigation, jump, dismiss and preview toggle). The exact keys are chosen during planning.
  - *Amended 2026-12-07 (owner decision):* this originally read "four actions ... and restart". Restart is deferred.
- **FR-002**: The popup MUST show a visible legend that states which key triggers which action, without hiding the list.
- **FR-003**: The actions MUST apply only to entries whose agent is Claude Code. On any other entry, an action key MUST send nothing to the pane and MUST show one line stating that the action is available for Claude Code only.
- **FR-004**: Reply MUST open a single-line text entry inside the popup. Confirming MUST send the typed text to the selected Claude Code pane and submit it. Cancelling, or confirming empty text, MUST send nothing.
- **FR-005**: Reply MUST be refused, with nothing sent, whenever the selected pane shows a permission dialog or a multi-choice question dialog. The refusal MUST be one line that points the user to quick approve (for permission dialogs) or to jump to the pane. Reply MUST also be refused, with nothing sent, whenever the pane is not at an empty input prompt, for example while the agent is working.
- **FR-006**: Quick approve MUST send a choice only when the selected pane's screen shows a permission dialog. The choice sent MUST be the allow-this-once option. The always-allow option MUST never be chosen by any action in this feature.
  - *Amended 2026-12-07 (owner decision):* this originally read "when the selected entry is in the waiting state on a permission dialog". The list's waiting state cannot tell dialog kinds apart and can disagree with the screen, so the screen governs.
- **FR-007**: Quick approve MUST be refused, with nothing sent, when the selected pane shows a multi-choice question dialog or shows no permission dialog. The refusal MUST be one line stating the reason.
  - *Amended 2026-12-07*, for the same reason as FR-006.
- **FR-008**: Kill MUST require an explicit confirmation inside the popup, with the default answer set to no. The confirmation MUST name the session by its readable name and the entry's project. Only an explicit yes MUST stop anything.
  - *Amended 2026-12-07 (owner decision):* naming the session and project was added.
- **FR-009**: A confirmed kill MUST stop the Claude background session so that the agent stops working. The session MUST remain resumable afterwards. The pane MUST then be left to return to its shell. No other session MUST be affected.
  - *Amended 2026-12-07:* verified live: the pane shows that the session exited and how to resume it, then its shell. "Or close" and "no other pane MUST be affected" were replaced, because any other pane showing the same session also shows it stopped.
- **FR-010**: *Withdrawn 2026-12-07 (restart deferred).* Originally: restart confirmation with default no.
- **FR-011**: *Withdrawn 2026-12-07 (restart deferred).* Originally: a restarted Claude attached to the same session in the same pane, falling back to the session list.
- **FR-012**: Before any action is sent or applied, the plugin MUST re-check that the target pane:
  - still exists;
  - still runs Claude Code;
  - is the pane the user selected;
  - for kill only, still shows the same Claude session (FR-022).

  If any check fails, nothing MUST be sent or applied, and the user MUST see one line explaining why.
  - *Amended 2026-12-07 (owner decision):* "still shows the same Claude session" was added, then narrowed to kill. For approve and reply, the whole-screen check (FR-013) is the identity proof, because switching session changes the screen.
- **FR-013**: "The screen the user last saw" means the pane's visible content as shown at the popup's most recent refresh before the keypress. Before anything is sent, quick approve (at the keypress) and reply (when the reply entry opens, and again at the confirming key) MUST check that the pane's screen still matches that content. If it does not, nothing MUST be sent, and the user MUST see one line saying the screen changed.
  - *Amended 2026-12-07:* the check when the reply entry opens was added, so a changed or busy pane is refused before the user types.
  - *Amended 2026-12-07 (owner decision):* this check is also the identity proof for approve and reply. They do not look up the Claude session.
- **FR-014**: Each action MUST target exactly one pane: the selected Claude Code pane. No action MUST target several panes, a pane that is not a Claude Code pane, or a pane other than the one the user selected.
  - *Amended 2026-12-07:* kill stops the session shown in that one pane. Other panes showing the same session show it stopped as a consequence (FR-009).
- **FR-015**: After an action, the popup MUST stay open. The entries and their states MUST reflect the result on the next refresh.
- **FR-016**: Every action MUST end with exactly one line stating its outcome: sent, submitted, approved, stopped, cancelled, refused (with the reason) or failed (with the reason). The line MUST appear on the invoking client's tmux message line while the popup stays open, and MUST name the entry's project rather than an internal pane identifier.
  - *Amended 2026-12-07 (owner decision):* this originally said the outcome is shown "in the popup" and listed "restarted".
- **FR-017**: Gathering the information used by these actions (what runs in a pane, what a pane shows, which entry is selected and whether a dialog is open) MUST remain observational, as spec 001 FR-015 requires. Only the three actions, each following an explicit user choice, may send input to an agent pane or stop a session.
- **FR-018**: For Claude Code panes only, and only for these three actions, this feature supersedes spec 001 FR-016 and the input-sending prohibition in spec 001 FR-015. Nothing else in spec 001 changes.
- **FR-019**: Every failure or refusal MUST be reported as a single readable line. No raw error text or trace MUST be shown to the user.
- **FR-020**: Disabling or unloading the plugin MUST leave no key binding, confirmation state or other setting for these actions behind.
- **FR-021** *(added 2026-12-07)*: Every action MUST be refused, with nothing sent or applied, when the selected pane is in a scrolling or copy mode, or when its input is mirrored to other panes.
- **FR-022** *(added 2026-12-07, owner decision; narrowed to kill the same day)*: Kill MUST be refused, with nothing applied, when the Claude session shown in the pane cannot be identified without doubt. The session is identified from how Claude reports the pane's viewer. When that report does not name it, the identification MUST pass the unambiguous rule of spec 005 in full. A pane that has navigated to Claude's agent list MUST be refused, never matched. Approve and reply do not identify the session (FR-012, FR-013).
- **FR-023** *(added 2026-12-07, owner decision; amended the same day)*: When a refresh moves the selection to another entry without a user keypress, the action keys MUST do nothing until the user moves the cursor. A selection move made by the user MUST NOT disable them.
- **FR-024** *(added 2026-12-07)*: Reply text that would not arrive in Claude's input as plain typed text MUST be refused with one line and nothing sent. This covers control characters, text Claude reads as a command, a file mention or a line continuation, and characters the terminal layer would drop.

### Key Entities

- **Agent Instance**: as defined in spec 001. The actions act on exactly one Agent Instance that is a Claude Code pane.
- **Action Target**: the Agent Instance the user selected when the action started, together with the Claude session it shows (identified for kill only) and what the user saw of it at the last refresh. Every check in FR-012, FR-013, FR-021 and FR-022 compares the pane against this target.
- **Pending Confirmation**: the yes/no question shown before a kill, naming the session and project, with the default answer set to no. Nothing is applied without an explicit yes.
- **Action Outcome**: the single line shown after an action. Every action produces exactly one.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Approving a waiting Claude permission prompt takes at most 3 keystrokes from opening the popup, counting the key that opens the popup as the first.
- **SC-002**: The effect of an action is visible in the popup, and its outcome line on the invoking client's message line, within 2 seconds of the user confirming it.
  - *Amended 2026-12-07 (owner decision):* the outcome line's location changed (FR-016).
- **SC-003**: In testing that includes deliberately changed screens, closed panes, moved selections, panes in copy mode and panes with mirrored input:
  - zero keystrokes reach a pane other than the selected one;
  - zero keystrokes reach a pane whose screen changed since the user last saw it.
- **SC-004**: In testing, zero kill actions take effect without an explicit yes.
- **SC-005**: Every action that starts produces exactly one readable outcome line, whether it ends in success, refusal, cancellation or failure. A key pressed while the guard is active starts no action and produces none.
- **SC-006**: Pressing any action key on a non-Claude Code entry sends nothing to any pane, in every test run.
- **SC-007**: With the three action keys in use, every existing popup key (navigation, jump, dismiss and preview toggle) behaves as it did before this feature.
- **SC-008**: A session stopped from the popup can be resumed later, in every test run.
- **SC-009**: After the plugin is disabled or unloaded, no key binding, confirmation state or other setting from this feature remains, verified by comparison with the state before it was loaded.

## Assumptions

- Single user on a single local machine, consistent with the project's single-user scope principle.
- The owner has decided that the actions apply to Claude Code panes only. Pi and opencode entries are never acted upon.
- Plan-phase dependency, resolved 2026-12-07: the existing state detection cannot tell a permission dialog from a question dialog. The actions therefore use their own reading of the pane's screen, and state detection is unchanged (`research.md` R1).
- Kill stops the background session. It does not delete the session, so resuming it later remains possible (verified live).
- Reply and quick approve are protected by the screen-unchanged check (FR-013). Kill is protected by the explicit yes, the default-no answer and the identity checks (FR-012, FR-022). It adds no screen-unchanged check, because the confirmation is the user's decision point. This is a deliberate choice recorded here for review.
- *(Added 2026-12-07.)* The screen check compares the whole visible screen. If any part of it changes while a reply is typed, including Claude's own status and footer lines, the reply is refused and must be typed again. This is the conservative reading of FR-013, chosen over a narrower comparison that would need a second definition of "the screen".
- *(Added 2026-12-07; owner decision B1.)* Only kill identifies the session shown in a pane. It reads how Claude reports the pane's viewer, and otherwise applies spec 005's unambiguous rule. Claude was observed (version 2.1.337) to change that report when the viewer leaves the session it was opened on. This is re-checked after every Claude upgrade (`research.md` L11). Approve and reply rely on the whole-screen check instead: a session switch changes the screen.
- *(Added 2026-12-07.)* Reply requires visible proof that Claude's input is ready for typing (an empty prompt in insert mode). Panes without that proof are refused.
- Actions are reachable only from the popup. No action is bound outside it.
- The action keys are chosen during planning and must not change any existing popup key.
- A Claude pane whose screen is not recognised as a permission dialog is treated as having no pending permission prompt, so quick approve is refused for it.
  - *Amended 2026-12-07 (owner decision):* this originally read "entries that do not match a known state are treated as not waiting".
- Verification follows the project constitution: decision logic is covered by automated tests, and live pane behaviour is checked by hand in a real session and stated as such when the feature is reported.

## Out of Scope

- Actions on pi or opencode panes.
- Always-allow approval of any kind.
- Answering multi-choice question dialogs from the popup.
- Multi-line replies.
- Bulk actions on several entries at once.
- Any change to how agent state is detected.
- Starting new agents, and any action outside the three named here.
- Undoing an action after it has been applied.
- *(Added 2026-12-07, owner decision.)* **Restart.**
  - Deferred to a follow-up feature.
  - Live evidence: restarting the background session succeeds, but the pane's viewer exits to the shell within a second, so the same-pane requirement fails (`research.md` R8).
  - The withdrawn FR-010 and FR-011 and User Story 4 are the starting point for that feature.
- *(Added 2026-12-07.)* Kill on a pane whose session cannot be identified without doubt (FR-022).

