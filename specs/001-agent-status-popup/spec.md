# Feature Specification: AI Agent Status Popup

**Feature Branch**: none — spec directory `specs/001-agent-status-popup` (no branch automation configured)

**Created**: 2026-09-22

**Status**: Draft

**Input**: User description: "I want a tmux plugin to handle my runing Ai agents instances. I want a tmux popup window that show me the pane in different sessions where an agent "claude, pi, codex" are running show me if they finish working or if they are turning. And show me a preview if i want of the pane."

## User Scenarios & Testing *(mandatory)*

### User Story 1 — See every running agent in one place (Priority: P1)

The user has several AI coding agents running at once, scattered across different tmux
sessions and windows, and has lost track of where they are. With one keystroke from
wherever they happen to be, a popup appears listing every pane on the machine that is
currently running a recognised agent, naming the agent and where it lives.

**Why this priority**: This is the foundation of the feature and the root of the stated
pain. Without a single reliable inventory, nothing else in the feature can be built, and
even on its own it removes the need to walk through sessions one by one hunting for a
forgotten agent.

**Independent Test**: Start recognised agents in three separate sessions, press the key
from an unrelated fourth session, and confirm the popup names all three agents with their
correct session, window, and pane location, and lists nothing else.

**Acceptance Scenarios**:

1. **Given** recognised agents are running in three different sessions, **When** the user opens the popup from any pane, **Then** all three are listed with their agent name and their session, window, and pane location.
2. **Given** no recognised agent is running anywhere, **When** the user opens the popup, **Then** the popup states plainly that no agents are running rather than showing an empty box.
3. **Given** two recognised agents are running in two panes of the same window, **When** the user opens the popup, **Then** both appear as separate entries distinguishable by pane.
4. **Given** the user opens the popup from a pane that is itself running a recognised agent, **When** the list is shown, **Then** that agent appears in the list like any other.

---

### User Story 2 — Tell the agents that need me apart from the ones still thinking (Priority: P2)

The user's real question is not where the agents are but which ones want something. Each
entry in the list carries a state: still working, waiting, or done. The
list keeps itself current while it stays open, so the user can leave the popup up and
watch an agent cross the finish line instead of polling it by hand.

**Why this priority**: This turns the inventory from a map into a worklist and is the
single most useful piece of information in the feature. It depends on User Story 1 existing
but is a separable slice that can be added and tested on top of it.

**Independent Test**: With the popup open, confirm an actively running agent reads as
working; wait for it to stop and confirm the same entry changes to done without the
user pressing anything; trigger a prompt that blocks a claude or pi agent on user input
and confirm that entry reads as waiting.

**Acceptance Scenarios**:

1. **Given** an agent is actively producing output, **When** the user views the list, **Then** that entry is shown as working.
2. **Given** an agent has stopped and is back at rest, **When** the user views the list, **Then** that entry is shown as done.
3. **Given** a claude or pi agent is blocked asking the user a question or for permission, **When** the user views the list, **Then** that entry is shown as waiting, distinctly from both working and done. (opencode has no confirmed waiting signature in this slice, so a blocked opencode pane is shown as done instead — see Assumptions.)
4. **Given** the popup is open and an agent finishes while the user watches, **When** up to three seconds have passed, **Then** that entry's state updates on its own with no keystroke from the user.
5. **Given** a new agent is started in another session while the popup is open, **When** roughly a second has passed, **Then** it appears in the list without the popup being reopened.

---

### User Story 3 — Jump straight to the agent I picked (Priority: P3)

Having spotted the agent that wants attention, the user moves a selection to it and
confirms, and the popup closes with the user now sitting in that agent's pane, ready to
respond.

**Why this priority**: Identifying the right agent is only half the job; without this the
user still has to switch sessions manually, which is the chore the feature exists to remove.
It is separable because the list and its states are fully useful before navigation exists.

**Independent Test**: With agents running in several sessions, open the popup, move the
selection to an agent in a different session than the current one, confirm, and verify the
client is now attached to exactly that pane and the popup is gone.

**Acceptance Scenarios**:

