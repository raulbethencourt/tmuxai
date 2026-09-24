---

description: "Task list template for feature implementation"
---

# Tasks: Popup Visual Redesign

**Input**: Design documents from `/specs/002-popup-visual-redesign/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/interfaces.md, quickstart.md

**Tests**: Test tasks are included, but deliberately only for logic that runs without tmux or
fzf. The constitution's Principle IV requires automated tests for tmux/fzf-independent logic and
permits a declared manual check for glue that cannot run without a live server and a live fzf
process. Seven functions this feature adds to `scripts/lib.sh` are all pure text transforms with
no tmux call and no fzf dependency (research.md R11), so each gets a failing test before its
implementation. The fzf invocation flags and binds this feature adds to `scripts/popup.sh`
(`--ansi`, `--color`, `--border`, `--border-label`/`transform-border-label`,
`--highlight-line`, the `$FZF_COLUMNS` reload argument) cannot be exercised by `tests/run.sh`,
which deliberately runs with neither tmux nor fzf present (research.md R10) — those are verified
by hand instead, and each user story phase ends with the live check that does it, per
`quickstart.md`. Do not write a test that mocks fzf to claim coverage of the border, the colour
scheme, or the preview split; that coverage is the live-session task at the end of each phase.

**Organization**: Tasks are grouped by the five user stories `spec.md` defines, in priority
order, so each story can be implemented, tested and delivered as a complete increment to the
popup independently of whichever stories come after it.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on another task in flight)
- **[Story]**: Which user story this task belongs to
- Exact file paths appear in every task description

## Path Conventions

Paths are relative to the repository root, matching the Source Code layout in
`specs/002-popup-visual-redesign/plan.md`: this feature's whole footprint is inside
`scripts/lib.sh`, `scripts/list-agents.sh` and `scripts/popup.sh`, plus their new test cases
under `tests/cases/`. `scripts/preview.sh`, `tmuxai.tmux` and `uninstall.tmux` are untouched. No
new file is added outside `tests/cases/`, and no existing file under `specs/001-agent-status-popup/`,
`scripts/` (beyond the three named above), or `tests/` is touched except the one narrow
correction in Phase 7 (T040) and the guard-clause addition inside the already-listed `lib.sh`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Settle the one open question that could change what the rest of this plan is
allowed to assume about the installed toolchain, before anything is built on top of it.

- [x] T001 Verify the version floor this design relies on. `research.md` R4 and R10 confirm
  `$FZF_COLUMNS` exported to reload commands and `transform-border-label` both exist in the
  installed fzf 0.74.2 (via its own manual), but neither could be checked against fzf's release
  history in that environment, so whether either was already present at the plugin's documented
  floor — fzf 0.73.0 — was never established. Check fzf's own changelog/release notes for the
  version each was introduced. If either post-dates 0.73.0, raise the documented minimum
  wherever it is stated (`specs/001-agent-status-popup/quickstart.md`,
  `specs/002-popup-visual-redesign/quickstart.md`, and `README.md` if it names a version) to
  whichever version actually introduced it. If both are confirmed present at 0.73.0, record that
  confirmation in `specs/002-popup-visual-redesign/research.md` R4/R10 instead of leaving it
  flagged as unverified. This is a documentation-accuracy task, not a code change, and it is
  intentionally first: User Story 2 (T016) and User Story 5 (T039) both build directly on the two
  flags this task is about.

**Checkpoint**: The documented fzf floor either matches what this design actually needs, or the
gap is recorded rather than silently assumed away.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Reshape the row `scripts/list-agents.sh` hands to fzf from 001's eight
loosely-delimited fields down to the two-field shape (`pane_ref`, `display`) every later story
in this feature needs (research.md R1): a fully pre-rendered display string is what makes
per-row colour, elision and column-priority possible at all, since fzf performs no column layout
of its own. Nothing in this feature can be demonstrated end to end until this reshaping exists,
even in its plainest form.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [x] T002 [P] Write a failing test at `tests/cases/cell-width.sh` asserting `cell_width STR`
  writes `STR`'s character count to standard output — a thin, named wrapper around `${#STR}`
  (contracts/interfaces.md section 3), documented at this one call site as counting characters,
  not on-screen cells (research.md R5: this undercounts CJK and emoji, a limitation every later
  caller inherits from here rather than re-deriving). Confirm it fails before T003.
- [x] T003 Implement `cell_width` in `scripts/lib.sh` to make T002 pass.
- [x] T004 [P] Write a failing test at `tests/cases/render-display.sh` asserting `render_display`'s
  baseline shape: given eight-field rows (the same shape `render_row`/`order_rows` already
  produce) and a `WIDTH`, it writes exactly two tab-separated fields per line —
  `pane_ref` unchanged in column 1, and a `display` field padded or hard-truncated to `WIDTH` in
  column 2 — and that an absent or non-positive-integer `WIDTH` falls back to a built-in default
  rather than erroring (contracts/interfaces.md section 1's tolerant-input rule). Assert
  specifically that `pane_ref` (column 1) is never altered by this function under any input,
  since every later story's cursor tracking, preview binding and jump depend on that field
  surviving untouched. Confirm it fails before T005.
- [x] T005 Implement `render_display WIDTH` in `scripts/lib.sh` to make T004 pass, in its
  plainest form: no status colour, no elision, no column dropping yet — those are Story 1, 3 and
  4's own work, extending this same function in later phases exactly the way `list-agents.sh`'s
  placeholder state (001 T016) was extended by 001's own Story 2. Use `cell_width` (T003) for
  every length calculation, per FR-011's "computed from how many cells each character actually
  occupies on screen, not from its byte length."
- [x] T006 Extend `scripts/list-agents.sh`: accept one optional positional argument, a target
  list width, passed through to `render_display` exactly as contracts/interfaces.md section 1
  describes (tolerant of being absent or non-numeric); replace the script's final
  `printf '%s\n' "${rows_out[@]}" | order_rows` with that same output piped through
  `render_display` before it reaches standard output. `render_display` MUST run strictly after
  `order_rows` — never before — because `order_rows` sorts on the plain eight-field rows and
  nothing in this pipeline may ever have to reason about ANSI escape sequences inside a sort key
  (research.md R9); this ordering constraint governs every later phase that touches this
  pipeline too (T027 inserts `group_rows` between the two, never around them).
- [x] T007 Update `scripts/popup.sh`'s fzf invocation: change `--with-nth 2..` to `--with-nth 2`,
  matching the new two-field row shape from T005/T006. Confirm by inspection that `--track`,
  `--id-nth 1`, the preview command's `{1}`, and the confirmed-selection `cut -f1` all still
  address column 1 (`pane_ref`) exactly as before — `--with-nth` governs display only, per fzf's
  own manual (already confirmed in 001), so none of those needs to change.

**Checkpoint**: The popup opens and lists agents end to end through the new two-field pipeline —
plain, uncoloured, unelided, ungrouped. No user story's acceptance scenario is satisfied yet, but
every story below now has one place to extend rather than a pipeline to invent.

---

## Phase 3: User Story 1 — Read every agent's state without reading a word (Priority: P1) 🎯 MVP

**Goal**: Every row's activity state is legible from glyph shape and colour alone, without
reading the state word, and remains legible with colour turned off entirely.

**Independent Test**: With agents in each of the three states on screen at once, cover the text
portion of each row and confirm a viewer can still correctly say which row is working, which is
waiting, and which is done, using only glyph shape and colour; then repeat with colour turned off
and confirm the same is still possible from shape alone (spec.md User Story 1).

### Tests for User Story 1

- [x] T008 [P] [US1] Write a failing test at `tests/cases/status-render.sh` asserting
  `status_render STATE` against the Status Role table (data-model.md): `working` → `▶`/cyan,
  `waiting` → `◆`/yellow, `done` → `○` with the `dim` attribute and no colour, and that no two
  roles share a colour and neither `working` nor `waiting` uses red or green (FR-002). Assert the
  ASCII fallback (`>`, `?`, `.`) is written instead under a non-UTF-8 locale (`LC_ALL=C`), and
  that no colour escape is written when `NO_COLOR` is set — each condition checked
  independently of the other, per `quickstart.md`'s own list of deliberate test additions.
  Confirm it fails before T010.

### Implementation for User Story 1

- [x] T009 [US1] Add the Status Role table to `scripts/lib.sh`: exactly the three rows in
  data-model.md's Status Role table (state, UTF-8 glyph, ASCII fallback, colour role, attribute),
  no fourth entry, satisfying FR-009's "small, fixed set of named visual roles decided once."
- [x] T010 [US1] Implement `status_render` in `scripts/lib.sh` to make T008 pass, consulting the
  T009 table and resetting SGR state at the end of what it writes so colour never bleeds into
  text written after it (contracts/interfaces.md section 3). Satisfies FR-001, FR-002, FR-004
  (usable with colour off), and the status-glyph half of FR-010's documented plain-symbol
  fallback.
- [x] T011 [US1] Extend `render_display` in `scripts/lib.sh` (T005) to call `status_render` for
  each row's state, embedding the coloured (or, under a non-UTF-8 locale, ASCII) glyph into the
  `display` field in place of the plain state text T005 wrote. Extend
  `tests/cases/render-display.sh` (T004) with assertions that the glyph and its colour or
  fallback appear correctly for each of the three states. This task must not move
  `render_display`'s position in the pipeline: it still runs strictly after `order_rows`
  (T006's constraint stands unchanged).
- [x] T012 [US1] Extend `scripts/popup.sh`'s fzf invocation: add `--ansi`, required for fzf to
  interpret the embedded SGR codes T011 now writes rather than display them as literal bytes
  (research.md R1, R9), and add `--color=fg+:-1,hl+:-1` so fzf's own current-line text and
  match-highlight colouring never overwrite the embedded per-row status colour when a row is
  selected or matched (research.md R2).
- [ ] T013 [US1] Verify in a live session against the Story 1 checks in
  `specs/002-popup-visual-redesign/quickstart.md`: with agents in all three states, cover each
  row's text and confirm the state is still identifiable by glyph and colour alone; repeat with
  `NO_COLOR=1` and confirm the same three rows are still distinguishable by glyph shape and
  surrounding text with no colour anywhere (SC-001, SC-003). Also confirm the glyphs render on a
  terminal with no Nerd Font installed, since research.md R6 chose ordinary Unicode Geometric
  Shapes specifically to make font coverage a non-issue (SC-007). State the result explicitly
  when reporting the work.

**Checkpoint**: Activity state is legible by glyph and colour alone, with the text hidden or
colour turned off — Story 1 ships as a complete improvement on its own.

---

## Phase 4: User Story 2 — See the preview the instant the popup opens (Priority: P2)

**Goal**: The preview of the selected agent's recent output is visible the moment the popup
opens, with no key pressed, and updates as the selection moves.

**Independent Test**: Open the overview with an agent selected that has produced output, and
confirm the preview of that pane's recent output is already visible with no key pressed; move
the selection to a different agent and confirm the preview updates to match (spec.md User
Story 2).

### Implementation for User Story 2

- [x] T014 [US2] Remove `--preview-window hidden` from `scripts/popup.sh`'s fzf invocation, so
  the preview panel is visible the instant the popup opens rather than on request. The existing
  `f2`/`ctrl-/` toggle bind is unchanged and still gives the list full width on request — this
  removes only the initial `hidden` state. Satisfies FR-005.
- [x] T015 [US2] Compute an approximate initial list-section width in `scripts/popup.sh`, before
  the first `list-agents.sh` call, from the invoking client's already-queried dimensions (the
  same query already used for the 80×15 floor check), the popup's own width percentage, and an
  assumed 50/50 preview split, and pass it as `list-agents.sh`'s width argument (T006) for that
  first call only. This seeds the first frame's layout; research.md R4 records it as knowingly
  approximate and self-correcting within one tick via T016 below, not a claim of exactness.
- [x] T016 [US2] **UPDATED** (code review 2026-09-23): Extend the `every(1)` reload bind in `scripts/popup.sh`.
  Originally this passed `$FZF_COLUMNS` directly as the width argument. This was incorrect: fzf's
  `$FZF_COLUMNS` reports the whole finder width including the preview panel, not the list column width alone.
  Updated to no longer pass a width argument at all; instead, `scripts/list-agents.sh` now resolves the list
  column width itself via `list_column_width` (scripts/lib.sh), consulting both `$FZF_COLUMNS` and the
  newly-exported `$FZF_PREVIEW_COLUMNS` to account for the preview's current width and the fixed
  overhead (code review finding REGRESSION FIX, scripts/popup.sh comment at the reload bind).
- [ ] T017 [US2] Verify in a live session against the Story 2 checks in
  `specs/002-popup-visual-redesign/quickstart.md`: the preview is already visible with no key
  pressed when the popup opens (SC-002); moving the selection updates it without a request;
  `f2`/`ctrl-/` still hides and restores it, returning to the currently selected pane; an agent
  with no output yet shows a stated "nothing to show" rather than a blank or broken panel (001's
  existing `preview.sh` behaviour, unchanged). Also run the R4 glue check: watch the first frame
  and confirm any visible approximation in its column widths settles within about one second as
  the first `every(1)` reload lands. State the result explicitly when reporting the work.

**Checkpoint**: Opening the popup shows the preview immediately, with no keystroke — Story 2
ships independently of Stories 1, 3, 4 and 5.

---

## Phase 5: User Story 3 — Rows that line up and elide sensibly (Priority: P3)

**Goal**: Columns line up cleanly regardless of what characters or lengths appear in them, and an
overlong field is shortened in the place that keeps its identifying part, under the narrower
width the always-visible preview leaves the list.

**Independent Test**: Populate the overview with entries whose titles and working directories
vary in length, including ones containing wide-display or multi-byte characters, and confirm
every column's edges still line up and that overlong fields are shortened in a way that keeps
their identifying parts visible (spec.md User Story 3).

### Tests for User Story 3

- [x] T018 [P] [US3] Write a failing test at `tests/cases/elide-middle.sh` asserting
  `elide_middle STR MAXLEN`: `STR` unchanged when `cell_width STR` is at most `MAXLEN`; otherwise
  `STR`'s leading portion joined to its final path segment (the text after its last `/`) by a
  single ellipsis, fitted to `MAXLEN`; and, when the final segment alone plus the ellipsis still
  exceeds `MAXLEN`, the final segment itself shortened from its own start rather than dropped
  (FR-012). Confirm it fails before T020.
- [x] T019 [P] [US3] Write a failing test at `tests/cases/elide-end.sh` asserting
  `elide_end STR MAXLEN`: `STR` unchanged when it already fits, otherwise `STR`'s leading
  `MAXLEN`-minus-ellipsis characters followed by a single ellipsis, preserving the beginning
  (FR-013). Confirm it fails before T021.

### Implementation for User Story 3

- [x] T020 [US3] Implement `elide_middle` in `scripts/lib.sh` to make T018 pass, using
  `cell_width` (T003) for every length calculation and a single `…` when the UTF-8 locale check
  established by `status_render` (T010) passes, or three literal dots when it does not — the
  same fallback mechanism applied to one more glyph (research.md R9), satisfying the
  path-elision half of FR-010's documented fallback requirement.
- [x] T021 [US3] Implement `elide_end` in `scripts/lib.sh` to make T019 pass, using the same
  `cell_width` and ellipsis-fallback convention as T020.
- [x] T022 [US3] Extend `render_display` in `scripts/lib.sh` (T011): apply `elide_middle` to the
  working directory field and `elide_end` to the title field when they exceed their column
  budgets, and apply the Column Priority Order from data-model.md — session name dropped
  entirely first, then the window:pane locator dropped entirely, before either title or working
  directory is ever touched, and the status glyph never dropped — replacing T005's plain
  hard-truncate. This is what FR-006's "list's own row layout is what remains after the
  preview's space is reserved" and FR-016's "lower-priority columns are dropped before the
  fields the user scans first" actually mean in code. Extend `tests/cases/render-display.sh`
  with the narrow-width case `quickstart.md` names explicitly: a `WIDTH` too small for every
  column, confirming session name and window:pane drop before title or path are touched.
- [x] T023 [US3] Record, for the owner, the wide-character trade-off research.md R5 already
  identified — this is a decision task, not an implementation task, and produces no code change.
  `cell_width` (T003) counts characters, not on-screen cells: a row containing a double-width
  character (CJK, an emoji) will remain internally coherent but will not always align, cell for
  cell, against rows without one, and no dependency is added to fix this, per Principle III's
  ban on adding one. SC-005's literal wording asks for alignment that holds even for
  wide-display characters; this design does not fully deliver that, and research.md's own "Notes
  for the owner" section flags it as a spec-versus-constitution tension for the owner to accept
  or reject, not something already settled. State that acceptance (or rejection) explicitly
  before this story is reported done.
- [ ] T024 [US3] Verify in a live session against the Story 3 checks in
  `specs/002-popup-visual-redesign/quickstart.md`: columns line up for titles and paths of
  varying length; a long title is elided at its end with its beginning legible; a long working
  directory is elided in its middle with both root and final segment legible; a row containing a
  wide-display character is off by a cell or two relative to other rows, per T023's recorded
  acceptance — not a defect to chase; narrowing the terminal toward the 80×15 floor drops session
  name first, then window:pane, while title and path stay visible, elided, until the floor is
  reached (SC-005). State the result explicitly when reporting the work.

**Checkpoint**: Columns stay aligned and degrade in a defined priority order under the width the
always-visible preview leaves the list — Story 3 ships independently. Its full practical value is
realised once Story 2's narrower width actually exists in a running popup, but its own mechanics
do not depend on Story 2 having been built (spec.md's own "Why this priority" for Story 3 makes
this same distinction).

---

## Phase 6: User Story 4 — One session reads as one block (Priority: P4)

**Goal**: Entries belonging to the same session visually read as a single group, separated from
other sessions by visible space, independent of the sort order producing them.

**Independent Test**: Populate the overview with agents spread across at least three sessions,
several sessions having more than one agent, and confirm a viewer can correctly count the
sessions and group the entries by eye, without reading the session name column (spec.md User
Story 4).

### Tests for User Story 4

- [x] T025 [P] [US4] **SUPERSEDED** (remediation 2026-09-23): Write a failing test at `tests/cases/group-rows.sh` asserting `group_rows`:
  reading already-`order_rows`-ordered eight-field rows on standard input, it writes them back
  out unchanged, with one Spacer Row (`pane_ref` = `#spacer:<session>`, data-model.md) inserted
  immediately before the first row of every Session Group after the first. This implementation was
  subsequently removed during remediation; the test file is removed with it.

### Implementation for User Story 4

- [x] T026 [US4] **SUPERSEDED** (remediation 2026-09-23): Implement `group_rows` in `scripts/lib.sh` to make T025 pass.
  This function was subsequently removed during remediation (see `scripts/lib.sh`'s own `group_rows — REMOVED` comment).
- [x] T027 [US4] **SUPERSEDED** (remediation 2026-09-23): Extend `scripts/list-agents.sh`'s pipeline (T006) to pipe
  `order_rows`'s output through `group_rows` before it reaches `render_display`. This step was subsequently removed
  during remediation (group_rows is gone; `order_rows` now pipes directly into `render_display`).
- [x] T028 [US4] **SUPERSEDED** (remediation 2026-09-23): Extend `render_display` to handle Spacer Rows.
  Spacer Rows were subsequently removed during remediation along with the `group_rows` function that produced them.
- [x] T029 [P] [US4] **SUPERSEDED** (remediation 2026-09-23): Add a selection guard to `scripts/popup.sh` to reject
  Spacer Row selections. This guard was subsequently removed during remediation along with Spacer Rows themselves.
- [ ] T030 [US4] Verify in a live session against the Story 4 checks in
  `specs/002-popup-visual-redesign/quickstart.md`: agents across at least three sessions read as
  visually separated blocks without reading the session column (SC-004); a session with exactly
  one agent still reads as its own group; entries re-ordered by a refresh still group correctly;
  landing the cursor on a blank spacer line (reachable by the up/down arrow keys) and pressing
  Enter is a no-op — no pane switch, no error, the popup stays open exactly as if Escape had been
  pressed. State the result explicitly when reporting the work.

**Checkpoint**: Sessions read as visually distinct blocks, and selecting a spacer is inert —
Story 4 ships independently.

---

## Phase 7: User Story 5 — A popup that belongs in the user's own colour scheme (Priority: P5)

**Goal**: The popup's border, header, footer, selection highlight and every status colour are
drawn from the terminal's own palette, and the border carries a live working/waiting count.

**Independent Test**: Switch the terminal's colour theme and reopen the popup; confirm every
colour used anywhere in it, including the border, header, footer, selection highlight, and status
glyphs, has changed to match the new theme without any change to the plugin's own configuration
(spec.md User Story 5).

### Tests for User Story 5

- [x] T031 [P] [US5] Write a failing test at `tests/cases/summarize-counts.sh` asserting
  `summarize_counts`: given Agent Instance rows (no Spacer Rows) in a mix of the three states, it
  writes exactly one line, `#counts\t<n_working>\t<n_waiting>`, with the correct counts, including
  the zero-agents case (data half of FR-014). Confirm it fails before T033.
- [x] T032 [P] [US5] Write a failing test at `tests/cases/cache-metadata-guard.sh` — a new file;
  `tests/cases/cache-roundtrip.sh` is an existing 001 test file and must not be edited — asserting
  `read_cache` skips a line whose first tab-separated field begins with `#`, treating it as
  metadata rather than a malformed pane record, while every real record around it is read
  unaffected (contracts/interfaces.md section 3). Confirm it fails before T034.

### Implementation for User Story 5

- [x] T033 [US5] Implement `summarize_counts` in `scripts/lib.sh` to make T031 pass.
- [x] T034 [US5] Add the guard clause to `read_cache` in `scripts/lib.sh` to make T032 pass: a
  line whose first field begins with `#` is metadata, skipped exactly like an already-tolerated
  unparseable line. Confirm every existing test case in `tests/cases/` — in particular
  `cache-roundtrip.sh` — still passes unmodified, since no realistic `pane_ref` could ever begin
  with `#` (contracts/interfaces.md section 3).
- [x] T035 [US5] Extend `scripts/list-agents.sh` to compute `#counts\t<n_working>\t<n_waiting>`
  via `summarize_counts` (T033) from the same Agent Instance rows it already classifies this
  tick — before `group_rows` (T027) inserts any Spacer Row, since a spacer carries no state to
  count — and prepend that line, via `write_cache`, ahead of the per-pane records already
  written every tick. This adds no `tmux capture-pane` call: the counts come from classification
  work this script already performs for the rows themselves (research.md R10, FR-018).
- [x] T036 [US5] Record, for the owner, the native-versus-fzf-drawn border trade-off research.md
  R3 already identified — a decision task, not an implementation task. This repository's own
  tmux server reports `pane-border-status off` (`tmux show-options -g pane-border-status`), which
  means a native tmux popup border's label would never be visible on it, silently failing
  FR-014's "the border MUST carry a live summary." T037 below trades away inheriting tmux's own
  `popup-border-style` — the literal mechanism this story's own framing asks for — in favour of
  an fzf-drawn `--border` whose label is guaranteed visible regardless of that setting. State
  whether the owner accepts this trade or would rather keep the native border and accept that the
  count may not show unless `pane-border-status` is turned on, before or alongside T037.
- [x] T037 [US5] Extend `scripts/popup.sh`'s fzf invocation with `--border` (per T036's recorded
  decision) and complete the `--color` spec T012 started: add `bg+` (left at a named colour, not
  `-1`, so the `--highlight-line` selection bar from T038 stays visible), `gutter:-1` (so the
  blank single-line gutter strip a Spacer Row would otherwise paint does not appear as a stray
  coloured bar — visually meaningful once Story 4's spacers exist, per research.md R2), `border`,
  `label`, `header`, and `footer` — every role named against the sixteen base ANSI colours or the
  default value `-1` only, never a hex or 256-colour index, so every colour in the popup's chrome
  is drawn from the terminal's own palette (FR-003).
- [x] T038 [US5] Add `--highlight-line` to `scripts/popup.sh`'s fzf invocation, so the selected
  row's highlight covers its full width rather than only its text (FR-007) — confirmed in fzf's
  own `--help` text to do exactly this, with no caveat attached (research.md R7).
- [x] T039 [US5] Wire the live border-label count into `scripts/popup.sh`: give `--border-label`
  an initial value read from the cache file's `#counts` line (T035), via the same pre-fetch
  `list-agents.sh` call already made for the "no agents running" check; extend the `every(1)`
  bind from `reload-sync(…)` alone to `reload-sync(…)+transform-border-label(…)`, the second
  action reading that same cache file's first line only after `reload-sync`'s own synchronous
  behaviour guarantees it has already been rewritten this tick (FR-014, research.md R10). Confirm
  the border, header and footer each remain a single line (FR-019) — no new chrome row is added.
- [x] T040 [US5] Reconcile the claim in `specs/001-agent-status-popup/spec.md` that this feature
  now contradicts. `spec.md`'s FR-005 (this feature) states it "supersedes FR-010 of
  `specs/001-agent-status-popup/spec.md`, which stated the preview appears only when the user
  requests it; that requirement no longer holds." Edit only that one FR-010 sentence in
  `specs/001-agent-status-popup/spec.md` to note it has been superseded by
  `specs/002-popup-visual-redesign/spec.md`'s FR-005 — do not rewrite that document wholesale,
  and do not touch any other requirement, scenario, or historical record of what 001 delivered.
- [ ] T041 [US5] Verify in a live session against the Story 5 checks in
  `specs/002-popup-visual-redesign/quickstart.md`: switch the terminal's colour theme and reopen
  the popup, confirming border, header, footer, selection highlight and status colours all
  change with no plugin configuration change; confirm the border shows a live working/waiting
  count that updates within about a second of an agent starting or stopping while the popup
  stays open, without reopening it; confirm a selected row's highlight spans its full width, not
  only its text. Also run the R3 glue check: confirm the border's label appears regardless of
  this session's own `pane-border-status` setting. State the result explicitly when reporting
  the work.

**Checkpoint**: Every colour in the popup, including the live border count, tracks the
terminal's own theme — Story 5, and all five user stories, are independently functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: The guarantees that span every story, re-verified specifically against this
feature's own changes rather than assumed unchanged.

- [x] T042 [P] Verify FR-015's graceful degradation: on a terminal limited to sixteen colours or
  with no true-colour support, confirm the status roles (T009/T010) and the selection highlight
  (T037/T038) remain distinguishable from one another rather than misrendering. This is expected
  to already hold, because every colour this feature adds is named against the base sixteen ANSI
  colours rather than a 256-colour or hex value — this task confirms that design choice actually
  degrades gracefully rather than asserting it.
- [x] T043 Verify FR-017's no-harm guarantee, unchanged in kind from 001 but re-run against this
  feature's own new interactions: record an agent pane's content before and after a session with
  the redesigned popup open for a minute — filtering, moving the cursor across spacer rows
  (T026), toggling the preview (T014), and dismissing without selecting — and confirm the
  content and the agent's state are identical (SC-008,
  `specs/002-popup-visual-redesign/quickstart.md` "Verify the non-negotiables").
- [x] T044 Verify FR-018's refresh-speed guarantee: with a realistic number of agent panes open,
  confirm the popup still refreshes at least once per second and opening it does not feel slower
  than before this feature, checking specifically that `transform-border-label`'s read (T039) is
  a plain local file read added to an existing tick, not a second round of `tmux capture-pane`
  calls (SC-006, research.md R10).
- [x] T045 [P] Confirm `tests/run.sh` still passes with no tmux server reachable and no fzf on
  `PATH`, and that every pre-existing test case continues to pass unmodified — in particular that
  `filter_valid_rows`, `render_row`, `order_rows`, `waiting_matched`, `classify_state`, and
  `write_cache` are byte-for-byte unchanged, per contracts/interfaces.md section 3's explicit
  guarantee that none of this feature's new functions alters their inputs or outputs.
- [x] T046 Run the whole of `specs/002-popup-visual-redesign/quickstart.md` end to end, including
  every check under "Verify the fzf-specific mechanics research.md flagged as glue" not already
  covered by an individual story's own live-session task, and record which checks were automated
  and which were manual, as Constitution Principle IV requires of every completed change.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies. Starts immediately.
- **Foundational (Phase 2)**: Depends on Setup only loosely (T001 is a documentation check, not a
  code prerequisite); blocks every user story regardless.
- **User Story 1 (Phase 3)**: Depends on Foundational only.
- **User Story 2 (Phase 4)**: Depends on Foundational only. Independent of Stories 1, 3, 4 and 5.
- **User Story 3 (Phase 5)**: Depends on Foundational only for its own mechanics. Its practical
  value is fully realised once Story 2's narrower width exists in a running popup (spec.md's own
  "Why this priority" for Story 3 makes this same value-versus-build distinction), but nothing in
  Phase 5 requires Phase 4 to have landed first.
- **User Story 4 (Phase 6)**: Depends on Foundational only. Independent of Stories 1, 2, 3 and 5.
- **User Story 5 (Phase 7)**: Depends on Foundational, and on User Story 1 having already added
  the `--color` flag to `scripts/popup.sh` (T012) — T037 extends that same flag's value rather
  than introducing it. This is the one genuine inter-story build dependency in this feature.
  Story 5's `gutter:-1` role (T037) is also more visually meaningful once Story 4's spacer rows
  exist, but does not require Phase 6 to have landed first.
- **Polish (Phase 8)**: Depends on whichever stories were taken; T042-T046 as written assume all
  five.

### Within Each User Story

- Tests, where a phase has them, are written first and must fail before the implementation that
  satisfies them.
- Pure functions in `scripts/lib.sh` come before the `scripts/list-agents.sh` and
  `scripts/popup.sh` changes that call them.
- `render_display` is extended, never rewritten, by each story that touches it (Foundational,
  then Stories 1, 3 and 4 in turn) — always after `order_rows`, and after `group_rows` once
  Story 4 exists, per the ordering constraint T006/T027 state explicitly.
- The live-session check closes each story, and its result is stated when the work is reported.

### Parallel Opportunities

- T002 and T004 in Foundational are independent test-writing tasks, as are their sibling pairs
  T018 with T019, and T031 with T032.
- T029 in User Story 4 touches `scripts/popup.sh` only and has no code dependency on `group_rows`'s
  own implementation (T026), only on the already-fixed `#spacer:` sentinel format, so it can
  proceed independently of T026-T028.
- T040 in User Story 5 edits `specs/001-agent-status-popup/spec.md`, a file nothing else in this
  feature touches, so it can proceed at any point independently of every other task in Phase 7.
- T042 and T045 in Polish are independent of everything else in that phase.
- Once Foundational lands, Stories 1, 2 and 4 have no build dependency on one another and can
  proceed in any order or at the same time; Story 3 can too, though its value is fuller once
  Story 2 exists; Story 5 needs Story 1's `--color` flag in place first (see above).

### Parallel Example: User Story 3

Once Foundational has landed, these two can be written at the same time because they touch
different files and neither depends on the other:

- Write the middle-elision test in `tests/cases/elide-middle.sh`
- Write the end-elision test in `tests/cases/elide-end.sh`

Their implementations, T020 and T021, both land in `scripts/lib.sh` and so are not parallel.

---

## Implementation Strategy

### Smallest Worthwhile First Increment

Setup (T001) plus Foundational (T002-T007) plus User Story 1 (T008-T013) is the smallest slice
that is both buildable on its own and actually changes what the user sees: activity state becomes
legible by glyph and colour at a glance, satisfying the complaint the owner named first ("not
beautiful") with the least amount of the rest of the redesign in motion. Story 2 (the always-on
preview) is arguably just as small in isolation, but Story 1 is judged the better first stop
because it is the story the owner explicitly named first and because it requires no change to how
much horizontal room the list has, unlike every story after it.

### Incremental Delivery

1. Setup and Foundational give the reshaped two-field pipeline every story extends.
2. Story 1 gives glyph-and-colour legibility. This is the MVP.
3. Story 2 gives the always-visible preview.
4. Story 3 gives aligned, sensibly-elided columns under the width Story 2 leaves the list.
5. Story 4 gives session grouping.
6. Story 5 gives the terminal-native colour scheme and the live border count, and depends on
   Story 1's `--color` flag already existing.
7. Polish converts the guarantees carried over from 001, and the new ones this feature adds, from
   intentions into checked facts.

### A Note on Sequencing

This is a single-maintainer plugin, so the parallel opportunities above are about which tasks can
be reordered freely, not about staffing. The constitution's second principle asks for changes
small enough to reason about in one sitting and reload into a live session immediately, and the
phases are cut to that size deliberately — the same reasoning `specs/001-agent-status-popup/tasks.md`
already applied to this codebase.

---

## Notes

- [P] marks tasks touching different files with no dependency on each other in flight.
- Every task names the file it changes, and cites the design document that constrains it.
- No task in this list adds a configuration option, a new file outside `tests/cases/`, or a new
  dependency — Simplicity First and the spec's own Assumptions rule all three out explicitly, and
  this list does not smuggle any of them back in.
- T023 and T036 are deliberately decision tasks, not implementation tasks: they exist so the
  owner's acceptance of a trade-off this design already made is recorded, not silently assumed.
- Commit after each task or logical group, in the small reversible steps the constitution's fifth
  principle requires.
- Stop at any checkpoint. Every checkpoint is a working, improved popup, just a smaller
  improvement than the one after it.

---

## Phase 9: Convergence

**Purpose**: Per this task list's own append-only convention — never rewrite, renumber or
reorder an existing task, never un-tick one, record a later change by appending a new entry —
this phase records what a UI defect fix made after this feature shipped did to tasks already
completed and ticked above, without editing any of them.

- [x] T047 [US4] [US5] T036, T037's `--border` addition, and T039's `--border-label`/
  `transform-border-label` wiring are since superseded (UI defect fix, owner direction,
  2026-09-23, `specs/003-three-pane-layout/tasks.md` T058/T054). `--border` was removed and
  tmux's own native popup border stands instead, after the fzf-drawn border produced a visible
  flash on open (T058). `--border-label` and the `transform-border-label` bind were separately
  removed entirely rather than fixed, after the label flickered visibly in use and the owner
  authorised removing it outright (T054). `summarize_counts` (T033) and the cache file's
  `#counts` line (T035) are unaffected by either change and remain in place — they are still
  computed and written every tick exactly as before; only the border's display of that data is
  gone. See `scripts/popup.sh`'s own comments and `specs/003-three-pane-layout/contracts/
  interfaces.md` section 2 for the fuller account. Traces to T036, T037, T039, above.
- [x] T048 [US5] T041's open live-session check asks to confirm the border shows a live
  working/waiting count that updates within about a second, and to run the R3 glue check
  confirming the border's label appears regardless of `pane-border-status`. Neither can be
  performed any longer: per T047, above, neither the fzf-drawn border nor the border-label
  mechanism these checks verify exists in the shipped code. The rest of T041 — confirming
  border/header/footer/selection/status colours track the terminal's own theme, and confirming
  the selected row's highlight spans its full width — remains valid and unaffected. Traces to
  T041, above.
- [x] T049 [US5] T037's `--color` spec — naming every role against the sixteen base ANSI colours
  or the default value `-1` only, never a hex or 256-colour index, per FR-003 — is since
  superseded (owner direction, 2026-09-24, `scripts/popup.sh`'s own "OWNER'S PERSONAL FZF
  CONFIGURATION" comment; `research.md` R2's own since-superseded note records the same change).
  The owner supplied their own personal fzf colour configuration — the same one already used
  everywhere else they run fzf — and directed that it be reproduced exactly, so the popup matches
  that existing configuration. Several roles (`fg`, `hl`, `fg+`, `bg+`, `hl+`, `header`, `info`,
  `prompt`, `spinner`, `pointer`, `marker`) are now set to the owner's own explicit colour values
  rather than the sixteen base ANSI colours or `-1`. `gutter` and `border` are unaffected and
  remain at `-1`, this plugin's own original choice, since the owner's theme does not name either.
  Traces to T037, above.
