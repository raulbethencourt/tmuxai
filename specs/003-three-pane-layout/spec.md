# Feature Specification: Three-Region Popup Layout

**Feature Branch**: none — spec directory `specs/003-three-pane-layout` (no branch automation configured)

**Created**: 2026-09-23

**Status**: Draft

**Input**: User description: "I think as ui it would be better something like : the list at left at 30% screen horizontal size with project name and state (working, finish...) in the other size up 20% size pane with all the prooject information we can give. And 80% vertical pane with the preview"

## User Scenarios & Testing *(mandatory)*

### User Story 1 — A popup divided into a list, a detail area, and a preview (Priority: P1)

The user opens the popup and sees it divided into a narrow column on the left and a wider
area on the right. That right-hand area is itself split: a compact strip across its top,
and a much taller area beneath it. This is the frame everything else in this feature fills
in — before any content is considered, the three regions themselves must exist, be visibly
separated from one another, and hold their shape as the popup redraws.

**Why this priority**: Every other story in this feature places content into one of these
three regions. None of it means anything until the regions themselves exist and are visibly
distinct, so this is the structural foundation the rest of the feature is built on.

**Independent Test**: Open the popup with at least one agent running and, independent of
what each region contains, confirm three regions are visible — a narrower list on the left,
and to its right a shorter area above a taller one — each separated from its neighbours by a
visible boundary, and confirm the same three regions and boundaries are still present after
several automatic refreshes.

**Acceptance Scenarios**:

1. **Given** the popup is open, **When** the user looks at it, **Then** a narrower list sits on the left and a wider area sits on the right.
2. **Given** the wider right-hand area, **When** the user looks at it, **Then** a shorter area sits above a taller area, with a visible boundary between them.
3. **Given** the popup has been open for several automatic refreshes, **When** the user looks at it again, **Then** the same three regions and boundaries are still present, unchanged in arrangement.

---

### User Story 2 — A list that shows only what identifies an entry and its state (Priority: P2)

Today's list row carries several fields at once. In the new layout the list carries only
three: its activity state, the project — the name of the git repository the agent works in, or
the name of its working directory outside one — and, where that working directory lies inside a
git repository, its git branch (FR-003, as amended 2026-11-06).
Everything else that used to live in the row moves to the information area, where there is
room to present it properly.

**Why this priority**: This is what makes the narrow list workable at roughly 25% of the
popup's width, and it is the specific content the owner named for that column. It depends on
User Story 1's regions existing, but is a self-contained change to what one of those regions
shows.

**Independent Test**: With several agents running, some in the same repository and some in
different ones, confirm every row in the list shows exactly the status glyph, the project name,
and the git branch where one applies, and nothing else — in particular, no session name — and
that this holds regardless of how long the project name or branch is or how narrow the list
becomes.

**Acceptance Scenarios**:

1. **Given** agents are running in several repositories, **When** the user looks at the list, **Then** each row shows only its activity state, its project name, and, where one applies, its git branch.
2. **Given** two agents work in the same repository on the same branch, **When** the user looks at the list, **Then** both rows show that same project name and branch, distinguished from each other only by remaining separate rows.
3. **Given** the popup is narrow enough that the list's share of it is only a few columns, **When** the list is drawn, **Then** the activity state remains identifiable at a glance, the git branch is dropped before the project name is shortened, and the project name is shortened to fit.
4. **Given** agents are running in several projects and branches, **When** the user looks at the list, **Then** rows are ordered by project name, then by branch, then by window and pane numerically, so the same set of agents always appears in the same order and rows are not grouped by session.

---

### User Story 3 — Everything about the selected agent, in one place (Priority: P3)

Moving the selection updates the information area with everything the owner asked to be able
to see about the selected agent: its name; its session, window, and pane location; its full
working directory and the pane's own title; its current state in words together with how
long it has held that state; the working directory's git branch and whether that tree has
uncommitted changes; and the pane's process id together with the command it reports running.