1. **Given** the popup is open with several entries, **When** the user moves the selection with the keyboard, **Then** the highlighted entry changes accordingly.
2. **Given** an entry in a different session is selected, **When** the user confirms the selection, **Then** the popup closes and the client is now in that exact pane.
3. **Given** the popup is open, **When** the user dismisses it without choosing anything, **Then** the popup closes and the user is left in the pane they started from, unchanged.
4. **Given** a selected agent's pane has been closed since the list was drawn, **When** the user confirms that selection, **Then** the user is told the pane no longer exists and remains where they were.

---

### User Story 4 — Peek at what an agent is saying without leaving the list (Priority: P4)

Sometimes the state alone is not enough and the user wants to see the last few lines an
agent produced before deciding whether to go there. On request, the popup shows a preview
of the selected agent's recent output, and dismissing the preview returns to the list with
the same entry still selected.

**Why this priority**: A genuine convenience that saves round trips, but the user can
always jump to the pane and look. It is the last slice because every earlier story is
useful without it.

**Independent Test**: Open the popup, select an agent that has produced output, request the
preview, confirm the recent output of that specific pane is shown, dismiss it, and confirm
the list returns with the same entry selected.

**Acceptance Scenarios**:

1. **Given** an entry is selected, **When** the user requests a preview, **Then** the recent output of that agent's pane is displayed.
2. **Given** a preview is displayed, **When** the user dismisses it, **Then** the list returns with the same entry still selected.
3. **Given** a selected agent has produced no output yet, **When** the user requests a preview, **Then** the preview states there is nothing to show rather than appearing broken.

### Edge Cases

- What happens when no recognised agent is running anywhere on the machine? The popup must say so explicitly rather than presenting a blank list.
- What happens when a listed pane is closed between the list being drawn and the user acting on it? The user must be told the pane is gone and left where they are.
- What happens when more agents are running than fit in the visible popup? The list must remain fully reachable by keyboard.
- What happens when an agent is running inside a wrapper, alias, or launcher that hides its name? It may go undetected; the popup must not misreport it as a different agent.
- What happens when a session or window name contains spaces, quotes, or other unusual characters? Entries must still display and select correctly.
- What happens when the terminal is too small for the popup to be drawn? The user must get a readable message instead of a broken or clipped display.
- What happens when an agent exits abnormally? Its entry must not remain listed as working indefinitely.
- What happens when an agent pane is running inside a nested terminal multiplexer or on a remote host? It is outside what the popup reports, and this must not cause an error.
- What happens when the user holds the popup open for a long time? Continuous refreshing must not visibly slow the machine or disturb the agents.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The plugin MUST provide a single key binding that opens the agent overview popup from any pane in any session.
- **FR-002**: The overview MUST list every pane, across all sessions and windows the user is working in, in which a recognised AI agent is running.
- **FR-003**: Each entry MUST identify the agent by name together with its session, window, and pane location.
- **FR-004**: Each entry MUST display exactly one of three activity states: working, waiting, or done. Waiting detection depends on a per-agent signature (see Assumptions); as of this slice no signature is confirmed for opencode, so a blocked opencode pane displays as done rather than waiting until one is captured and confirmed.
- **FR-005**: The recognised agents MUST be claude, pi, and opencode, and the set of recognised names MUST be defined in one single place.
- **FR-006**: When no recognised agent is running, the overview MUST display an explicit statement to that effect rather than an empty list.
- **FR-007**: While the overview is open, both the set of listed agents and their states MUST refresh automatically at roughly one-second intervals with no user action.
- **FR-008**: The user MUST be able to move the selection through the entries using the keyboard.
- **FR-009**: The user MUST be able to switch to the selected agent's pane, and the overview MUST close when that happens.
- **FR-010**: The user MUST be able to request a preview of the selected agent's recent pane output without leaving the overview, and dismiss that preview to return to the list with the same entry selected. Superseded by FR-005 of `specs/002-popup-visual-redesign/spec.md`, which makes the preview visible as soon as the overview opens rather than only on request; this requirement no longer holds.
- **FR-011**: The overview MUST be dismissible with a single key, returning the user to the pane it was opened from with nothing changed.
- **FR-012**: When a listed pane no longer exists at the moment the user acts on it, the plugin MUST report that clearly and leave the user where they were.
- **FR-013**: The overview MUST remain fully navigable when the number of entries exceeds the visible height.
- **FR-014**: Entries MUST be ordered deterministically, so the same set of agents always appears in the same order.
- **FR-015**: Gathering the inventory, the states, and the previews MUST be purely observational: it MUST NOT send input to, interrupt, resize, or otherwise alter any agent pane.
- **FR-016**: The plugin MUST NOT start, stop, restart, or send input to any agent.
- **FR-017**: When agent information cannot be gathered, the plugin MUST report a single readable line rather than a raw error or trace dump.
- **FR-018**: Disabling or unloading the plugin MUST leave the environment working, with no key binding, hook, or setting left behind.
- **FR-019**: Repeatedly opening and closing the overview MUST NOT accumulate leftover processes or displays, and MUST NOT grow the cache file beyond one record per currently-observed pane.

