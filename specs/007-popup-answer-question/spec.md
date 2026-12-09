# Feature Specification: Answer Claude Questions from the Popup

**Feature Branch**: none — spec directory `specs/007-popup-answer-question` (no branch automation configured)

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Answer Claude question lists (AskUserQuestion dialogs) from the agent status popup. First slice: a single question with single choice — the popup reads the numbered options from the selected agent's screen, the user picks one in the popup, and the choice is sent to the pane. Multi-question (tabbed) dialogs, multi-select questions and the "Type something else" free-text option are out of scope for this slice (refused with a clear message). Same safety model as spec 006 (fingerprint match, claude pane checks, re-check before sending, no keys sent to a pane whose state changed)."

## Problem Statement

Spec 006 lets the user reply to an agent at its input prompt, approve a permission dialog and stop a session, all from the popup. When Claude Code stops on a multiple-choice question, the popup refuses both reply and approve and tells the user to jump to the pane. Questions are a frequent reason an agent waits, and most of them need only one pick from a short list. The jump costs a session switch, and the user leaves the list they were working from.

This feature adds a fourth action, answer, for one case only: one question on screen, one option to pick. It keeps every safety rule of spec 006 in front of the write.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Pick one option of a Claude question (Priority: P1)

A Claude agent shows a question with numbered options and waits. The user selects its entry in the popup and presses the answer key. The popup lists the question and its options as they appear on the agent's screen. The user picks one and confirms. That option is chosen in the agent's pane, the agent carries on, and the popup stays open.

**Why this priority**: it is the whole slice. Everything else in this spec is a refusal that protects it.

**Independent Test**: have a Claude agent ask a single question with two options and wait. Open the popup, select that entry, press the answer key, pick the second option and confirm. Verify that the agent receives the second option, that the entry leaves the waiting state on the next refresh, and that the outcome line names the option. Then repeat and cancel the pick, and verify that the question is still open in the pane and unchanged.

**Acceptance Scenarios**:

1. **Given** a Claude entry's pane shows one question with numbered options, **When** the user presses the answer key, **Then** the popup shows the question text and the pickable options in screen order, with the option labels as shown on screen.
2. **Given** the options are shown, **When** the user picks one and confirms, **Then** exactly that option is chosen in that pane, the popup stays open, and one outcome line reads `sent option N "<label>" to <project>`, naming the project and the option picked. The line says the digit was sent, not that Claude took it.
3. **Given** the options are shown, **When** the user cancels, **Then** nothing is sent, the question stays open in the pane, and the outcome line says nothing was sent.
4. **Given** the options are shown, **When** the pane's screen changes before the user confirms, **Then** nothing is sent and the outcome line says the screen changed.
5. **Given** the question marks one option as recommended, **When** the options are shown, **Then** that marker is shown as part of the option label and no option is preselected for the user.

### User Story 2 — Clear refusal for questions this slice does not handle (Priority: P2)

The user presses the answer key on a question the popup cannot answer safely. Nothing is sent, and one line says why and tells the user to jump to the pane.

**Why this priority**: without it, an unsupported question would either be answered wrongly or fail silently.

**Independent Test**: show each unsupported kind in turn (several questions on tabs, a question that allows several picks, a screen with no question), press the answer key on each, and verify that nothing reaches the pane and that the outcome line names the reason.

**Acceptance Scenarios**:

1. **Given** a pane shows several questions on tabs, **When** the user presses the answer key, **Then** nothing is sent and one line says the question has several parts and should be answered in the pane.
2. **Given** a pane shows a question that allows several picks, **When** the user presses the answer key, **Then** nothing is sent and one line says multiple-choice picks are answered in the pane.
3. **Given** a pane shows a permission dialog, an input prompt or a working agent, **When** the user presses the answer key, **Then** nothing is sent and one line says there is no question to answer (pointing to approve for a permission dialog).
4. **Given** the options are shown, **Then** the free-text option ("Type something") and the "Chat about this" entry are not offered as picks.