**Why this priority**: This is what recovers, and expands on, the detail the simplified list
in User Story 2 gave up — without it, that simplification would be a straightforward loss of
information rather than a relocation of it. It depends on both prior stories: the region to
show it in, and the list narrow enough to need it.

**Independent Test**: Select entries whose working directories differ in git status —
one a clean repository, one with uncommitted changes, one not a repository at all — and
confirm the information area shows every field named above for each, updates the moment the
selection moves, and states plainly when git information is not available rather than
leaving a field blank.

**Acceptance Scenarios**:

1. **Given** an entry is selected, **When** the user looks at the information area, **Then** it shows that entry's agent name, session, window, pane, working directory, pane title, activity state, how long it has held that state, git branch and uncommitted-changes status when available, and process id and reported command.
2. **Given** the user moves the selection to a different entry, **When** the information area redraws, **Then** every field in it describes the newly selected entry, not the previous one.
3. **Given** the selected entry's working directory is not a git repository, **When** the user looks at the information area, **Then** it states plainly that no git information is available rather than showing a blank or broken field.
4. **Given** the selected entry remains selected while time passes, **When** the user looks at how long it has held its current state, **Then** that figure keeps advancing as the popup refreshes, rather than freezing at the moment it was selected.

---

### User Story 4 — The preview keeps its place beneath the information area (Priority: P4)

The live preview of the selected agent's pane, already always visible since the prior
redesign, now lives beneath the information area instead of beside the full-height list. It
continues to appear the instant the popup opens and to follow the selection with no request
from the user, now filling the larger, bottom portion of the right-hand area.

**Why this priority**: This preserves behaviour established by the prior feature rather than
introducing anything new, so it is verified last: confirming that a change to where the
preview sits has not also changed whether or how it behaves.

**Independent Test**: Open the popup with an entry selected that has produced pane output,
confirm the preview is visible immediately beneath the information area with no key pressed,
move the selection to a different entry, and confirm the preview updates to match.

**Acceptance Scenarios**:

1. **Given** the popup is opened, **When** it first appears, **Then** the preview of the currently selected agent's pane is already visible beneath the information area, with no request from the user.
2. **Given** the preview is visible, **When** the user moves the selection to a different entry, **Then** the preview updates to that entry's pane without the user requesting it.
3. **Given** the selected agent has produced no output yet, **When** the popup opens, **Then** the preview states there is nothing to show rather than appearing blank or broken.

---

### Edge Cases

