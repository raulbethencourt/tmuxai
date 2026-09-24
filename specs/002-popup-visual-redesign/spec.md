# Feature Specification: Popup Visual Redesign

**Feature Branch**: none — spec directory `specs/002-popup-visual-redesign` (no branch automation configured)

**Created**: 2026-09-22

**Status**: Draft

**Input**: User description: "so this is nice but i want you to do a research in other kind of plugins like that to do ui amelliaration. Is practical, but is not bery beautifull."

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Read every agent's state without reading a word (Priority: P1)

The user glances at the popup the way they would glance at a dashboard: they want to know,
in an instant, which agents are working, which are waiting on them, and which are done,
without having to read the state word printed next to each one. Today the popup already
carries this information as text; this story asks that the same information also be legible
as shape and colour, at a glance, across every row at once.

**Why this priority**: This is the single change the owner named first and the one that most
directly turns "practical" into "legible at a glance," which is the crux of the "not
beautiful" complaint. It stands alone: it changes how state is presented, not what state
exists or how anything else in the popup is laid out, so it can be built and judged on its
own merit before anything else in this feature lands.

**Independent Test**: With agents in each of the three states on screen at once, cover the
text portion of each row and confirm a viewer can still correctly say which row is working,
which is waiting, and which is done, using only glyph shape and colour; then repeat with
colour turned off and confirm the same is still possible from shape alone.

**Acceptance Scenarios**:

1. **Given** the overview lists agents in all three states, **When** the user looks at the list without reading any text, **Then** each row's state is identifiable by a distinct glyph shape paired with colour.
2. **Given** two different states are shown, **When** the user distinguishes them by eye, **Then** the distinction never depends on red versus green being the only difference between them.
3. **Given** the user's terminal is set to produce no colour at all, **When** the overview is drawn, **Then** every row's state is still distinguishable by glyph shape and text alone.

---

### User Story 2 — See the preview the instant the popup opens (Priority: P2)

The user no longer wants to ask for a preview of the selected agent's recent output; they
want it already there, beside the list, the moment the popup appears, updating as the
selection moves.

**Why this priority**: The owner named this second and it is a concrete, self-contained
behaviour change: it removes a keystroke and a mode from a single interaction, independent
of how the list is styled or grouped. It is deliverable and testable without any of the
other visual changes in this feature.

**Independent Test**: Open the overview with an agent selected that has produced output, and
confirm the preview of that pane's recent output is already visible with no key pressed;
move the selection to a different agent and confirm the preview updates to match.

**Acceptance Scenarios**:

1. **Given** the overview is opened, **When** it first appears, **Then** the preview of the currently selected agent's recent output is already visible, with no request from the user.
2. **Given** the preview is visible, **When** the user moves the selection to a different entry, **Then** the preview updates to that entry's pane without the user requesting it.
3. **Given** the selected agent has produced no output yet, **When** the overview opens, **Then** the preview states there is nothing to show rather than appearing blank or broken.
4. **Given** the preview is now always shown, **When** the popup is drawn, **Then** the list and the preview share the popup's available width, and the list's own row layout is what remains after the preview's space is reserved.

---

### User Story 3 — Rows that line up and elide sensibly (Priority: P3)

Columns in the list should line up cleanly regardless of what characters or lengths appear
in them, and when a field is too long to fit, it should be shortened in the place that keeps
the part of it the user actually recognises.

**Why this priority**: With the preview now permanently taking part of the popup's width
(User Story 2), the list has materially less horizontal room than before, which makes clean
alignment and sensible shortening more consequential than they were previously. This is
ordered third because it depends on that narrower budget existing to matter fully, though
the alignment guarantee itself has value even without it.

**Independent Test**: Populate the overview with entries whose titles and working
directories vary in length, including ones containing wide-display or multi-byte
characters, and confirm every column's edges still line up and that overlong fields are
shortened in a way that keeps their identifying parts visible.

**Acceptance Scenarios**:

1. **Given** entries contain titles and paths of differing lengths, **When** the list is drawn, **Then** every column's edges align regardless of the width of the characters any entry contains.
2. **Given** a working directory is too long for its column, **When** it is shortened, **Then** it is shortened from its middle, keeping both its root and its final segment visible.
3. **Given** a pane title is too long for its column, **When** it is shortened, **Then** it is shortened from its end, keeping its beginning visible.
4. **Given** the popup's width cannot fit every column, **When** the list is drawn, **Then** lower-priority columns are dropped before the fields the user scans first are truncated or removed.

---

### User Story 4 — One session reads as one block (Priority: P4)

Entries belonging to the same session should visually read as a single group, separated
from other sessions by visible space, so the user can tell at a glance how many sessions
are in play and which entries belong together without tracing the session name column.