### Edge Cases

- **The pane is closed, stops running Claude Code, enters a scrolling or copy mode, or has its input mirrored** between the list being drawn and the pick being confirmed. Nothing is sent, with the same one-line reasons as spec 006.
- **The selection moved without a keypress** (spec 006 FR-023). The answer key does nothing until the user moves the cursor.
- **The question is answered in the pane** (by the user or otherwise) while the popup's option list is open. The screen no longer matches, so nothing is sent.
- **The same question is shown again with different options** while the list is open. The screen no longer matches, so nothing is sent.
- **The options cannot be read without doubt**: numbering has a gap or a repeat, an option label is empty, more options exist than fit on screen, or the screen layout is not one of the known question layouts. Nothing is sent, and one line says the question could not be read and should be answered in the pane.
- **Keyboard focus is on "Type something else"** (the free-text row), either with the pane's cursor on that row or however gate L8 shows that focus. The question is refused as could not be read without doubt, because a digit there could become free text. Nothing is sent.
- **The question text contains a line shaped like an option row** (for example a numbered list inside the question). The question is refused as could not be read without doubt. Nothing is sent.
- **Keyboard focus is on a subagent row under the question** rather than in the question. The question cannot be read without doubt, so it is refused. Nothing is sent.
- **An option label is long** or contains characters that would disturb the popup. It is shown shortened or cleaned for display. What is sent never depends on the label text.
- **A pi or opencode entry** is selected. Nothing is sent, and one line says the action is for Claude Code only.
- **The terminal is small.** The popup does not open below its minimum size (spec 001). At that size the option list fits.
- **Sending the pick fails.** The outcome line says so, and nothing more is sent.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The popup MUST offer an answer action on the selected entry. Its key MUST not conflict with any existing popup key, including the spec 006 action keys and the legend toggle. The key is `alt-q`.
- **FR-002**: The popup legend MUST list the answer key with the other action keys.
- **FR-003**: The answer action MUST apply only to Claude Code entries. On any other entry it MUST send nothing and show one line saying the action is for Claude Code only.
- **FR-004**: The answer action MUST proceed only when the pane's screen shows exactly one question that allows exactly one pick. Every other screen MUST be refused with nothing sent and one line naming the reason: several questions, several picks allowed, a permission dialog, or no question.
- **FR-005**: The popup MUST show the question text and the pickable options in the order and with the labels shown on screen. The free-text option and the "Chat about this" entry MUST NOT be offered.
- **FR-006**: The user MUST choose one option explicitly and confirm it: typing the option's number and pressing Enter. Pressing Enter alone cancels. No option MUST be preselected, and cancelling MUST send nothing.
- **FR-007**: When the user confirms an option, exactly that option MUST be chosen in the pane, and the question MUST be submitted with it. No other option and no free text MUST ever be chosen or typed by this action.
- **FR-008**: Before anything is sent, the plugin MUST re-check the target pane as spec 006 FR-012 and FR-021 require (still exists, still runs Claude Code, is the selected pane, not in a scrolling or copy mode, input not mirrored).
- **FR-009**: The pane's screen MUST still match what the user last saw, as defined in spec 006 FR-013. This MUST be checked when the answer key is pressed and again at the confirming key. If it does not match, nothing MUST be sent and the outcome line MUST say the screen changed. Residual race: the last check and the send are two separate tmux commands, and tmux has no atomic check-and-send, so a change between them cannot be detected (see SC-003).
- **FR-010**: If the options cannot be read without doubt (FR-005, Edge Cases), the action MUST be refused with nothing sent.
- **FR-011**: Every answer action that starts MUST end with exactly one outcome line on the invoking client's message line, naming the entry's project: sent (with the option number and label), cancelled, refused (with the reason) or failed (with the reason). No raw error text MUST be shown.
- **FR-012**: The popup MUST stay open after the action. The entry's state MUST reflect the result on the next refresh.
- **FR-013**: Gathering the screen and the options MUST stay observational (spec 001 FR-015). Only a confirmed pick may send input to the pane.
- **FR-014**: This feature extends spec 006 FR-018 to a fourth action, answer, for Claude Code panes only. Spec 006's reply and approve behaviour on question screens (refused) MUST stay unchanged, including their wording, so they do not mention the answer key.
- **FR-015**: Disabling or unloading the plugin MUST leave no binding or state from this action behind (spec 006 FR-020).