- What happens when the terminal is so small that 25% of its width leaves only a few columns for the list? The activity state must remain identifiable at a glance, with the git branch dropped first and the project name shortened after it, rather than the row becoming unreadable or overlapping the region beside it.
- What happens when the selected entry's working directory is not a git repository, or git cannot be consulted at all? The information area must state plainly that no git information is available rather than leaving a blank field or surfacing a raw error.
- What happens when a pane's title, working directory, or reported command is far too long for the information area? It must be shortened in a way that keeps the part of it the user actually recognises, rather than being cut off arbitrarily or pushed off the edge of the region.
- What happens when a project name is longer than the narrow list can show? It must be shortened rather than overflowing into the region beside it or being silently dropped from the row. The git branch, if any, is elided or dropped before the project name is touched.
- What happens when the user has an entry selected and that entry's pane is closed before or during a refresh? The information area and the preview must both state plainly that the pane no longer exists rather than showing stale or broken content, consistent with how the rest of the popup already handles a vanished pane.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The popup MUST be divided into three regions: a list occupying roughly 25% of the popup's width on the left, and to its right a region split into an information area occupying roughly 20% of that right-hand region's height at the top, and a preview occupying the remaining height beneath it. The list's 30%-of-width figure originally set here was narrowed to 20%, as the necessary consequence of widening the region beside it from 70% to 80%, at the owner's later, explicit request (research.md R12); it was then widened back to roughly 25% on 2026-11-06, as the owner's decision to narrow that region beside it to 75% (see the amendment note below). The width proportion and the unrelated information-area/preview height proportion govern different dimensions of different regions and neither figure was chosen to match the other; they are no longer both "roughly 20%". This supersedes FR-006 of `specs/002-popup-visual-redesign/spec.md`, which required the list and the preview together to share the popup's available width with the list's row layout designed around the reduced room that left it; that requirement no longer holds, because the popup is now divided into the three regions described here instead of two. The roughly-20% height figure stated above is itself superseded, within this same document, by FR-007: FR-007 requires every one of its seven listed fields to be shown for the selected entry, and a flat one-fifth height cannot satisfy that at the terminal sizes this plugin already supports — at the popup's own 15-row floor a flat fifth left room for only two of the seven fields, five fit at a thirty-row terminal, six at forty. Where the two conflict, FR-007's field-completeness requirement outranks the height proportion stated here: the information area instead takes whatever height its content needs, up to the seven lines its fields occupy, reserving two lines for the boundary rule (FR-002) and a minimum of visible preview content, clamped so the resulting budget is never negative. On terminals tall enough for roughly 35 or more lines of preview height this converges back to the roughly-20% figure on its own, since seven lines is itself about a fifth of thirty-five; the departure is only visible on shorter terminals, where the flat proportion was the thing standing between the user and a required field. This is the owner's explicit ruling (Phase 7 convergence, `tasks.md` T030), not an implementation convenience taken without sign-off.
  - *Amended 2026-11-06 (owner decision).* The owner asked for the preview to be 5% narrower, so the width split is now roughly 25% for the list and roughly 75% for the region beside it, rather than roughly 20% and 80%. This is the `--preview-window` change from `right,80%` to `right,75%` in `scripts/popup.sh`. Where FR-001 above gives a width figure, this amendment governs; the information-area/preview height split is unchanged.
- **FR-002**: A visible boundary MUST separate the information area from the preview beneath it, so the user can tell where one ends and the other begins.
- **FR-003**: Each row in the list MUST show the entry's status glyph, its project name, and, where the entry's working directory lies inside a git repository, its git branch, and no other field. The project name is the name of the git repository root containing the entry's working directory; when that directory is not inside a git repository, it is the last component of the working directory itself; when no working directory is known, the row is the glyph alone. The branch is the repository's current branch name, or, on a detached HEAD, its seven-character commit hash; no branch is shown outside a repository or on a branch that has no commits yet. The session name is not shown in any row. The project name has width priority: the glyph is reserved first, the project name is then elided at its end to fit what remains, and the branch uses only the width that remains after the project name and one separating space. The branch is elided at its end and dropped entirely when it cannot fit. The branch is rendered dimmed, so it reads as secondary to the project name, and because fzf displays and searches the rendered row, the project name and the branch are searchable. Rows are ordered by project name, then by branch, then by window and pane numerically, with the project name and branch compared as bytes. The full path, pane title, pane index, and window locator MUST still never be shown in a row. This supersedes FR-012, FR-013, and FR-016 of `specs/002-popup-visual-redesign/spec.md`, and that document's Column Priority Order key entity, which respectively governed how an overlong working directory and pane title were shortened within a row and the order in which columns were dropped when the popup ran out of width; none of those requirements apply, since which fields a row shows is no longer decided by a width-ordered column priority: the glyph and project name are always shown (elided as needed), and the branch is dropped only as described above.
  - *Amended 2026-11-03 (owner decision).* The original requirement read "Each row in the list MUST show only the entry's session name and its activity state, and no other field." The owner reversed the "no other field" restriction on that basis: session names often do not identify the project, and every pane in one session rendered identically, so the owner could not tell agents apart. The original wording is kept here for the record; this 2026-11-03 text is itself superseded by the 2026-11-06 amendment below.
  - *Amended 2026-11-06 (owner decision).* The requirement immediately above, as amended on 2026-11-03, showed the session name and a project label that was omitted when it equaled the session name, with the label taking whatever width the session name left. The session name is no longer shown in any row, so the rule omitting the label when it matched the session name no longer exists. The label is now the plain project name, and the git branch is shown after it, dimmed, with the project name holding width priority over the branch. Rows are no longer grouped by session; they are ordered by project name, then branch, then window and pane. FR-004 and FR-005 are read accordingly: where they name the session name, the project name is meant.