### Key Entities

- **Agent Instance**: One recognised AI agent observed running in one pane. Carries the agent's name, its location, its current activity state, and its recent output.
- **Recognised Agent Set**: The fixed collection of agent names the plugin looks for. Determines what appears in the overview and what is ignored.
- **Activity State**: The classification of what an Agent Instance is currently doing, being exactly one of working, waiting, or done.
- **Overview Selection**: Which single Agent Instance the user currently has highlighted, and the target of the jump and preview actions.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From any pane, the user sees every running agent and its state within 2 seconds of pressing one key.
- **SC-002**: Answering the question "which of my agents needs me right now" requires zero session switches and zero commands typed.
- **SC-003**: Across an arrangement of at least 3 sessions containing at least 5 agents, the overview lists 100% of the running recognised agents, with no missing entries and no entries for panes where no agent is running.
- **SC-004**: An agent's change from working to done becomes visible in an already-open overview within 3 seconds, without the user touching the keyboard.
- **SC-005**: The user gets from opening the overview to being inside the chosen agent's pane in no more than 3 keystrokes, counting the single key that opens the overview (prefix and bound key together) as the first of the three.
- **SC-006**: A requested preview of an agent's recent output appears within 1 second.
- **SC-007**: Opening, refreshing, using, and dismissing the overview leaves every agent pane's content and state identical to before, verified by comparison.
- **SC-008**: When no agents are running, the user gets an unambiguous answer in a single glance, with no empty or misleading display.
- **SC-009**: Holding the overview open for 10 minutes leaves no lingering processes once it is closed, and the cache file afterward holds no more than one record per pane that still exists.

## Assumptions

- Single user on a single local machine, with no multi-user, shared, or remote-server support, consistent with the project's single-user scope principle.
- The feature is strictly observational plus navigation. Killing, restarting, or answering agents from the overview is deliberately out of scope for this first slice; the user chose this boundary explicitly because writing into agent panes is the riskiest capability and is not needed to solve the stated pain.
- Three activity states are distinguished rather than the two originally described, because an agent blocked on a permission prompt is the entry the user most wants to find and would otherwise be indistinguishable from a done one. This was confirmed with the user.
- Waiting detection is per-agent, matched against a UI signature confirmed by direct observation of that agent genuinely blocked on the user. claude's and pi's signatures are confirmed this way. opencode's is not: the one opencode pane observed so far was sitting at its blank start screen, not a permission prompt, so no signature could be justified, and none was guessed. Until a real blocked-opencode capture supplies and confirms one, a blocked opencode pane displays as done rather than waiting — the accepted, safe-direction limitation of this slice (FR-004).
- The overview refreshes itself continuously while open rather than showing a snapshot, because the core question is time-varying. This was confirmed with the user.
- The recognised agent names are fixed at claude, pi, and opencode for this slice. No user-facing configuration surface is provided, in line with the simplicity principle that defers configuration until a second concrete need exists.
- The agent set differs from the one named in the original request quoted above, which is preserved verbatim as a historical record. Codex was replaced by opencode at the user's direction during planning, and oh-my-pi was considered and deferred. All three supported agents were verified running on the target machine before the set was fixed.
- Agents are recognised by what is running in the pane. An agent launched under a wrapper that conceals its name may not be detected in this version, and that is accepted rather than worked around.
- Discovery is pull-based: the user learns an agent finished by opening or watching the overview, not by an unsolicited alert. Proactive notification is a possible later feature, not part of this one.
- Panes inside nested multiplexer servers or on remote hosts are outside the reported scope.
- The terminal is normally large enough to draw the popup; an undersized terminal degrades to a readable message rather than being supported as a layout.