**Why this priority**: Grouping improves scanability once there are enough entries to
benefit from it, but a short list is already readable without it, which places it behind
the state-legibility and preview stories that matter regardless of list length.

**Independent Test**: Populate the overview with agents spread across at least three
sessions, several sessions having more than one agent, and confirm a viewer can correctly
count the sessions and group the entries by eye, without reading the session name column.

**Acceptance Scenarios**:

1. **Given** entries from multiple sessions are listed, **When** the list is drawn, **Then** entries belonging to the same session are visually adjacent and separated from the next session's entries by visible spacing.
2. **Given** a session has only one agent, **When** the list is drawn, **Then** that single entry is still visually distinguishable as its own group from neighbouring sessions.
3. **Given** the entries are re-ordered by a refresh, **When** the list is redrawn, **Then** the grouping by session still reads correctly rather than relying on any particular sort order to look grouped.

---

### User Story 5 — A popup that belongs in the user's own colour scheme (Priority: P5)

The popup's border, header, footer, and every colour used anywhere in it should be drawn
from the terminal's own palette, so it looks native to whatever theme the user is currently
running, and keeps looking native if they switch themes later.

**Why this priority**: This is the most holistic and least functionally consequential of
the five stories — it is about the chrome fitting the user's environment rather than about
any single piece of information being easier to find — so it is ordered last, though it
touches every other story's output and is what ties the whole redesign together visually.

**Independent Test**: Switch the terminal's colour theme and reopen the popup; confirm every
colour used anywhere in it, including the border, header, footer, selection highlight, and
status glyphs, has changed to match the new theme without any change to the plugin's own
configuration.

**Acceptance Scenarios**:

1. **Given** the user is running a particular terminal colour theme, **When** the overview is drawn, **Then** every colour used in it is drawn from that theme's own palette rather than a fixed value.
2. **Given** the user switches to a different terminal colour theme, **When** the overview is reopened, **Then** its colours change to match the new theme with no configuration change.
3. **Given** an entry is selected, **When** the user looks at the highlighted row, **Then** the highlight covers the row's full width, not only its text.
4. **Given** the popup is open, **When** the user looks at its border, **Then** the border carries a live summary of how many agents are currently working and how many are waiting. Superseded by removal of the border-label mechanism due to visual flickering (see FR-014); this scenario no longer holds.

### Edge Cases

- What happens when the terminal provides no colour at all? All information — state, selection, and grouping — must remain conveyed through glyph shape, text, and spacing alone.
- What happens when the decorative glyphs cannot render because the terminal lacks the required font? The layout must fall back to a plain, widely supported symbol set, and column alignment must not depend on the decorative glyphs being present.
- What happens when the popup is opened in a very narrow terminal? Lower-priority columns must be dropped before the fields the user scans first are affected, and the list must remain readable rather than ragged or overlapping.
- What happens when a pane title or a working directory is far longer than its column? The title is shortened at its end and the working directory is shortened in its middle, each keeping the part that most identifies it.
- What happens when a title contains characters whose on-screen width differs from their byte count, such as wide or multi-byte characters or emoji? Column alignment must still line up, computed from how many cells the character occupies on screen rather than its byte length.
- What happens when a single session has a great many panes open at once? That session's entries must still read as one visually separated block and must remain fully reachable by keyboard.
- What happens on a terminal limited to sixteen colours, or with no true-colour support at all? The status roles and the selection highlight must still be distinguishable from one another, degrading gracefully rather than misrendering.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Each entry's activity state MUST be conveyed by a distinct glyph shape paired with colour, so state is recognisable without reading any text.
- **FR-002**: The glyph-and-colour pairing distinguishing any two activity states MUST NOT rely on red and green as the only difference between them.
- **FR-003**: Every colour used anywhere in the overview — rows, chrome, selection highlight, and status — MUST be drawn from the terminal's own configured palette rather than a fixed colour value, so the popup adopts whatever scheme the user is running, including one adopted after this feature ships.
- **FR-004**: When the user's terminal is configured to produce no colour at all, the overview MUST remain fully usable, conveying state, selection, and grouping through means other than colour.
- **FR-005**: The preview of the selected pane's recent output MUST be visible as soon as the overview opens, without the user requesting it. This supersedes FR-010 of `specs/001-agent-status-popup/spec.md`, which stated the preview appears only when the user requests it; that requirement no longer holds.
- **FR-006**: With the preview always shown, the list and the preview MUST share the popup's available width, and the list's row layout MUST be designed for the reduced horizontal room this leaves it, compared to a popup where the preview is absent.
- **FR-007**: Selecting a row MUST highlight that row across its full width, not only invert its text.
- **FR-008**: Entries belonging to the same session MUST be visually grouped, separated from the next session's entries by visible spacing, so a session reads as one block independent of sort order. Superseded by the three-region layout of `specs/003-three-pane-layout/spec.md`, which removes session grouping from the list and reorganizes information hierarchically; this requirement no longer holds.
- **FR-009**: Activity states MUST be expressed through a small, fixed set of named visual roles decided once for the whole feature, rather than colours or glyphs chosen individually at each place they appear.
- **FR-010**: Every decorative glyph used in the overview MUST have a documented plain-symbol fallback, and the layout MUST NOT depend on a decorative glyph rendering correctly — a terminal without the required font MUST still produce a readable, correctly aligned display.
- **FR-011**: Column alignment MUST be computed from how many cells each character actually occupies on screen, not from its byte length, so entries containing multi-byte or wide-display characters do not misalign the columns.
- **FR-012**: When a working directory does not fit its column, it MUST be shortened from its middle, preserving both its root and its final segment.
- **FR-013**: When a pane title does not fit its column, it MUST be shortened from its end, preserving its beginning.
- **FR-014**: The popup's border MUST carry a live summary of how many agents are currently working and how many are waiting. Superseded by removal of the border-label mechanism due to visual flickering; this requirement no longer holds.
- **FR-015**: The overview MUST remain legible on a terminal limited to a reduced colour set or without full-colour support, degrading its presentation gracefully rather than misrendering.
- **FR-016**: When the popup's width cannot fit every column, lower-priority columns MUST be dropped before the fields the user scans first are truncated or removed.
- **FR-017**: Gathering, rendering, and refreshing the redesigned overview MUST remain purely observational: it MUST NOT send input to, interrupt, resize, or otherwise alter any agent pane.
- **FR-018**: The redesigned overview MUST continue to refresh at least once per second, and the redesign MUST NOT make any refresh slower or costlier than it was before.
- **FR-019**: The popup's border, header, and footer MUST each remain limited to a single line, so the added information they carry does not consume more vertical space than the popup can spare.