- **FR-004**: When a project name does not fit the list's width, it MUST be shortened rather than overflowing into the region beside it or wrapping onto another line. *Amended 2026-11-06 (owner decision):* this previously read "session name", which no row shows any longer (FR-003 as amended 2026-11-06).
- **FR-005**: When the list's width leaves room for only a few columns, the activity state indicator MUST take priority over the full project name, so state remains identifiable at a glance even when the project name must be shortened further to make room for it. The git branch is dropped before the project name is shortened. *Amended 2026-11-06 (owner decision):* this previously named the session name, for the same reason as FR-004.
- **FR-006**: Moving the list selection MUST update the information area to describe the newly selected entry, with no separate request from the user.
- **FR-007**: The information area MUST present, for the selected entry: the agent's name; its session, window, and pane location; its full working directory; the pane's own title; its current activity state in words together with how long it has held that state; the working directory's git branch and whether that tree has uncommitted changes; and the pane's process id together with the command it reports running.
- **FR-008**: The duration shown for how long the selected entry has held its current state MUST keep advancing as the popup refreshes, rather than remaining fixed at the moment the entry was selected.
- **FR-009**: Reading the working directory's git branch and uncommitted-changes status MUST happen no more often than once per distinct working directory read (in the common case, once per selection change, since a selection change usually — but not always — implies a directory change), and MUST NOT block or measurably delay the refresh of any other part of the popup.
- **FR-010**: When the selected entry's working directory is not a git repository, or git information cannot be obtained, the information area MUST state this plainly rather than leaving the git fields blank or showing a raw error.
- **FR-011**: The process id shown in the information area MUST be presented as the pane's own process id, not the agent's, since the pane's process id resolves to its shell rather than to the agent process running inside it.
- **FR-012**: When a field in the information area — the working directory, the pane title, or the reported command — does not fit its space, it MUST be shortened in a way that keeps the part of it the user actually recognises, rather than being truncated arbitrarily.
- **FR-013**: The preview of the selected agent's pane output MUST remain visible as soon as the popup opens and MUST continue to update as the selection changes, with no request from the user, now within the region beneath the information area.
- **FR-014**: When the selected entry's pane no longer exists, both the information area and the preview MUST state this plainly rather than showing stale or broken content.
- **FR-015**: Gathering, rendering, and refreshing all three regions MUST remain purely observational: it MUST NOT send input to, interrupt, resize, or otherwise alter any agent pane.
- **FR-016**: The popup MUST continue to refresh at least once per second across all three regions, and this feature MUST NOT make that refresh slower or less usable than it was before.
- **FR-017**: Every colour used anywhere in the three regions MUST continue to be drawn from the terminal's own configured palette rather than a fixed value, and the popup MUST remain fully usable when the terminal is configured to produce no colour at all.
- **FR-018**: Each entry's activity state MUST remain identifiable by a distinct glyph shape, in both the list and the information area, not by colour alone.
- **FR-019**: Any control byte or escape sequence embedded in a free-text field the information area displays MUST be stripped before that field is measured, shortened, or displayed. This applies in practice to the working directory above all: it is the one field among this feature's inputs able to carry one at all, since tmux itself already rejects a control byte in a session name, a window name, or a pane title at the point it is set, and git already rejects one in a branch name, while a filesystem does not reject one in a directory name.

### Key Entities