### Key Entities

- **Question Screen**: what the pane shows when Claude asks a question: the question text, the numbered options, the free-text option, the "Chat about this" entry and the footer. Only a single-question, single-pick screen is answerable.
- **Answer Option**: one pickable option: its number on screen and its label. The number decides what is sent; the label is only shown to the user.
- **Action Target** and **Action Outcome**: as defined in spec 006.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Answering a waiting single-choice question takes 5 keystrokes plus the row moves, for any option: the prefix and the popup key (2 with the default binding), the moves to select the agent's row, the answer key, the option's number, and Enter.
- **SC-002**: The pick reaches the agent and the outcome line appears within 2 seconds of confirming.
- **SC-003**: In testing that includes changed screens, re-asked questions, closed panes, moved selections, copy mode and mirrored input, zero keystrokes reach a pane other than the selected one or a pane whose screen changed. This holds for every change up to the last check before the send. tmux cannot make that check and the send atomic, so a change in the moment between them is an accepted limit that cannot be detected.
- **SC-004**: In testing, the option chosen in the pane is the option the user confirmed, in every run, for every option position shown.
- **SC-005**: In testing, tabbed questions, multi-pick questions and screens without a question are refused with nothing sent, in every run.
- **SC-006**: Every existing popup key, including the spec 006 actions, behaves as before.

## Assumptions

- Single user, single local machine (constitution principle V).
- The answerable question layout is the one captured live on Claude Code 2.1.339 (layout L): an `Ask · <header>` line under a rule, numbered options with an indented description line, `Type something else` as the last numbered row, no "Chat about this", and the footer `↑/↓ to navigate · Enter to select · Esc to cancel`. It appears on foreground and attached background sessions alike. The `☐`-chip layout of the older repo fixtures is refused as could not be read until live check L7 proves its key behaviour.
- Layout L was captured only on throwaway servers. Live check L0, done by the user in an everyday session before implementation, confirms it; a `☐`-chip result reopens the plan.
- Decided: the pick is delivered as one literal digit, the option's number, with no Enter. On layout L the digit selects and submits that option by its absolute number, wherever the cursor is. Nothing else is sent.
- On layout L a tabbed screen is recognised by its `←/→ to switch` footer. The older `Tab/Arrow keys to navigate` footer is still recognised.
- Option labels are shown as Claude renders them, which may be shortened on narrow panes. The user picks by position, so a shortened label does not change what is sent.
- The picker may stay open for seconds. Any change on the screen meanwhile (for example a background subagent roster updating) refuses the answer as "the screen changed", and it must be repeated. Measured by live checks L2 and L9, which depend on spec 006's still-open fingerprint stability check (006-L3).
- Subagent timers: while background subagents run under the question, their timers change the screen, so answering is refused as "the screen changed" and nothing is sent. This is an accepted limit of this slice.
- Verification follows the constitution: decision logic in automated tests against captured screens, live pane behaviour checked by hand in a scratch Claude session and reported as such.
- Spec 006 must be committed before this feature's implementation starts.

## Out of Scope

- Several questions on tabs.
- Questions that allow several picks.
- The free-text option, and "Chat about this".
- Answering questions shown in Claude's agent list view (`claude agents`). The answer key refuses there (no question, or could not read); live check L5 confirms.
- Answering while background subagents are running under the question. Their timers change the screen, so the answer is refused as "the screen changed" and nothing is sent (see Assumptions).
- Any change to how agent state is detected, or to reply, approve and kill.
- Restart (still deferred from spec 006).
</content>