### Key Entities

- **Status Role**: One of the small, fixed set of named visual roles (e.g. the role standing for "working") that pairs a glyph shape with a colour category, defined once and reused everywhere an activity state is shown.
- **Session Group**: A visual grouping of all entries belonging to one session, set apart from other groups by visible spacing rather than by relying on sort order.
- **Popup Chrome**: The border, header, and footer framing the list and preview, each limited to one line, together carrying the popup's title, live summary counts, and any usage hint.
- **Column Priority Order**: The ranked list of row fields that determines which columns are dropped first when the popup is too narrow to show them all.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With the text state label hidden, a viewer can correctly classify every row's activity state by glyph shape and colour alone, with no misclassifications.
- **SC-002**: The preview of the selected agent's recent output is visible the instant the overview opens, in zero additional keystrokes.
- **SC-003**: With colour turned off entirely, a viewer can still correctly identify every row's state and the current selection, matching what colour mode conveys.
- **SC-004**: Given an arrangement of at least 3 sessions with multiple agents each, a viewer can correctly count the sessions and assign every entry to its session by eye, without reading the session name column.
- **SC-005**: On a popup at least 80 columns wide, no row's text overruns or misaligns its column, including for entries containing multi-byte or wide-display characters.
- **SC-006**: After the redesign, the overview still refreshes at least once per second, with no perceptible added delay compared to the popup before this feature.
- **SC-007**: On a terminal without the decorative font installed, every element of the popup remains readable, and none of its layout depends on a glyph that failed to render.
- **SC-008**: Opening, refreshing, and dismissing the redesigned overview leaves every agent pane's content and state identical to before, verified by comparison.

## Assumptions

- The plugin's existing behaviour and its agent detection — which agents are recognised and how each one's activity state is determined — are unchanged by this feature; only how that information is presented changes.
- The minimum fzf version already established for this plugin, 0.73.0, remains the floor for this feature and is neither raised nor lowered by it.
- The owner runs a terminal with a Nerd Font installed, which is why decorative glyphs are usable by default; other users of the plugin may not have one installed, which is why every decorative glyph requires a documented plain-symbol fallback.
- The exact order in which columns are dropped when the popup is too narrow to show all of them, and the exact split of width between the list and the always-visible preview, are implementation judgement calls: no established convention fixes either one, so the requirement is only that lower-priority columns yield before the fields users scan first, not a specific numeric order or ratio.
- No user-facing configuration surface for colours, glyphs, or layout is introduced by this feature; the default appearance is expected to look right without adjustment, consistent with the project's simplicity principle.
- Single user on a single local machine, consistent with the project's single-user scope principle; this feature changes presentation only and does not extend the plugin's reach to multiple users or remote hosts.