- **Layout Region**: One of the three fixed areas the popup is divided into — the list, the information area, and the preview — each occupying an approximate, rather than exact, share of the popup's space.
- **List Row**: The entry shown per agent instance in the list, carrying its activity state, a project name derived from its working directory (the git repository root's name, else the directory's own name), and, where that directory lies inside a git repository, its git branch (FR-003, as amended 2026-11-06). The session name is not carried for display.
- **Agent Detail**: The fuller description of the selected agent instance shown in the information area: its name, session/window/pane location, working directory, pane title, activity state and how long it has held that state, git branch and uncommitted-changes status when available, and its pane's process id and reported command.
- **Git Status**: The working directory's branch name and whether it holds uncommitted changes, read fresh each time the resolved working directory changes (memoized by that directory, not by the selection itself — in the common case the two coincide, since moving the selection usually changes the working directory too), and absent when the directory is not a git repository or git could not be consulted.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user opening the popup can identify its three regions — list, information area, preview — in a single glance, without measuring columns or rows.
- **SC-002**: For the selected agent, a user can find its name, location, working directory, pane title, state and how long it has held it, git branch and dirty status (or a plain statement that neither is available), and process id and reported command, all without leaving the popup.
- **SC-003**: Moving the list selection updates both the information area and the preview to the newly selected entry within one refresh, with zero additional keystrokes from the user.
- **SC-004**: For an entry whose working directory is not a git repository, the information area states this in 100% of observed cases, with no blank field and no raw error text.
- **SC-005**: On a popup narrow enough that the list's share is only a few columns wide, the activity state remains identifiable at a glance in every case, even when the project name has been shortened to fit.
- **SC-006**: The overview continues to refresh at least once per second after this change, with no perceptible added delay traceable to reading git information.
- **SC-007**: Opening, selecting through, refreshing, and dismissing the redesigned overview leaves every agent pane's content and state identical to before, verified by comparison.

## Assumptions

- Agent detection and the plugin's existing behaviour — which agents are recognised, how their activity state and its duration are determined, and the once-per-second refresh cadence — are unchanged by this feature; only how that information is laid out and how much of it is shown at once changes.
- Each list row continues to represent one agent instance (one pane), exactly as in the existing entity model. "Project name" in the owner's description originally mapped to that instance's tmux session name; as amended 2026-11-06 (FR-003), it is the git repository root's name, or the working directory's own name outside a repository. An instance's row is still one per agent instance (one pane): several agents in the same repository produce separate rows showing that same project name, rather than the list aggregating them into a single row.
- The proportions the owner gave — 25% of the width for the list (narrowed from the originally-specified 30% as the consequence of widening the preview from 70% to 80% at the owner's later, explicit request, research.md R12, and then widened back to 25% on 2026-11-06 when the owner narrowed the preview to 75%), and within the remaining width a 20%/80% height split between the information area and the preview — are approximate targets to aim for, not exact arithmetic to be enforced to the column or row; small terminals and integer rounding make an exact split impossible in general.
- Reading the git branch and uncommitted-changes status is the only part of this plugin that consults anything outside tmux. It is read no more than once per resolved working directory, not once per refresh tick, to bound its cost — in the common case this is once per selection change, since selecting a different entry usually also changes the working directory, but the memo that enforces this is keyed on the directory itself, not on the selection, so a directory change under an unchanged selection is also caught and a selection change that lands on an already-memoized directory costs nothing extra. It degrades to an explicit "no git information" statement rather than blocking or erroring when the directory is not a git repository or git is unavailable.
- The pane's process id, as tmux reports it, always resolves to the pane's shell rather than to the agent process running inside it, consistent with the direct measurement recorded in `specs/001-agent-status-popup/research.md`. The information area presents that process id and command labelled as the pane's own, not the agent's.
- The minimum fzf version already established for this plugin, 0.73.0, remains the floor for this feature and is neither raised nor lowered by it.
- No new user-facing configuration surface — for the region proportions, the fields shown, or anything else introduced by this feature — is added; the default layout is expected to look right without adjustment, consistent with the project's simplicity principle.
- Single user on a single local machine, consistent with the project's single-user scope principle; this feature changes presentation only and does not extend the plugin's reach to multiple users or remote hosts.
