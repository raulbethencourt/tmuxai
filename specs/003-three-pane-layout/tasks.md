---

description: "Task list template for feature implementation"
---

# Tasks: Three-Region Popup Layout

**Input**: Design documents from `/specs/003-three-pane-layout/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/interfaces.md, quickstart.md

**Tests**: Test tasks are included, but deliberately only for logic that runs without tmux, fzf or
git. The constitution's Principle IV requires automated tests for tmux/fzf-independent logic and
permits a declared manual check for glue that cannot run without a live server, a live fzf process
or a live git subprocess. Three new pure functions this feature adds to `scripts/lib.sh` —
`format_duration`, `parse_git_status`, `render_info` — are all fixture-testable with no tmux, fzf
or git binary reachable (research.md R7), so each gets a failing test before its implementation.
`render_display`'s rewritten body (research.md R6) is exercised by the existing runner too, but its
two existing test files assert the *previous* five-column contract and will fail once the rewrite
lands — that rewrite, and the test-file changes it requires, are gated behind an explicit owner
decision (T001) placed first in this list, per this project's rule that existing test files are
immutable without the owner's explicit confirmation. Everything that touches tmux, git as a live
subprocess, or fzf's own preview-refresh timing — the region proportions, the composed preview
region, the boundary rule's visibility, colour, and anything reading a real working directory's git
status — is glue, verified by hand per `quickstart.md`, exactly the split Principle IV draws. Do not
write a test that mocks tmux, fzf or git to claim coverage of the layout split, the rule, or a live
git lookup; that coverage is the live-session task at the end of each phase.

**Organization**: Tasks are grouped by the four user stories `spec.md` defines, in priority order,
so each story can be implemented, tested and delivered as a complete increment to the popup
independently of whichever stories come after it. Three decisions this plan recorded in writing but
did not presume the owner had granted — a test-file rewrite and two constitutional tensions (a new
runtime dependency, a second cache file) — are each their own task, placed first, before any task
that depends on them.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on another task in flight)
- **[Story]**: Which user story this task belongs to (Setup and Polish tasks carry no story label)
- Exact file paths appear in every task description

## Path Conventions

Paths are relative to the repository root, matching the Source Code layout in
`specs/003-three-pane-layout/plan.md`: this feature's whole footprint is inside `scripts/lib.sh`,
`scripts/popup.sh` and `scripts/preview.sh`, plus new test cases and fixtures under `tests/cases/`
and `tests/fixtures/`. `scripts/list-agents.sh`, `tmuxai.tmux` and `uninstall.tmux` are untouched.
One new runtime state file, `git-status.tsv`, is written by `scripts/preview.sh` into the existing
cache directory at run time — it is not a repository file and no task below creates it as one. No
existing file under `specs/001-agent-status-popup/`, `specs/002-popup-visual-redesign/`, `scripts/`
(beyond the three named above), or `tests/` is touched, with exactly two named exceptions, both
gated behind T001's decision: `tests/cases/render-display.sh` and
`tests/cases/render-display-extensions.sh`. No separate Foundational phase is used: unlike
`specs/002-popup-visual-redesign/tasks.md`, this feature has no single shared pipeline reshape that
blocks every story at once — each story's own code lives in a distinct file or distinct function,
and the only genuine shared prerequisites are the three decisions in Setup below.

---

## Phase 1: Setup — Decisions Required Before Implementation

**Purpose**: Three tensions this plan argued in writing rather than assumed away — one blocking
test-file question, two constitutional trade-offs — each need the owner's explicit ratification
before the task that depends on them proceeds. None of these tasks change any code.

- [x] T001 [P] Record and obtain the owner's explicit decision on rewriting
  `tests/cases/render-display.sh` and `tests/cases/render-display-extensions.sh` in place, per this
  project's rule that existing test files are immutable without the owner's explicit agreement
  (research.md R6/R8, plan.md's Constitution Check, quickstart.md's "Run the tests" section). Both
  files currently assert `render_display`'s five-column contract from
  `specs/002-popup-visual-redesign`, and FR-003 makes both assertions false once the rewrite lands:
  `render-display.sh`'s `row_a_display_has_title`/`row_b_display_has_title` assertions require a
  title inside the `display` field, which becomes false unconditionally once the list carries only a
  glyph and a session name; `render-display-extensions.sh`'s entire Part A is the column-priority-drop
  mechanism (session dropped before window:pane, both before title/path) that FR-003 deletes
  outright, and even Part B (Spacer Row rendering, which does survive this feature unchanged) reuses
  width thresholds (`_pri_width_generous`, `_pri_width_narrowest`) that Part A's own binary search
  derives, so the whole file needs rewriting, not only Part A. Record the outcome in
  `specs/003-three-pane-layout/research.md`'s "Notes for the owner" item 2. Gates T008-T011 below;
  do not start those tasks until this one is resolved.

  **Decision**: Authorised. The owner has agreed to rewrite both `tests/cases/render-display.sh` and
  `tests/cases/render-display-extensions.sh` in place, re-pointing their assertions at the contract
  that now holds rather than discarding either file wholesale — every part that remains valid under
  the new contract is kept: the Spacer Row case, the no-severed-escape checks, and the
  styling-closed checks all survive unchanged. Nothing is to be deleted outright. This authorisation
  is scoped exactly to these two named files and to this rewrite; it does not extend to any other
  test.
- [x] T002 [P] Record and obtain the owner's explicit ratification of `git` as this plugin's first
  runtime dependency beyond tmux, fzf and a POSIX/bash shell (`specs/003-three-pane-layout/plan.md`'s
  Complexity Tracking table and its Technical Context "New dependency, recorded per Principle III"
  paragraph; Constitution Principle III's "requires recording in this repository what it buys and why
  tmux alone is insufficient"). No tmux primitive exposes a working tree's git branch or dirty
  status, so FR-007's git fields cannot be produced without it; its absence degrades to the "not
  available" text FR-010 requires rather than breaking the popup. Record the outcome in
  `specs/003-three-pane-layout/plan.md`'s Complexity Tracking table. Gates T016, T018, T020 below
  (User Story 3); do not start those tasks until this one is resolved.

  **Decision**: Ratified. `git` is accepted as this plugin's first runtime dependency beyond tmux,
  fzf and a shell. This follows from the owner's own choice to include git branch and dirty-state
  information in the information area — the dependency is a consequence of a requirement the owner
  selected, not an implementation convenience.
- [x] T003 [P] Record and obtain the owner's explicit ratification of a second cache file,
  `git-status.tsv`, alongside the existing `state.tsv` (`specs/003-three-pane-layout/plan.md`'s
  Complexity Tracking table; research.md R4's argument for why this case differs from
  `specs/002-popup-visual-redesign`'s own R10 "one file" precedent: `state.tsv` is rewritten whole,
  every tick, by `scripts/list-agents.sh`, with no knowledge that a git memo line might exist, so
  folding the memo into it would let the very next tick silently discard `scripts/preview.sh`'s own
  write — a real race, not a style preference). Record the outcome in
  `specs/003-three-pane-layout/research.md`'s "Notes for the owner" item 1. Gates T018 and T020
  below (User Story 3); do not start those tasks until this one is resolved.

  **Decision**: Allowed. The second cache file, `git-status.tsv`, is accepted alongside the existing
  `state.tsv`. The reason accepted is the one the plan itself argued: the two files have different
  writers running on different schedules, so combining them would create a genuine race, not merely
  be untidy — `state.tsv` is rewritten whole, every tick, by `scripts/list-agents.sh`, with no
  knowledge that a git memo line might exist, and folding the memo into it would let the very next
  tick silently discard `scripts/preview.sh`'s own write. This reasoning is recorded alongside the
  decision because it differs from `specs/002-popup-visual-redesign`'s own deliberate one-file
  choice, and a future reader comparing the two needs to see why the cases differ.

**Checkpoint**: The three tensions this plan recorded in writing — a test-file rewrite, a new
runtime dependency, and a second state file — are each explicitly ratified or rejected by the owner
before any task that depends on them proceeds. User Story 1 below needs none of them and may start
immediately, in parallel with this phase.

---

## Phase 2: User Story 1 — A popup divided into a list, a detail area, and a preview (Priority: P1) 🎯 MVP

**Goal**: The popup's three regions exist and are visibly separated — a narrower list on the left,
and to its right a shorter information strip above a taller preview, with a visible boundary between
them — and hold their shape across repeated automatic refreshes, before any of the three regions'
real content is considered.

**Independent Test**: Open the popup with at least one agent running and, independent of what each
region contains, confirm three regions are visible — a narrower list on the left, and to its right a
shorter area above a taller one — each separated from its neighbours by a visible boundary, and
confirm the same three regions and boundaries are still present after several automatic refreshes
(spec.md User Story 1).

This story is layout geometry and fzf/tmux glue — nothing it adds is a pure, tmux/fzf-independent
function, so it has no automated test tasks (quickstart.md: "the layout geometry, the composed
preview region... cannot be tested by the existing runner").

### Implementation for User Story 1

- [x] T004 [US1] Add `--preview-window right,70%` to `scripts/popup.sh`'s fzf invocation, an explicit
  split replacing fzf's own default (`right,50%`) that 002's own research.md R4 deliberately used —
  that condition no longer holds now that FR-001 fixes a ratio (research.md R9). In the same edit,
  recompute `scripts/popup.sh`'s `_tmuxai_initial_list_width` from
  `_tmuxai_initial_popup_cols / 2 - overhead` (assuming a 50/50 split) to
  `_tmuxai_initial_popup_cols * 30 / 100 - overhead` (assuming the new 30/70 split) — the same
  self-correcting-within-one-tick approximation already in place, now approximating a different ratio
  (contracts/interfaces.md section 2). No new bind and no new flag beyond `--preview-window` is added
  (Principle I: no configuration surface for the region proportions).
- [x] T005 [US1] Update the 80×15 floor's comment in `scripts/popup.sh`, which currently justifies the
  floor by naming "agent, session, window, pane, title, and path" as the list's own columns —
  language FR-003 makes stale, since none of those remain list columns once User Story 2 lands.
  Rewrite the comment to name the new two-field list and the information area's own needs; the
  numeric floor (80×15) itself is unchanged (research.md R9's explicit flag that this is a
  documentation fix, not a behavioural change).
- [x] T006 [P] [US1] Restructure `scripts/preview.sh` into a composed stream, in this fixed order:
  an information-area block sized to roughly 20% of `$FZF_PREVIEW_LINES` (clamped to zero, never
  negative), then a one-line rule spanning `$FZF_PREVIEW_COLUMNS` (FR-002, drawn by
  `scripts/preview.sh` itself, since no fzf mechanism draws a boundary inside a single preview
  window), then the existing pane-content body, unchanged in every other respect
  (data-model.md's Layout Region, contracts/interfaces.md section 4). For this story the
  information-area block is a placeholder — the real Agent Detail content is User Story 3's own work
  — emit it as blank lines padded to `$FZF_PREVIEW_COLUMNS`, so the region and its boundary are
  visible before any content fills them in, matching spec.md's own framing of this story as "the
  frame everything else in this feature fills in." Do not add a preview-body line-count computation:
  fzf's own display clips whatever does not fit below the rule, so the composed stream's ordering
  alone is what keeps the information area and rule visible regardless of how long the preview body
  is (research.md R10's last bullet). This task has no code dependency on T004/T005 (different file)
  and may proceed in parallel with them.
- [ ] T007 [US1] Verify in a live session against the Story 1 checks in
  `specs/003-three-pane-layout/quickstart.md`: confirm a narrower list sits on the left and a wider
  area sits on the right; confirm that wider area is itself split, a shorter strip above a taller
  one, with the rule from T006 visible between them; leave the popup open through several `every(1)`
  reloads (a few seconds, untouched) and confirm all three regions and both boundaries are still
  exactly where they were (SC-001). Requires T004-T006 all landed first. State the result explicitly
  when reporting the work.

**Checkpoint**: The three-region frame exists and holds its shape across refreshes — Story 1 ships
as a complete, if still content-empty, improvement on its own.

---

## Phase 3: User Story 2 — A list that shows only what identifies an entry and its state (Priority: P2)

**Goal**: Every row in the list shows exactly the status glyph, the session name, and the project
label where one applies, and nothing else, regardless of the terminal's width.

*Amended 2026-11-03 (owner decision, FR-003 as amended in `spec.md`)*: the project label was added to
the row. T008, T009 and T010 below are complete against the earlier two-field contract and are not
reopened by this note; the label's rendering, width priority and dimmed styling are recorded as
T081 to T085, below (added 2026-11-03 as completed work).

**Independent Test**: With several agents running, some sharing a session, confirm every row in the
list shows exactly the status glyph, the session name, and the project label where one applies, and
nothing else, and that this holds regardless of how long the session name is or how narrow the list
becomes (spec.md User Story 2).

### Tests for User Story 2 (gated by T001) ⚠️

> **Do not start T008 or T009 until T001 is resolved and the owner has agreed to the rewrite.**

- [x] T008 [P] [US2] Once T001 is resolved, rewrite `tests/cases/render-display.sh` in place to
  assert the new two-field contract (contracts/interfaces.md section 3): `pane_ref` (column 1) still
  passes through byte-identical under every input, since every later story's cursor tracking, preview
  binding and jump depend on it surviving untouched; `display` (column 2) contains only the status
  glyph and the (possibly `elide_end`-elided) session name, never a title, working directory, pane
  index or window locator, regardless of width (FR-003); the glyph is reserved first — exactly
  `cell_width(glyph) + 1` for the glyph and one separating space — and the session name receives
  whatever width remains, elided or reduced to zero, before the glyph is ever touched (FR-004/FR-005);
  the existing tolerant-`WIDTH` fallback (absent/zero/negative/non-numeric) and the
  no-severed-escape/styling-closed properties this file already asserts (measuring or truncating a
  string containing escape sequences severs them and drops the trailing reset that closes colour —
  the defect this file's own header records as already found and fixed once in this function) are
  kept, asserted against the new content shape. Confirm the rewritten test fails against the current
  `render_display` before T010.
- [x] T009 [P] [US2] Once T001 is resolved, rewrite `tests/cases/render-display-extensions.sh` in
  place: Part A's column-priority-drop assertions (session vs window:pane vs title/path) are removed
  entirely, since none of those fields are ever assembled into the list row again (research.md R6) —
  replace them with an assertion that the session name alone is elided (`elide_end`) as `WIDTH`
  narrows, down to a `WIDTH` of 1 where the status glyph alone survives (the same invariant the
  current file already proves at its narrowest width: "`render_display`'s output at width 1 equals
  `status_render`'s own output"). Part B (Spacer Row rendering) is kept, since a spacer still renders
  as a blank line padded to `WIDTH` under the new contract, unchanged — rederive its two width
  fixtures from the new Part A rather than reusing `_pri_width_session_dropped`/
  `_pri_width_winpane_dropped`, which no longer apply once Part A's own binary search targets session
  elision instead of column dropping. Confirm the rewritten test fails against the current
  `render_display` before T010.

### Implementation for User Story 2

- [x] T010 [US2] Rewrite `render_display`'s body in `scripts/lib.sh` to make T008/T009 pass
  (research.md R6, contracts/interfaces.md section 3): delete the four-candidate assembly and the
  reserved-budget title/path split entirely; reserve `cell_width(glyph) + 1` for the glyph and one
  separating space, then call `elide_end` on the session name with whatever budget remains, down to
  zero. The function's name, its output shape (`pane_ref` then `display`, two tab-separated fields,
  with `pane_ref` passed through byte-identical since selection depends on it), its Spacer Row
  handling, and its tolerant-`WIDTH` contract are all unchanged — only the body's assembly logic
  changes. Fit the assembled text to `WIDTH` on its plain form before `status_render`'s SGR wrapping
  is spliced back onto the front, exactly as today: colour must be applied only after the text has
  been measured and fitted, never before, because measuring or truncating a string that already
  contains escape sequences severs them and loses the reset that closes colour — a defect this exact
  function already had once and was fixed for; do not reintroduce it by reordering styling ahead of
  fitting.
- [ ] T011 [US2] Verify in a live session against the Story 2 checks in
  `specs/003-three-pane-layout/quickstart.md`: with several agents running, some sharing a session,
  confirm every row shows exactly the activity glyph, the session name and the dimmed project label
  (where one applies) and nothing else — no title, no path, no window:pane locator; narrow the terminal toward the popup's own floor and
  confirm the glyph stays legible with the session name shortening (never wrapping, never overflowing
  into the information area) as the only thing that gives way (SC-005). State the result explicitly
  when reporting the work.

- [x] T081 [US2] Write the project-label tests as RED tests (FR-003 as amended 2026-11-03), in five
  new files under `tests/cases/`: `render-display-project-label-contract.sh` (two-field row with
  `pane_ref` untouched, the label dimmed and styling closed, no severed escape, exact visible width
  at wide and narrow widths, `NO_COLOR` still showing the label without escapes, a hostile path's
  escape bytes never reaching the output raw, and the title, window and pane absent from `display`);
  `render-display-project-label-derivation.sh` (repository-root name from a subdirectory and from the
  root, the subdirectory's own name not used, last component for a plain directory with or without a
  trailing slash, no label for an empty path, the label omitted when it equals the session name);
  `render-display-project-label-width.sh` (the label takes only the width left after the session name
  and one separator, is elided at its end, is dropped when it cannot fit, and at every width from 1
  to 45 the visible width is exact and the row is byte-identical to a row with no path where the
  session alone fills it); `render-display-project-label-hostile-root.sh` (a symlink into a repository
  whose root name carries a newline, a tab and an ESC byte still yields one line, two fields, the
  original `pane_ref`, no stray escape and an exact visible width); and
  `render-display-project-label-nonutf8.sh` (under `LC_ALL=C` the visible width is exact at every
  width from 1 to 40, and the label is omitted where an ellipsis plus one character cannot fit).
  Traces to `contracts/interfaces.md` section 3 and `data-model.md`'s List Row.
- [x] T082 [US2] Implement the project label in `scripts/lib.sh` to make T081's tests pass:
  `_tmuxai_project_label_into OUT PATH IS_UTF8` (repository root name via
  `git rev-parse --show-toplevel`, else the path's own last component; no label for a relative path)
  and the label branch of `render_display`, which reads the working directory from the row's eighth
  field, reserves the label's room after the session name and one separator, elides it with the
  locale's ellipsis, and applies its dimmed styling only after the text has been fitted. Git is called
  once per distinct directory per render pass, cached in a local map for that pass only. Measured
  2026-11-03: about 3 ms of label overhead for 20 rows sharing one repository directory (0.111 s
  against 0.108 s for the whole call); twenty distinct directories were not measured at the time (measured later, see T086). Traces to
  `contracts/interfaces.md` section 3 and `data-model.md`'s Project label row.
- [x] T083 [US2] Review fixes to the label lookup in `scripts/lib.sh`: the git call runs with
  `-c core.fsmonitor=` and `-c core.hooksPath=/dev/null` and with inherited `GIT_DIR`,
  `GIT_WORK_TREE` and `GIT_COMMON_DIR` cleared, hardened the same way as `scripts/preview.sh`'s
  repository-root lookup; a failed or refused lookup falls back to the directory's own name rather than
  producing an error; and the derived label is sanitised before it is rendered, because a repository's
  root name is not sanitised upstream. Traces to `contracts/interfaces.md` section 3 and the
  pure-functions section's sanitisation rule.
- [x] T084 [US2] Owner-authorised test change: `tests/cases/render-display-hostile-fields.sh`'s fixture
  path was emptied, so that file tests only its hostile session field, and the label's hostile-root
  coverage now lives in T081's `render-display-project-label-hostile-root.sh`. The owner authorised
  this change.
- [x] T085 [US2] Live check by the owner, 2026-11-03: the owner confirmed the project label visually
  in a live popup session. This records the label's own check only; T011's broader list check
  remains as written above.
- [x] T086 [US2] Security-audit fix to the git repository-root lookup in `_tmuxai_project_label_into`
  (`scripts/lib.sh`), recorded 2026-11-03. The lookup had no time limit: a named pipe planted as
  `.git/HEAD` or `.git/config` in the pane's directory or an ancestor blocked git and froze the popup
  list, which reloads every second. The lookup now runs under `timeout -k 0.1 0.5` (0.5 s limit,
  SIGKILL 0.1 s later) and falls back to the directory's own last component on timeout or failure.
  The separate directory-existence check was removed, since it could block on a dead network mount.
  Without timeout(1), the git lookup is skipped and the directory name is used. A poisoned pane costs
  at most about 0.6 s per reload, and several add up. Regression test:
  `tests/cases/render-display-project-label-fifo-git.sh`. Measured 2026-11-03 by the reviewer for 20
  distinct repository directories: about 29 ms extra per render pass over a baseline of about 103 ms
  (about 130 ms total in the security audit). Traces to `contracts/interfaces.md` section 3 and
  `data-model.md`'s Project label row.

**Checkpoint**: The list carries only glyph, session name and project label, at every width — Story 2 ships
independently, though it cannot start until T001 is resolved.

---

## Phase 4: User Story 3 — Everything about the selected agent, in one place (Priority: P3)

**Goal**: Moving the selection updates the information area with the selected agent's name;
session/window/pane location; full working directory and pane title; current state in words plus how
long it has held that state; git branch and dirty status when available; and the pane's own process
id and reported command.

**Independent Test**: Select entries whose working directories differ in git status — one a clean
repository, one with uncommitted changes, one not a repository at all — and confirm the information
area shows every field named above for each, updates the moment the selection moves, and states
plainly when git information is not available rather than leaving a field blank (spec.md User
Story 3).

### Tests for User Story 3 ⚠️

- [x] T012 [P] [US3] Write a failing test at `tests/cases/format-duration.sh` asserting
  `format_duration SECONDS` (contracts/interfaces.md section 3): a short, human-readable string for
  each of 0 seconds, a sub-minute value, an exact minute boundary, and an hour-plus value
  (quickstart.md's named case list) — the exact wording and unit thresholds chosen are this test's
  own to fix, per contracts/interfaces.md section 3's "any reasonable, testable scheme satisfies
  FR-008" allowance, not a value pinned by the spec itself; and a negative, empty or non-numeric input
  degrades to a fixed placeholder rather than erroring, the same tolerant convention
  `render_display`'s own `WIDTH` argument already established. Confirm it fails before T015.
- [x] T013 [P] [US3] Add two new fixture files, `tests/fixtures/git-status-clean.txt` (a recorded
  `git status --porcelain --branch` sample: a `## <branch>...<upstream>` header line alone, no
  changed-path lines beneath it) and `tests/fixtures/git-status-dirty.txt` (the same header line
  followed by at least one `XY <path>` change line) — new files, never touching
  `tests/fixtures/pane-active.txt`, `tests/fixtures/pane-quiet.txt` or `tests/fixtures/panes-mixed.txt`
  (plan.md's Project Structure). Then write a failing test at `tests/cases/parse-git-status.sh`
  asserting `parse_git_status` (contracts/interfaces.md section 3): given the clean fixture on
  standard input, writes `branch\t0`; given the dirty fixture, writes `branch\t1`; given empty input
  on standard input (covering both "not a repository" and "git is not installed" uniformly, since
  both produce indistinguishable empty `git status` output, per FR-010), writes a fixed "not
  available" sentinel for `branch` with `dirty` empty. Confirm `parse_git_status` never needs a real
  `git` binary to pass this test — it only parses recorded text (research.md R7). Confirm it fails
  before T016.
- [x] T014 [P] [US3] Write a failing test at `tests/cases/render-info.sh` asserting
  `render_info WIDTH LINES NAME SESSION WINDOW PANE PATH TITLE STATE DURATION_SECONDS GIT_BRANCH
  GIT_DIRTY PID COMMAND` (contracts/interfaces.md section 3): at a generous width/lines budget, every
  field FR-007 lists appears in the output — name; session, window, pane; working directory; pane
  title; state in words together with `format_duration`'s rendering of `DURATION_SECONDS`; git branch
  and dirty status, or the "not available" sentinel as-is when `GIT_BRANCH` already carries it;
  process id and reported command, labelled as the pane's own per FR-011; at a narrow width, the
  working directory is shortened by `elide_middle` and the title, command and git branch text are
  shortened by `elide_end`, each keeping the part a user would actually recognise rather than being
  cut off arbitrarily (FR-012); the state glyph appears via `status_render`/
  `_tmuxai_status_glyph_plain`, satisfying FR-018's "identifiable by glyph shape... in both the list
  and the information area"; `LINES` is advisory only — `render_info` always emits its full fixed set
  of lines regardless of `LINES`'s value (research.md R10's last bullet). Assert every line is fit to
  `WIDTH` on plain text before any colour is applied — the same measure-before-style ordering
  `render_display` already enforces, load-bearing here too since this function's glyph line combines
  styled and plain text on one line. Confirm it fails before T017.

### Implementation for User Story 3

- [x] T015 [US3] Implement `format_duration` in `scripts/lib.sh` to make T012 pass.
- [x] T016 [US3] Once T002 is resolved and the owner has agreed to `git` as a runtime dependency,
  implement `parse_git_status` in `scripts/lib.sh` to make T013 pass (contracts/interfaces.md
  section 3): reads `git status --porcelain --branch`'s raw text on standard input only — this
  function never invokes `git` itself, which is what keeps it testable with no `git` binary reachable
  (research.md R7); the actual `git` invocation is T020's job, in `scripts/preview.sh`. Do not start
  this task until T002 is resolved.
- [x] T017 [US3] Implement `render_info` in `scripts/lib.sh` to make T014 pass (contracts/
  interfaces.md section 3): every argument is an already-resolved plain scalar; this function calls
  no tmux command and no git command of its own (research.md R5's gathering/formatting split). Pad or
  truncate every line to `WIDTH` the same way `render_display`'s own `_tmuxai_fit_width` already does
  — reused, not reimplemented — and, on the line combining the status glyph with `STATE` and
  `format_duration`'s output, fit the plain text to width before splicing `status_render`'s SGR
  wrapping onto the glyph, the same measure-before-style ordering T010 enforces for `render_display`
  and for the identical reason: styling a string before it is measured or truncated can sever an
  escape sequence and drop the reset that closes colour.
- [x] T018 [US3] Once T002 and T003 are both resolved and the owner has agreed to both, extend
  `scripts/preview.sh` to gather the seven metadata fields FR-007 needs beyond state/duration/git in
  one call — `tmux display-message -p -t "$pane_ref"
  '#{session_name}\t#{window_index}:#{window_name}\t#{pane_index}\t#{pane_current_path}\t
  #{pane_title}\t#{pane_current_command}\t#{pane_pid}'` (contracts/interfaces.md section 4) — one
  call, not one per field. An empty `session_name` in the result is the same "pane is gone" signal
  `scripts/popup.sh`'s own vanished-pane check already established (specs/002-popup-visual-redesign/
  tasks.md T030); check it before anything else is attempted in this function and, on that signal,
  write the single line `tmuxai: that pane is gone` for both the information area and the preview
  body, replacing the `capture-pane`-only vanished check T006's placeholder relied on (FR-014,
  research.md R10 — one combined check, not two independently-derived ones that could disagree). Do
  not start this task until T002 and T003 are both resolved.
- [x] T019 [US3] Extend `scripts/preview.sh` (T018) to compute state and its duration by reusing work
  it already does: pass the same captured pane content already obtained for the preview body through
  `waiting_matched` (with the agent name resolved from `#{pane_current_command}`, T018), call
  `read_cache` against the existing `state.tsv` for this `pane_ref`'s `changed_at`, and
  `classify_state` to produce the state value and elapsed-seconds duration — no additional `tmux
  capture-pane` call (research.md R5, data-model.md's Agent Detail). FR-008's "how long it has held
  its current state" figure advances automatically as a result, with no new bind of any kind: because
  `scripts/preview.sh` already re-runs on every `every(1)` tick regardless of selection (research.md
  R1), the elapsed-seconds value this task computes is simply fresher on every invocation, so the
  whole information area stays live for free.
- [x] T020 [US3] Once T002 and T003 are both resolved and the owner has agreed to both, implement the
  memo-gated git lookup in `scripts/preview.sh` (research.md R4, data-model.md's "Memoized Git
  Lookup"): on every invocation, compare `$1` against `git-status.tsv`'s `pane_ref` field in the
  user's cache directory (an absent file reads the same as "no memo yet"); when equal, reuse the
  file's `branch`/`dirty` fields with no subprocess started; when different, run `git -C "$path"
  status --porcelain --branch 2>/dev/null` exactly once, pipe its output through `parse_git_status`
  (T016), and replace the memo file's entire content with `pane_ref\tbranch\tdirty`. This is the only
  place in this feature `git` is invoked, and the memoisation here is load-bearing, not an
  optimisation: research.md R1 measured directly that fzf re-invokes the preview command on every
  `every(1)` reload tick, not only on selection change, so a `git` call placed unconditionally in this
  function would run once a second regardless of whether the user moved the cursor — exactly the cost
  FR-009 forbids. Do not start this task until T002 and T003 are both resolved.
- [x] T021 [US3] Extend `scripts/preview.sh` (T018-T020) to pass every gathered field to `render_info`
  (T017), sized to `$FZF_PREVIEW_COLUMNS` and however many lines fit within roughly 20% of
  `$FZF_PREVIEW_LINES`, replacing T006's blank-lines placeholder — the composed stream's ordering
  (information block, then rule, then preview body) from Story 1 is otherwise unchanged.
- [ ] T022 [US3] Verify in a live session against the Story 3 checks in
  `specs/003-three-pane-layout/quickstart.md`: select entries whose working directories differ in git
  status — one clean, one with uncommitted changes, one not a git repository at all — and confirm
  every FR-007 field is shown for each, updates the moment the selection moves to a different entry
  (not describing the previous one), and states plainly when git information is unavailable rather
  than leaving a blank field (SC-004); confirm the elapsed-time field keeps advancing as the popup
  refreshes rather than freezing at the moment of selection (FR-008); confirm the process id shown is
  visibly the pane's own PID by comparing it, by hand, against `tmux display-message -p -t <pane>
  '#{pane_pid}'`, and confirm it is not the same PID `ps` shows for the actual `claude`/`pi`/`opencode`
  process running inside that pane (FR-011, 001's own settled finding that these are never the same
  process). State the result explicitly when reporting the work.
- [ ] T023 [P] [US3] Verify in a live session, per `specs/003-three-pane-layout/quickstart.md`'s two
  glue checks research.md flagged as needing a real popup rather than a throwaway fzf session: with
  `git` available, select a repository-backed entry and leave it idle through several `every(1)`
  ticks, and confirm — via a `PATH`-shimmed `git` that logs each invocation before exec'ing the real
  `git` — that `git` runs exactly once, at selection time, not once per tick; then move the selection
  to a different repository and confirm exactly one more invocation happens, at the moment of that
  move. Separately, make `git` temporarily unreachable on `PATH` and reopen the popup: confirm the
  information area shows "not available" for the git fields on every entry while everything else —
  the list, the other information fields, the preview body, the once-a-second refresh — is completely
  unaffected (FR-010, Constitution Principle III's "degrade to one clear message rather than an error
  trace"). State the result explicitly when reporting the work.

**Checkpoint**: The information area shows every FR-007 field for the selected entry, with the git
lookup gated to at most once per selection change — Story 3 ships independently, though T002 and T003
must be resolved before T016/T018/T020 can start.

---

## Phase 5: User Story 4 — The preview keeps its place beneath the information area (Priority: P4)

**Goal**: The live preview of the selected agent's pane, already always visible since the prior
redesign, continues to appear the instant the popup opens and to follow the selection with no request
from the user, now filling the region beneath the information area rather than beside a full-height
list.

**Independent Test**: Open the popup with an entry selected that has produced pane output, confirm
the preview is visible immediately beneath the information area with no key pressed, move the
selection to a different entry, and confirm the preview updates to match (spec.md User Story 4).

This story adds no new mechanism of its own: Story 1's composed-stream ordering (T006) and Story 3's
own completion of that stream (T021) already deliver everything this story's acceptance scenarios
describe. Its work is entirely the live confirmation that nothing regressed in the move.

### Implementation for User Story 4

- [ ] T024 [US4] Verify in a live session against the Story 4 checks in
  `specs/003-three-pane-layout/quickstart.md`: open the popup with an entry selected that has
  produced pane output, confirm the preview is already visible beneath the information area with no
  key pressed (SC-003); move the selection to a different entry and confirm the preview updates to
  match, at the same time the information area above it does; select an entry that has produced no
  output at all and confirm the preview body specifically states there is nothing to show, while the
  information area above it still shows that entry's real metadata (name, location, state) rather
  than also going blank — the pane exists; only its content is empty, and those are different facts
  (FR-007's fields versus FR-013's "nothing to show" case). State the result explicitly when reporting
  the work.

**Checkpoint**: The preview's existing always-visible behaviour is confirmed unchanged now that it
sits beneath the information area — all four user stories are independently functional.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: The guarantees that span every story, re-verified specifically against this feature's
own changes rather than assumed unchanged.

- [ ] T025 [P] Verify the vanished-pane case (spec.md Edge Cases): select an entry, then close that
  exact pane (from a different client, or by killing it directly) before the next refresh lands, and
  confirm both the information area and the preview body report the pane is gone as one message, not
  two that could disagree (contracts/interfaces.md section 4, T018). Then move the cursor onto a
  blank Spacer Row (reachable by the up/down keys, unchanged from 002) and confirm the same "gone"
  message appears, re-confirming 002's own spacer/vanished-pane interaction now that the information
  area is new content sharing that same code path (quickstart.md "Verify the vanished-pane case").
- [ ] T026 [P] Verify FR-015's purely-observational guarantee: record an agent pane's content before
  and after a session with the redesigned popup open for a minute — selecting across entries with
  differing git status, leaving one selected and idle through several reloads, narrowing the
  terminal, dismissing without selecting — and confirm the content and the agent's state are
  identical throughout (quickstart.md "Verify the non-negotiables").
- [ ] T027 Verify FR-016's refresh-speed guarantee with the new per-tick cost accounted for, not
  merely asserted: with a realistic number of agent panes open and at least one repository-backed
  working directory selected and left idle, confirm the popup still refreshes at least once a second
  and does not feel slower than before this feature, cross-checking against T023's memo-suppression
  result — one new `tmux display-message` call per tick (T018) and a `git` call gated to at most once
  per selection change (T020) — rather than trusting the design on paper (quickstart.md, SC-006).
- [x] T028 [P] Confirm `tests/run.sh` still passes with no tmux server reachable, no fzf on `PATH`,
  and no `git` binary reachable, and that every pre-existing test case other than the two rewritten
  under T001's decision (T008/T009) continues to pass unmodified (contracts/interfaces.md section 3).
- [ ] T029 Run the whole of `specs/003-three-pane-layout/quickstart.md` end to end, including "It
  fails readably" (fzf unavailable; `git` absent with fzf and tmux both present) not already covered
  by an individual story's own live-session task, and record which checks were automated and which
  were manual, as Constitution Principle IV requires of every completed change.

T029 stays unchecked here because it asks for exactly this record, and the manual half of it has not
been performed. What has run is `tests/run.sh`'s thirty-three-case suite (Phase 14, T066), and it passes with no tmux server
reachable, no fuzzy finder on the executable search path, and no version-control binary reachable —
the automated half this feature's own Principle IV split promises. What has not run is the live half:
every story's own quickstart.md checks (T007, T011, T022-T024), this phase's own vanished-pane,
non-negotiables and refresh-speed checks (T025-T027), and quickstart.md end to end including its "It
fails readably" cases (T029 itself) all require a human watching a live popup in a real tmux session,
and belong to the repository's owner to perform.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies. Starts immediately, and may proceed in parallel with User
  Story 1 (Phase 2), since none of T004-T007 depend on any of T001-T003.
- **User Story 1 (Phase 2)**: No dependency on Setup's three decisions. Depends only on itself.
- **User Story 2 (Phase 3)**: Depends on T001 directly — T008/T009 cannot start until it is
  resolved. No code dependency on Story 1 (different files: `scripts/lib.sh` here,
  `scripts/popup.sh`/`scripts/preview.sh` there), though its practical value is only visible in a
  live popup once Story 1's region split (T004) has already narrowed the list to 30%.
- **User Story 3 (Phase 4)**: Depends on T002 and T003 directly — T016, T018 and T020 cannot start
  until both are resolved. Depends on Story 1's T006 for the composed-stream skeleton and the
  blank-lines placeholder it extends into real content (T021), and reuses the `capture-pane` body
  Story 1 left unchanged.
- **User Story 4 (Phase 5)**: Depends on Story 1 (T006) and Story 3 (T021) having already put the
  composed stream into its final order; this phase adds no new mechanism, only confirms the two
  already deliver Story 4's own acceptance scenarios.
- **Polish (Phase 6)**: Depends on whichever stories were taken; T025-T029 as written assume all
  four.

### User Story Dependencies

- **User Story 1 (P1)**: No dependency on any other story.
- **User Story 2 (P2)**: No code dependency on User Story 1, only a decision dependency on Setup's
  T001.
- **User Story 3 (P3)**: Depends on User Story 1's composed-stream skeleton (T006) to extend; two
  decision dependencies on Setup's T002/T003. No dependency on User Story 2.
- **User Story 4 (P4)**: Depends on User Story 1 and User Story 3 having both landed; adds nothing
  of its own.

### Within Each User Story

- Tests, where a phase has them (User Stories 2 and 3), are written first and must fail before the
  implementation that satisfies them.
- Pure functions in `scripts/lib.sh` come before the `scripts/preview.sh` extensions that call them
  (T015-T017 before T018-T021).
- `render_display` is rewritten in place (T010), never replaced by a new function — its name and
  output shape are unchanged, only its body's assembly logic.
- `scripts/preview.sh`'s composed stream is extended in place across Stories 1 and 3 (T006, then
  T018-T021), never restructured a second time — the ordering (information block, rule, preview
  body) fixed in T006 is the same ordering T021 fills in with real content.
- Colour is applied only after text has been measured and fitted, in both `render_display` (T010)
  and `render_info` (T017) — never the other way around, per the defect already found and fixed once
  in this function's earlier version.
- The live-session check closes each story, and its result is stated when the work is reported.

### Parallel Opportunities

- T001, T002 and T003 in Setup are independent decision tasks with no dependency on one another.
- T006 in User Story 1 touches `scripts/preview.sh` only and has no code dependency on T004/T005
  (both `scripts/popup.sh`), so it can proceed in parallel with them.
- T008 and T009 in User Story 2 are independent test-rewriting tasks touching different files, both
  gated by T001 but not by each other.
- T012, T013 and T014 in User Story 3 are independent test-writing tasks touching different files
  (`tests/cases/format-duration.sh`, `tests/cases/parse-git-status.sh` plus its two new fixtures,
  `tests/cases/render-info.sh`), none depending on the others.
- T023 in User Story 3 checks a different property (memo suppression and git-absent degradation)
  than T022 (field content and correctness) and can proceed independently of it, once T021 has
  landed.
- T025, T026 and T028 in Polish are independent of everything else in that phase.

### Parallel Example: User Story 3

Once T002 and T003 are resolved, these three can be written at the same time because they touch
different files and none depends on the others:

- Write the duration-formatting test in `tests/cases/format-duration.sh`
- Write the git-status-parsing test and its two fixtures in `tests/cases/parse-git-status.sh`,
  `tests/fixtures/git-status-clean.txt`, `tests/fixtures/git-status-dirty.txt`
- Write the information-area-composition test in `tests/cases/render-info.sh`

Their implementations, T015-T017, all land in `scripts/lib.sh` and so are not parallel with each
other.

---

## Implementation Strategy

### Smallest Worthwhile First Increment

Setup (T001-T003, decisions only, no code) plus User Story 1 (T004-T007) is the smallest slice that
is both buildable on its own and actually changes what the user sees: the three-region frame exists
and holds its shape, satisfying SC-001, even though the information area is still a blank placeholder
and the list still carries its full previous five-column content until Story 2 lands. This is judged
the better first stop than starting with Story 2 or Story 3 in isolation because it is the story
spec.md itself names first, for the same reason spec.md gives: nothing else in this feature means
anything until the three regions exist to be filled in.

### Incremental Delivery

1. Setup resolves the three tensions this plan flags in writing, unblocking Stories 2 and 3.
2. Story 1 gives the three-region frame. This is the MVP.
3. Story 2 gives the narrowed list (glyph, session name, project label — see Phase 3's amendment note).
4. Story 3 gives the fully populated information area, git status included.
5. Story 4 confirms the preview's existing behaviour carries over unchanged to its new position.
6. Polish converts the guarantees carried over from 001/002, and the new ones this feature adds,
   from intentions into checked facts.

### A Note on Sequencing

This is a single-maintainer plugin, so the parallel opportunities above are about which tasks can be
reordered freely, not about staffing. The constitution's second principle asks for changes small
enough to reason about in one sitting and reload into a live session immediately, and the phases are
cut to that size deliberately — the same reasoning `specs/002-popup-visual-redesign/tasks.md` already
applied to this codebase, now applied to a feature with no single shared pipeline reshape to gate on.

---

## Notes

- [P] marks tasks touching different files with no dependency on each other in flight.
- Every task names the file it changes, and cites the design document that constrains it.
- No task in this list adds a configuration option, a new file outside `tests/cases/`/
  `tests/fixtures/`, or a new dependency beyond the one (`git`) T002 exists specifically to have the
  owner ratify in writing — Simplicity First and the spec's own Assumptions rule out an unratified
  one, and this list does not smuggle one back in.
- T001, T002 and T003 are deliberately decision tasks, not implementation tasks: they exist so the
  owner's ratification of a trade-off this design already argued for is recorded, not silently
  assumed — and, per this project's own rule, no task below them proceeds as though that ratification
  had already happened.
- Commit after each task or logical group, in the small reversible steps the constitution's fifth
  principle requires.
- Stop at any checkpoint. Every checkpoint is a working, improved popup, just a smaller improvement
  than the one after it.

---

## Phase 7: Convergence

**Purpose**: These five items come from a convergence assessment that compared the implemented code
against this feature's own specification once Phases 1 through 6 had landed — not new scope invented
afterward, but discrepancies the assessment found between what spec.md, contracts/interfaces.md and
the constitution require and what `scripts/lib.sh` and `scripts/preview.sh` actually do on disk. Each
item below names the file it concerns and the requirement it traces to, and is left open for the
owner or an implementing agent to resolve.

- [x] T030 The information area's height no longer matches what FR-001 states. The specification says
  the information area occupies roughly 20% of the right-hand region's height. The implementation in
  `scripts/preview.sh` instead gives it every available line up to the seven the information composer
  emits, reserving two lines for the boundary rule and a minimum of visible pane content. The measured
  consequence: at the popup's own 15-row floor the information area takes about 47% of that region,
  and it only settles back to a fifth at around 35 lines of preview height. This departure was
  deliberate and is argued in a comment at the computation itself: FR-007 requires every one of its
  listed fields to be shown, and under a flat fifth only two of seven appeared at the floor, five at a
  thirty-row terminal and six at forty. A hard field requirement was judged to outrank a soft
  proportion. What is missing is not the reasoning but the owner's ruling and a record of it in the
  specification artifacts rather than only in a code comment. This task is the owner's decision:
  either accept the departure and record it, or restore the flat proportion and accept that fields are
  dropped on shorter terminals. Traces to FR-001 and FR-007, gap type contradicts.

  **Decision**: Accepted. Showing every one of the information area's required fields wins over the
  flat height proportion. The information area takes whatever height its content needs up to the seven
  lines it occupies, reserving two lines for the boundary rule and a minimum of visible preview
  content, clamped so the budget is never negative. On terminals tall enough for around thirty-five or
  more lines of preview height this converges back to roughly a fifth by itself; the departure is only
  visible on shorter terminals, which is precisely where the flat proportion had been hiding required
  fields — measured at two of seven fields visible at the popup's own fifteen-row floor, five at a
  thirty-row terminal, six at forty. This ruling is also recorded as an amendment to the first
  functional requirement in `spec.md` and in the tenth research decision in `research.md`.
- [x] T031 A long reported command in the information area is truncated without its shortening
  marker, contrary to FR-012's requirement that an overlong field be shortened in a way that keeps the
  part the user recognises. The cause, in the information composer in `scripts/lib.sh`, is an ordering
  one: the overlong field is shortened against the line's full width, and only then is the companion
  text prepended and the assembled line hard-fitted, which cuts the marker off the end again. Measured
  at a width of fifty, a long command renders cut mid-word with no marker at all, while the branch
  line, whose companion text is shorter, keeps its marker. The fix is to reserve the companion text's
  width before shortening the variable field, so the marker survives. The same ordering affects the
  line combining session, window and pane, although FR-012 does not name those fields. Traces to
  FR-012, gap type partial.
- [x] T032 The process id line in the information area reads with a bare label that does not convey
  whose process id it is. FR-011 requires it be presented as the pane's own process id specifically
  and not the agent's, because a pane's process id resolves to its shell rather than to the agent
  running inside it, and the interface contract likewise says the line is labelled as the pane's own.
  The implementation in `scripts/lib.sh` labels it only as a process id, which does not make that
  distinction to a reader. Relabel it so the line states whose id it is. Traces to FR-011, gap type
  partial.
- [x] T033 The waiting-signature matcher in `scripts/lib.sh` documents itself as tolerating an agent
  name that is not in its table at all, but an empty name makes it index an associative array with an
  empty subscript and the shell emits a diagnostic naming the library and a line number. Because a
  preview command's standard error is displayed inside the preview window, that trace reaches the
  user's screen, which the constitution's third principle forbids — it requires degrading to one clear
  message rather than an error trace. The condition is currently guarded at a single call site in
  `scripts/preview.sh`, so the promise remains false at its source and the next caller reintroduces
  the trace. Either make the documented tolerance true in the function itself, or correct its comment
  so no caller relies on a promise it does not keep. Note in the task that this function is declared
  unchanged by this feature's own interface contract, so touching it is itself a scope decision the
  owner should confirm. Traces to Constitution Principle III, gap type partial.

  **Decision**: The waiting-signature matcher is fixed in the function itself so its documented
  tolerance becomes true for every caller, rather than being patched at a single call site. The owner
  explicitly accepted that this departs from the interface contract's list of functions declared
  unchanged, and that departure is now recorded in that contract. The change cannot regress any input
  that previously produced a usable value, because an empty name previously produced a shell
  diagnostic rather than a result.
- [x] T034 The cache-writing helper in `scripts/lib.sh` carries a comment describing only the
  per-pane fingerprint records it was originally written for, but this feature also made it the writer
  for the new git memo file, whose records have a different shape entirely. The code is correct and
  deliberately reused; only its documentation is now incomplete, and a reader of that comment would
  not learn that a second caller with a different payload exists. Update the comment to describe both.
  Traces to the interface contract's section on the pure functions, gap type partial.

---

## Phase 8: Convergence

**Purpose**: These five items come from a second convergence assessment, carried out once Phase 7's
own five items had landed. Unlike the assessment behind Phase 7, this one was performed by an
independent assessor who exercised the functions directly with deliberately awkward inputs, rather
than by reading the code that implements them. Two of the five findings below trace back to one
shared root cause. Each item below names the file it concerns and the requirement it traces to, and
is left open for the owner or an implementing agent to resolve.

- [x] T035 The information composer in `scripts/lib.sh` is contractually required by the interface
  contract's section on the pure functions to emit exactly seven lines, one per field, and a newline
  character inside the working directory or the pane title breaks that: measured, a path and a title
  each carrying one newline made the function emit nine lines instead of seven. Two consequences
  follow, both real. First, the injected text renders as its own unlabelled line inside what is meant
  to be a structured one-field-per-line block, so content from outside this plugin's control can
  appear to be one of the plugin's own fields. Second, `scripts/preview.sh` computes its height budget
  and trims with a fixed line count in mind — the very design Phase 7's own height ruling (T030) rests
  on — so that trimming is computed against an invariant that no longer holds. This is reachable, not
  theoretical: directory names and pane titles may legally contain newlines on this platform, and a
  security audit of this same feature already demonstrated that a newline in a directory name is a
  live channel in this codebase, by using one to inject a well-formed fake row into the lister. Traces
  to the interface contract's pure-functions section and to Phase 7's height ruling (T030), gap type
  contradicts.
- [x] T036 The elision helpers in `scripts/lib.sh` are not aware of terminal escape sequences, and the
  information composer passes the working directory, the pane title, the reported command and the
  branch name through them without stripping such sequences first. Measured: shortening a value
  containing a colour-opening sequence at a narrow width severs that sequence mid-way, leaving a raw
  escape byte and an incomplete sequence in the output; and a title carrying a colour opener renders
  with the colour opened and never closed, so it bleeds into the boundary rule and the preview body
  beneath. Escape bytes also count against the width budget, so the line is mis-measured as well as
  mis-rendered. This is the same defect class `render_display`'s row rendering was explicitly
  engineered against and carries assertions for — the difference is that only the status glyph's own
  line in the information composer gets that treatment, and the content fields do not. This shares its
  root cause with T035: externally-derived metadata reaches the composer unsanitised, and one fix
  addresses both — strip control and escape bytes from those values at the boundary, before they reach
  the composer. Both security audits of this feature recommended exactly this and it was deferred on
  the reasoning that the fuzzy finder consumes such sequences, which is true of cursor and screen
  sequences but not of colour, which it re-generates and carries forward, so the deferral was wrong on
  this point. Traces to FR-012 and to the escape-safety property the row renderer already holds, gap
  type partial.
- [x] T037 The information composer renders the working tree's dirty state as a bare digit beside the
  branch name — measured as reading "main 1" when the tree has uncommitted changes and "main 0" when
  it does not. FR-007 requires the information area to present whether the tree has uncommitted
  changes, and the corresponding success criterion requires a user to be able to find that status
  without leaving the popup; a bare digit is not comprehensible without reading the source. This is
  notably inconsistent with the line directly beneath it in the same function, which was deliberately
  relabelled in Phase 7 (T032) so it would state plainly whose process id it shows. The existing test
  for this function only asserts the digit appears as a substring, so it does not catch this. State
  the dirty status in words. Traces to FR-007 and its success criterion, gap type partial.

  **Decision**: Authorised. The owner explicitly authorised amending one assertion in
  `tests/cases/render-info.sh`, so that assertion checks the dirty state expressed as a word rather
  than as the bare digit it previously checked for. The authorisation is scoped narrowly: exactly that
  one assertion, in exactly that one file, for exactly this change, and it extends to no other test. A
  second assertion was added alongside it, covering the clean case; that addition is ordinary new
  coverage and needs no exception, since this project restricts the rewriting of existing assertions,
  not the addition of new ones. The agreed wording states the dirty state as a word, and the case where
  no version-control information could be obtained is unchanged, still showing its existing sentinel
  without gaining a dirty word. This record exists because a review found the test file asserting an
  authorisation the task list did not corroborate; the authorisation itself was real, only unrecorded
  until now.
- [x] T038 The status-glyph and status-colour lookup tables in `scripts/lib.sh` raise a shell
  diagnostic when indexed with an empty state: measured, the glyph renderer emits two such lines and
  the row renderer three, each naming this file and a line number. Because a preview command's
  standard error is displayed inside the popup's preview window, such a trace would reach the user's
  screen, which the constitution's third principle forbids. This is not reachable through the current
  pipeline, because the state classifier never returns an empty value even for empty inputs — a latent
  trap rather than a live fault. It is nonetheless identical in class to the defect Phase 7 (T033)
  fixed in the waiting-signature matcher, fixed there at the owner's explicit direction precisely so
  that every caller would be protected rather than one call site. This function is currently declared
  unchanged by the interface contract, so as with the matcher, touching it is a scope decision the
  owner should confirm. Traces to Constitution Principle III, gap type partial.

  **Decision**: The status-glyph and status-colour lookups are fixed inside the functions that perform
  them rather than at any call site, so every caller is protected. This follows the same reasoning, and
  the same owner direction, already recorded for the waiting-signature matcher under T033, and it
  likewise departs from the interface contract's list of functions declared unchanged. The owner
  accepts that departure on the precedent T033 already established. The change cannot alter what any
  recognised state renders as.
- [x] T039 The duration formatter in `scripts/lib.sh` promises, in the interface contract's own words,
  to degrade to a fixed placeholder rather than erroring for a negative, empty, non-numeric or omitted
  argument. A value made entirely of digits but far larger than the shell's integer arithmetic can
  represent passes that guard and then overflows the comparison, emitting two raw diagnostics before
  producing a nonsensical result — measured with a twenty-digit value. This is not reachable in normal
  operation, since the value in production is always a difference of two clock timestamps and so
  around ten digits; it is reported because it is a literal breach of the function's own stated
  contract. Bound the guard so an unrepresentable value degrades to the same placeholder any other
  unusable argument does. Traces to the interface contract's pure-functions section, gap type partial.

---

## Phase 9: Convergence

**Purpose**: This item comes from a further review of the list renderer's own hostile-input
coverage, carried out after Phase 8 had landed. That review found that
`tests/cases/render-display-hostile-fields.sh` already carries, in its own header, a correction to
one of its assertions, described there as authorised by the owner and scoped to that single
assertion — but this task list corroborated none of it anywhere, the same provenance gap the T037
decision record was created to close for `tests/cases/render-info.sh` once an earlier review caught
it there. This phase closes that same gap for the second file it was found in.

- [x] T040 `tests/cases/render-display-hostile-fields.sh`'s header records a correction to its own
  escape-byte assertion against `render_display`, but no task in this list corroborated that
  correction's authorisation. The assertion as originally written applied the strict "no escape byte
  anywhere in the field" check to the whole rendered field, which necessarily begins with
  `render_display`'s own glyph styling (`status_render`'s SGR opener, the glyph, and its closing
  reset — real escape bytes this library legitimately generates), while a sibling assertion on the
  same value required that same styling to be present, intact, at the front of the line — two
  assertions no implementation, correct or otherwise, could satisfy at once. The owner was asked
  whether to fix `render_display` itself or correct where the check applied, and chose the latter,
  since the contradiction was in the test's own construction rather than in the function under test.
  Traces to the interface contract's pure-functions section (`render_display`), gap type partial.

  **Decision**: Authorised. The owner was asked whether to fix `render_display` or correct where the
  escape-byte check applied, and chose to correct where it applied: the strict "no escape byte
  anywhere" check now applies only to the portion of the rendered field that came from the field
  value itself, after `render_display`'s own glyph-styling prefix — `status_render`'s SGR opener, the
  glyph, and its reset — is stripped off, which is what the check was written to measure in the first
  place. The authorisation is scoped narrowly to this one assertion, in this one file, for exactly
  this correction, and extends to no other test. This record exists because a review found the test
  file asserting an authorisation the task list did not corroborate; the authorisation itself was
  real, only unrecorded until now.

---

## Phase 10: Convergence

**Purpose**: These six items come from a reconciliation pass that compared
`contracts/interfaces.md` and this task list against `scripts/lib.sh`, `scripts/list-agents.sh` and
`scripts/preview.sh` as they actually stand on disk, carried out after Phase 9 had landed. Five
already-made code changes — each already recorded in its own function's or script's comment as
"code review," "security audit," or "owner direction," dated 2026-09-23 — had not yet been reflected
in the interface contract; a sixth item is a stale figure in this task list's own Phase 6 closing
note. Nothing here is new scope: every code change this phase documents was already made and is
already visible in `scripts/lib.sh`/`scripts/list-agents.sh`'s own comments; this phase only closes
the gap between that code and the documents describing it.

- [x] T041 `contracts/interfaces.md` section 3 contained an internal contradiction:
  `filter_valid_rows` was still named in the "byte-for-byte unchanged" list, and the paragraph
  immediately after that list asserted none of those functions' inputs or outputs change — both
  false, since `filter_valid_rows` gained a shape check rejecting any raw line that does not carry
  exactly the expected number of tab separators. Section 1 of the same document already described
  this exact check as added, so the document contradicted itself in two places over the same fact.
  Traces to the interface contract's pure-functions section (`filter_valid_rows`), gap type
  contradicts.

  **Decision**: Recorded. `filter_valid_rows` is removed from the "byte-for-byte unchanged" list and
  given its own "not unchanged" entry, worded on the same precedent `waiting_matched`,
  `status_render`/`_tmuxai_status_glyph_plain` and `write_cache` already established, noting
  explicitly that the shape check is defence in depth rather than the primary guard — a forgery
  padded to the exact required tab count defeats it, and the real guard now lives in
  `scripts/list-agents.sh` (section 1), which no longer lets the one field able to carry an embedded
  newline into the shared bulk listing at all.
- [x] T042 `write_cache`'s entry in `contracts/interfaces.md` section 3 recorded only that its
  comment had been extended to describe a second caller (`git-status.tsv`); it did not record that
  the function's own writing mechanism changed from an in-place truncate to a temporary-file-and-
  rename, even though the function's interface stayed the same. This mattered newly as of this
  feature specifically: `scripts/preview.sh` is now a once-a-second reader of `state.tsv`, on the
  same `every(1)` timer `scripts/list-agents.sh` rewrites it on, phase-correlating writer and reader
  at the same period rather than colliding rarely. Measurement under stress showed a small fraction
  of reads returning partial or empty content before the fix, surfacing as a momentarily wrong
  activity state and duration for an unchanged pane — wrong output with no signal anything is wrong,
  the failure Constitution Principle III exists to prevent. Traces to the interface contract's
  pure-functions section (`write_cache`), gap type partial.

  **Decision**: Recorded. `write_cache`'s entry is extended with the atomicity fix: writing to a
  temporary file in the same directory as the target path, then renaming it into place, so a
  concurrent reader always observes either the complete previous file or the complete new one, never
  a partially-written one. The function's own interface — reads all of standard input, replaces the
  target path's entire prior content, reports one readable line and non-zero status on failure — is
  unchanged; only the mechanism by which that replacement becomes visible changed.
- [x] T043 A pure text transformation stripping SGR styling sequences was extracted out of
  `scripts/preview.sh`, where it used to live inline as a `sed` call unreachable by `tests/run.sh`,
  into a named library function (`strip_sgr`, `scripts/lib.sh`) with its own test
  (`tests/cases/strip-sgr.sh`). It is the entire mechanism by which the list and the information area
  agree on a pane's Activity State when an agent styles its waiting marker with colour, and it was
  not recorded anywhere in `contracts/interfaces.md`'s inventory of pure functions. Traces to the
  interface contract's pure-functions section, gap type missing.

  **Decision**: Recorded. `strip_sgr` is added to section 3's function inventory as a new function,
  describing what it removes, why it was moved out of `scripts/preview.sh`, and what mechanism it is
  the entire basis of.
- [x] T044 `group_rows`'s Spacer Row used to embed the session name into its `pane_ref`-shaped first
  field unsanitised, unlike `render_display`'s own display column, which already sanitises its own
  copy of the same value — made at the owner's explicit request following a security audit's
  recommendation, alongside T045 below, but neither was recorded in `contracts/interfaces.md`, and
  `group_rows` remained listed in section 3's "byte-for-byte unchanged" set even though this changed
  its output for a session name carrying a control or escape byte. Traces to the interface contract's
  pure-functions section (`group_rows`), gap type contradicts.

  **Decision**: Recorded, at the owner's direction. `group_rows` is removed from the "byte-for-byte
  unchanged" list and given its own "not unchanged" entry, on the same precedent as `filter_valid_rows`
  (T041) and the three convergence departures before it.
- [x] T045 Every field of a pane's row assembled by `scripts/list-agents.sh` — not only the working
  directory, already sanitised at its own per-pane fetch site — is now swept through a field
  sanitiser via a new library function, `_tmuxai_sanitize_bulk_row` (and its no-fork sibling
  `_tmuxai_sanitize_field_into`), so the guarantee that no control byte survives into the rendered
  stream is enforced by this codebase rather than relying on a particular tmux version's own input
  validation — made at the owner's explicit request following the same security audit as T044, and
  likewise unrecorded in `contracts/interfaces.md`. The sweep was deliberately not folded into
  `filter_valid_rows`, `render_row` or `group_rows`: `_tmuxai_sanitize_field`'s control-byte stripping
  is locale-conditional, and folding the sweep into any of those three pure functions would make
  their existing byte-for-byte tests depend on the ambient locale, which nothing about their own
  documented contract does. The sweep was subsequently rewritten to avoid forking a subshell per
  field, cutting its isolated cost from roughly 226ms to 27ms for twenty panes and from 567ms to 76ms
  for fifty, against a refresh tick that runs once a second — the guarantee and the output bytes are
  unchanged by that rewrite. Traces to the interface contract's pure-functions section and to
  section 1 (`scripts/list-agents.sh`), gap type missing.

  **Decision**: Recorded, at the owner's direction. `_tmuxai_sanitize_bulk_row`/
  `_tmuxai_sanitize_field_into` are added to section 3's function inventory as new functions, with
  the placement rationale and the performance figures above; section 1 (`scripts/list-agents.sh`)
  gains its own bullet recording that this script now calls the sweep once per matched pane, distinct
  from and in addition to the earlier per-pane working-directory fetch already recorded there.
- [x] T046 This task list's own closing note under Phase 6 (immediately below T029) states that what
  has run is `tests/run.sh`'s "twenty-case suite." Counted directly against `tests/cases/` as it
  stands on disk and confirmed by running `tests/run.sh` itself: the suite is now thirty-one cases,
  all thirty-one passing with no tmux server reachable, no fuzzy finder on the executable search
  path, and no version-control binary reachable. The figure went stale the ordinary way — test cases
  were added alongside the departures and additions Phases 7 through 10 record, without the earlier
  count being revisited. Traces to Phase 6's own closing note, gap type partial.

  **Decision**: Recorded. The append-only rule for this task list governs its numbered tasks;
  the closing note below T029 is not itself a numbered task, but rewording it in place to fix a
  plain factual count carries none of the renumbering/reordering risk that rule exists to prevent, so
  it is corrected directly, from "twenty-case" to "thirty-one-case," with no other wording in that
  note disturbed.
- [x] T047 Checking `plan.md` for the same kind of staleness turned up two more, both in that
  document rather than in this one. Its Summary paragraph describes `scripts/lib.sh`'s own footprint
  as "one existing function rewritten to a simpler contract, two new pure functions added" — already
  an undercount against research.md R7's own list of three (`format_duration`, `parse_git_status`,
  `render_info`) before this reconciliation pass, and further behind now that `strip_sgr` and
  `_tmuxai_sanitize_bulk_row`/`_tmuxai_sanitize_field_into` (T043/T045 above) are new functions too.
  The same paragraph, and `plan.md`'s Project Structure listing separately, both describe
  `scripts/list-agents.sh` as "unchanged" — flatly contradicting `contracts/interfaces.md` section 1,
  which has documented this file as "not unchanged" since before this reconciliation pass began, for
  reasons neither of those two `plan.md` passages mentions at all. `plan.md` carries no append-only
  rule of its own the way this task list does, so both are corrected directly rather than by a
  parallel decision-record mechanism. Traces to `plan.md`'s Summary and Project Structure sections,
  gap type contradicts (the `list-agents.sh` claim) and partial (the function count).

  **Decision**: Recorded and corrected. `plan.md`'s Summary paragraph and Project Structure listing
  are both updated: the function count is restated without a specific number (naming the pure
  functions this feature added instead, since the count itself is what kept going stale), and
  `scripts/list-agents.sh` is described as changed, pointing at `contracts/interfaces.md` section 1
  for the detail, rather than "unchanged."
- [x] T048 T045 above states the `_tmuxai_sanitize_bulk_row` sweep means "the guarantee that no
  control byte survives into the rendered stream is enforced by this codebase rather than relying
  on a particular tmux version's own input validation." MEASURED false as a general claim: pane
  record fragmentation — a hostile newline splitting one bulk-listed `tmux list-panes -F` line into
  two, the second admitted downstream as a forged row carrying an attacker-chosen `pane_ref` — is
  produced inside `filter_valid_rows` (`scripts/lib.sh`), upstream of where this sweep ever runs;
  stripping control bytes out of a row's fields cannot un-fabricate a row already split in two. A
  future tmux that stopped rejecting a control byte in a session/window name or pane title would
  still reopen that forgery channel — the sweep buys only that no control or escape byte in a
  field survives into the rendered stream, not immunity from a relaxed tmux's own input validation.
  Traces to `contracts/interfaces.md` section 1 (the "not unchanged" bullet, above) and section 3
  (`_tmuxai_sanitize_bulk_row`'s own entry), and to the same claim as it appears in
  `scripts/lib.sh` and `scripts/list-agents.sh`'s own comments, gap type contradicts.

  **Decision**: Recorded and corrected, at every location the overclaim appeared:
  `contracts/interfaces.md` sections 1 and 3, `scripts/lib.sh`'s
  `_tmuxai_sanitize_bulk_row` comment, and both of `scripts/list-agents.sh`'s SECURITY HARDENING
  comments. Each now states the narrower, true guarantee (no control or escape byte reaches the
  rendered stream) and records explicitly that record-shape/forgery protection still depends on
  tmux's own input validation, not on this sweep.

## Phase 11: Convergence

**Purpose**: A UI defect reported by the owner, with screenshots: the list showed blank lines
between Session Groups, and those blank lines were selectable — selecting one reached
`scripts/preview.sh` with a `pane_ref` that was never a real pane, producing "tmuxai: that pane is
gone". Root cause: `group_rows` (`scripts/lib.sh`) inserts a Spacer Row between Session Groups whose
`pane_ref` field is `#spacer:<session>` — non-empty, so it survives `filter_valid_rows` and becomes
a genuine, selectable row with no pane behind it.

- [x] T049 The owner reviewed the defect and its root cause and explicitly decided, and authorised,
  the following rather than a narrower patch (e.g. filtering spacer rows out of selection): delete
  `group_rows` entirely, remove it from the pipeline `scripts/list-agents.sh` runs, and delete its
  two test files — `tests/cases/group-rows.sh` (T025/T026, its general behaviour) and
  `tests/cases/group-rows-spacer-field-sanitized.sh` (added earlier today, the spacer-field
  sanitisation fix). Reasoning: `group_rows` exists only to insert Spacer Rows; with spacers gone it
  has no remaining purpose, and deleting it also retires the unsanitised-spacer finding a security
  audit raised (`contracts/interfaces.md` section 3's former `group_rows` entry) rather than
  carrying a guard for a row that no longer exists. This is the owner's explicit authorisation to
  delete both test files, recorded here per this project's rule that existing test files are
  immutable without it, and per this task list's own append-only convention.

  **Decision**: Implemented as authorised. `group_rows` is deleted from `scripts/lib.sh` (a brief
  note at its former location records the removal and points here); `scripts/list-agents.sh`'s final
  pipeline is now `order_rows | render_display "${1:-}"`; `tests/cases/group-rows.sh` and
  `tests/cases/group-rows-spacer-field-sanitized.sh` are deleted. `contracts/interfaces.md`'s
  `group_rows` entry (section 3) is rewritten in place to record the removal, superseding its
  sanitisation-fix text; its pipeline description (section 1) and its "byte-for-byte unchanged" list
  and the two other places that named `group_rows` as a row this sweep could have been folded into
  (section 3, `_tmuxai_sanitize_bulk_row`'s own entry, twice) are all updated to match. `render_display`
  itself is untouched: it still documents tolerance for a Spacer-Row-shaped input
  (`contracts/interfaces.md` section 3), which is no longer produced by anything in the production
  pipeline but is kept as the function's own defensive contract, not scoped into this authorisation.
  `scripts/popup.sh`'s Spacer Row selection guard is likewise untouched here — out of this task's
  file scope — and so is `scripts/preview.sh`. Verified: `tests/run.sh` passes (thirty-one of the
  prior thirty-three cases remain, the two deleted ones no longer counted), and a live isolated tmux
  server carrying three sessions (one two-pane, one one-pane, one two-pane-across-two-windows, all
  with a recognised agent name as their foreground command) produces exactly one row per pane and no
  blank or `#spacer:`-prefixed row.

  Every other document in this feature's own folder that described `group_rows`/Spacer Row as
  live, unchanged design was checked and corrected directly (no append-only rule governs these,
  same precedent as T047's `plan.md` corrections): `data-model.md` (the Spacer Row entity marked
  removed in its extends-note, its "Relationship to existing entities" section, and the List Row
  entity's own pipeline description), `plan.md` (the Project Structure pipeline diagram, and a
  since-superseded present-tense claim in the render-display-extensions.sh test-conflict analysis),
  `research.md` (R6's "retained, fully unchanged" table row for `group_rows`, and its "no lib.sh
  function is deleted by this feature" closing claim), and `quickstart.md` (the manual vanished-pane
  check's Spacer-Row sub-step, retired and replaced with a no-blank-row check). None of these edits
  changes this feature's own already-implemented behaviour; each brings a design document back into
  agreement with code that now reflects the owner's T049 authorisation.

---

## Phase 12: Convergence

**Purpose**: The information-area formatting pass (owner-reported, 2026-09-23: lines 2-4 gained
labels and colour, but lines 5-7 — title, git, pane pid — stayed entirely unstyled, and line 5
stayed unlabelled, purely because two existing test files' assertions forbade it. The owner
explicitly authorised amending both, narrowly, to finish the pass.

- [x] T050 `tests/cases/render-info-elision-labelling.sh`'s `branch_line_width`/
  `pid_command_line_width` assertions measured `${#branch_line}`/`${#pid_command_line}` — the raw,
  unstripped character length of lines 6 and 7 — against the requested width. Any SGR escape byte on
  either line therefore failed the assertion outright, which is why the git and pane-pid lines carried
  no colour at all and a dirty working tree was signalled with a plain marker character instead of a
  colour. Traces to specs/003-three-pane-layout/contracts/interfaces.md section 3 and FR-012 (the
  marker-survival property this test otherwise correctly pins); gap type: the assertion measures byte
  length where the requirement is visible width.

  **Decision**: Authorised. The owner ruled this assertion measures the wrong thing: what FR-012's
  marker-survival property actually requires is the line's VISIBLE width, not its raw byte length, the
  same distinction tests/cases/render-info.sh and tests/cases/render-info-hostile-fields.sh already
  draw for the same purpose via their own `_ri_visible_width`/`_rh_visible_width` oracles (strip
  well-formed SGR, then count). Amended narrowly to the same pattern, via a new local
  `_ril_strip_ansi`/`_ril_visible_width` pair — nothing else in the file changed. The property is not
  weakened: stripping escape bytes that were never present changes nothing about a genuine plain-text
  padding defect, which the amended assertion still catches (MEASURED: a deliberately broken
  `_tmuxai_fit_width` padding call still fails this test after the amendment). The authorisation is
  scoped to exactly these two assertions in exactly this file.
- [x] T051 `tests/cases/sanitize-field-eight-bit-control.sh`'s `multibyte_title_line_preserved`
  assertion required line 5 to equal the sanitised TITLE value byte-for-byte (trailing padding
  trimmed), which is exactly what stopped `render_info` from giving that line any label — any prefixed
  text would break the equality. Traces to the same interface contract section and to T035/T036's own
  sanitisation guarantee; gap type: the assertion requires equality where containment already proves
  the guarantee.
  **Decision**: Authorised. The owner ruled that this assertion exists to establish that the
  sanitised value survives unmangled, and that containment establishes that just as well as equality.
  Amended to check the value appears verbatim as a substring of line 5 instead of equalling it.
  Unweakened: any corruption — a dropped, reordered or mis-encoded byte — still breaks the exact
  substring match exactly as it broke the old equality check (MEASURED: reverting the amendment fails
  against the now-labelled title line, confirming it was the actual blocker). Scoped to exactly this
  one assertion; the file's C1-byte-absence check on the same line is unchanged.
- [x] T052 With T050/T051 unblocking them, finished the formatting pass `scripts/lib.sh`'s
  `render_info`: line 5 (title) gains the same six-column label as lines 2-4, forced plain (like line
  4/path) because tests/cases/render-info-hostile-fields.sh's strict oracle — untouched, no
  authorisation sought or needed since nothing in it changed — forbids any escape byte on either line;
  line 6 (git) states clean/dirty as a coloured word (waiting's yellow for dirty, done's dim for
  clean) in place of the former plain marker character; line 7 folds "pane pid <PID> " into one
  dimmed label via `_tmuxai_label_line`, reproducing T031/T032's original reserve-then-elide budget
  unchanged. Owner follow-up during this same pass, folded in rather than treated separately: (1)
  every label that CAN carry colour (name, loc, git, pane-pid) now dims with the exact same code
  (Status Role's 'done'), checked directly in tests/cases/render-info-labelled-columns.sh rather than
  merely "some colour applied" — lines 4/5 (path/title) remain the structural, test-forced exception
  to this uniformity, not a styling choice; (2) a title beginning with a symbol directly butted
  against its first word (e.g. "*deploy") now gains one inserted space, via a new
  `_tmuxai_space_after_leading_symbol`, called on TITLE after `_tmuxai_sanitize_field` and before
  `elide_end` so the inserted character is measured and budgeted like any other rather than spliced in
  after fitting — a title already starting with a letter/digit or already spaced there passes through
  byte-for-byte unchanged (MEASURED both ways). `tests/cases/render-info-labelled-columns.sh` (a NEW,
  mutable file from the first UI pass, not one of the four immutable files this phase amended) is
  extended in place with coverage for all of the above, including its former dirty/clean-marker
  assertions replaced with colour assertions; every new assertion was confirmed to fail when its own
  behaviour is broken. Full suite: 32/32. `shellcheck` clean on every touched file (two pre-existing
  false positives in render-info-labelled-columns.sh, unchanged from the first pass, confirmed present
  before this task's own edits via `git stash`). `scripts/lib.sh`'s own diff grew past the 80,000-byte
  commit-hook limit (82,298 bytes) as a result; the owner accepted this in advance and will handle it
  at commit time.
- [x] T053 T052 left path (line 4) and title (line 5) as the one remaining structural exception to
  "every label shares one colour", forced plain because tests/cases/render-info-hostile-fields.sh's
  oracle then forbade ANY escape byte at all on either line, with no authorisation sought to touch
  that file. Traces to `render_info`'s own comment (`scripts/lib.sh`, "SECOND PASS") and to that
  oracle's `coloured_path_no_raw_escape`/`coloured_title_no_raw_escape` assertions; gap type: the
  assertion is broader than the property it protects — it was written to catch a HOSTILE FIELD VALUE
  smuggling or severing an escape sequence into the line (T036), not to forbid the panel's own
  deliberate label styling, but its wording does not distinguish the two.

  **Decision**: Authorised. The owner ruled the oracle should be narrowed to what it actually
  protects rather than left blocking the last two labels. Amended
  `tests/cases/render-info-hostile-fields.sh` (AMENDMENT NOTE in that file's own header records this):
  both assertions now render under `NO_COLOR=1` — `render_info`'s own documented no-colour mode, under
  which the panel contributes zero escape bytes of its own (`status_render`, `_tmuxai_dim` and the git
  dirty-word colouring all check `NO_COLOR` independently) — so any escape byte still found on line 4
  or 5 in that mode can only have originated from the hostile field value itself. The visible-width
  assertions immediately below are unchanged, still run against the normally-styled output, since
  WIDTH-budget correctness does not depend on which mode renders the line. Unweakened: MEASURED
  directly, with `_tmuxai_sanitize_field`'s escape-stripping disabled (isolated from its newline
  handling, so only the T036 escape-injection property is exercised), both amended assertions and the
  pre-existing `severed_title_no_raw_escape` check all fail as expected, while the T035
  newline-fragmentation checks stay unaffected — confirming the narrowed oracle still catches a field
  value injecting an escape sequence and one whose escape is severed by elision, not merely the
  panel's own styling.

  With the oracle narrowed, `scripts/lib.sh`'s `render_info` now gives path and title the same
  `_tmuxai_label_line` dimming the other four labels already use — no more `PLAIN` argument at either
  call site. `_tmuxai_label_line`'s own `PLAIN` parameter is removed outright (no remaining caller sets
  it) rather than left as dead code. `render_info`'s own header comment is corrected with a "THIRD
  PASS" paragraph superseding the now-stale "SECOND PASS" claim that lines 4/5 were a permanent
  exception. `tests/cases/render-info-labelled-columns.sh` (mutable, not touched under any
  authorisation exception since it is not one of the immutable files) is updated to match: its former
  `path_line_has_no_escape`/`title_line_has_no_escape` assertions are replaced with
  `path_label_dimmed`/`title_label_dimmed`, checked the same direct SGR-byte-comparison way
  `name_label_dimmed`/`loc_label_dimmed`/`git_label_dimmed` already are, and its header note recording
  the former structural exception is corrected to describe the uniform six-label styling instead.

  Two further corrections from the owner, reviewing the live panel during this same pass, folded in
  here rather than tracked separately:

  (a) Line 7 (pane pid) was dimming the WHOLE "pane pid `<PID>` " unit as one label, including the PID
  digits, unlike every other line's "label dimmed, value plain" convention. Fixed in `render_info` by
  splitting that unit into a dimmed literal label ("pane pid ") and a plain fixed remainder (PID plus
  its separating space) ahead of the already-plain COMMAND, assembled directly rather than through
  `_tmuxai_label_line` (which only knows how to dim its whole `LABEL` argument). The fixed text
  reserved against WIDTH is byte-for-byte the same string T031's original budget used, so COMMAND's own
  reserve-then-elide calculation is unchanged — only where the dim/plain boundary falls within that
  fixed text moves earlier. `tests/cases/render-info-labelled-columns.sh`'s former `pid_label_dimmed`
  assertion (which required the whole "pane pid `<PID>` " span to be dimmed) is corrected to check only
  "pane pid " dims, and a new `pid_number_plain` assertion requires the dimmed label's own SGR reset to
  be followed immediately by the plain PID digits, a plain space and the plain COMMAND text, with no
  further escape byte between them — proven MEASURED to fail against the pre-fix behaviour.

  (b) `_tmuxai_space_after_leading_symbol` (T052) inserted exactly one space between a leading symbol
  and the following text, but only when none was already there. The owner measured the live pane: a
  single 0x20 was already present in the rendered bytes, yet the gap was still visually invisible,
  because the decorative glyph's own font rendering bleeds into the next terminal cell — one space is
  not enough separation regardless of whether it came from the title's own text or from this function.
  Fixed by always normalising to exactly two spaces after the leading symbol, discarding however many
  whitespace characters (zero, one, or more) originally sat there, so a symbol-led title lines up the
  same way regardless of its original spacing. Still runs in the same place in the pipeline (after
  `_tmuxai_sanitize_field`, before `elide_end`), so the normalised spacing is measured and budgeted like
  any other character. `tests/cases/render-info-labelled-columns.sh`'s former
  `title_symbol_spaced_unchanged` assertion asserted byte-for-byte passthrough for an already-spaced
  title, which is no longer this function's behaviour; replaced with
  `title_symbol_spaced_normalised_to_two_spaces` and a new `title_symbol_glued_and_spaced_match`
  assertion that gives the glued and spaced fixtures the same trailing text so their rendered lines must
  come out byte-identical once normalised — MEASURED true both ways (a title arriving with zero spaces
  and one arriving with one space both render as "`*` " plus exactly two spaces plus the same text).
  Checked whether this change could break `tests/cases/sanitize-field-eight-bit-control.sh`'s
  `multibyte_title_line_preserved` containment assertion (one of the two files T050/T051 amended
  earlier): it could not — that file's title fixture (`brief-café-日-🚀-summary`) starts with an
  alphanumeric character, so `_tmuxai_space_after_leading_symbol` passes it through untouched regardless
  of this change; that file was not touched.

  Verified: `tests/run.sh` reports 32/32. `shellcheck` clean on `scripts/lib.sh` and
  `tests/cases/render-info-hostile-fields.sh`; `tests/cases/render-info-labelled-columns.sh` carries
  only the same two pre-existing false positives T052 already documented (confirmed present
  independently of this task's own edits). `scripts/lib.sh`'s cumulative uncommitted diff against HEAD
  is 86,481 bytes, still over the 80,000-byte commit-hook ceiling T052 already flagged (82,298 bytes
  before this task); the owner's advance acceptance of that overage, recorded at T052, is understood to
  cover this further, smaller increase, but is called out here again for visibility at commit time.

## Phase 13: Recorded Decisions Not Previously Listed

**Purpose**: These eight items document deliberate changes to `scripts/popup.sh` and `scripts/preview.sh`
that were implemented but not explicitly recorded in an earlier phase task entry. Each represents a
deviation from, or an extension of, a previously-documented design choice and is recorded here for
completeness per this project's convention of making deliberate deviations explicit rather than
assuming they remain implicit in code comments.

- [x] T054 Remove the `--border-label` option and the `every(1):reload-sync(...)+transform-border-label(...)`
  bind chain from `scripts/popup.sh`. The border-label mechanism displayed a live counts summary in
  the popup's border, but the owner reported that the label flickered visibly during use and
  authorised its removal rather than attempting to fix the flicker. The `transform-border-label` bind
  is deleted entirely, the `--border-label` option is removed from the fzf invocation, and the
  `summarize_counts` function remains (its result is now unused, but retained for potential future
  use). No change to any other part of the popup. Recorded here because the removal occurred outside
  the main feature implementation phases and was driven by direct owner feedback on the live popup's
  behaviour rather than by a spec requirement.

- [x] T055 Transcribe the owner's own personal fzf configuration into `scripts/popup.sh` explicitly,
  since the installed tmux version does not carry FZF_DEFAULT_OPTS into the environment it hands
  to subcommands spawned by `run-shell`, so fzf cannot pick it up on its own. The owner's margin
  and padding are extracted and set as named variables in the section commented "Owner's own
  personal fzf preferences"; the colour theme and key bindings (except `--height`, per explicit
  instruction) are embedded directly into the fzf invocation as hard-coded flag strings. This
  respects the owner's own colour theme and UI preferences in every popup launch. Recorded here
  because it is a behaviour change to `popup.sh` not directly driven by any requirement in this
  feature's own spec, but rather by the owner's need for the popup to respect their existing tool
  configuration — and because the mechanism (hard-coding values that would normally be read at
  runtime) is a deliberate deviation from typical fzf configuration patterns.

- [x] T056 Widen the preview region from 70% of the popup's width to 80% (research.md R12: the
  owner's later, explicit request after the original 30%/70% split was implemented). This is a
  proportional split change only; the list retains its own narrowed contract (glyph, session name, project label) and the information
  area's field count and layout are unchanged. `scripts/popup.sh`'s `--preview-window right,70%`
  becomes `--preview-window right,80%`, and the pre-fzf first-frame width seed
  `_tmuxai_initial_list_width` is recomputed accordingly from a 30% estimate to a 20% estimate,
  using the same self-correcting-within-one-tick approximation already in place. Recorded as a
  separate decision because it is a directed request by the owner after the feature's own spec
  was written, and the change is independent of the three-region layout structure itself.

- [x] T057 Fix the preview showing stale scrollback — the preview body was displaying content from
  early in a pane's history rather than the pane's current bottom (UI defect, owner-reported,
  2026-09-23). Root cause: asking tmux to capture N history lines returns not only those N lines
  but also the entire visible screen, printed oldest first; without an explicit end bound (-E),
  the result is much longer than the preview region, and fzf's own bottom-up clipping of the
  oversized output leaves only the oldest part visible. Fixed by
  extracting a new pure helper function `preview_body_height` (scripts/lib.sh, with dedicated test
  `tests/cases/preview-body-height.sh`) that computes how many lines the body actually gets — total
  preview height, minus information-area height, minus one line for the boundary rule (FR-002).
  `scripts/preview.sh` then captures exactly that many lines (via a second, independently bounded
  `tmux capture-pane` call) anchored to the pane's CURRENT BOTTOM using `-S -$(pane_height -
  body_height) -E -`, rather than to a fixed distance above its top. The arithmetic is pulled out
  as a pure function precisely so tests/run.sh can exercise the bounds-calculation independently
  of tmux, which scripts/preview.sh itself cannot, per research.md R10.

- [x] T058 Remove the `--border` flag from `scripts/popup.sh` and allow tmux's own native popup border to stand (UI defect fix, 2026-09-23). The fzf-drawn border from 002 produced a visible flash on open: tmux's native border appeared first, then was immediately replaced by fzf's own drawn border. Removing `--border` lets the native border remain throughout. Accepted consequences: the popup is no longer modal to fzf's own rendering (text underneath may briefly appear), and the border colour is set by tmux's `popup-border-style` setting rather than by the owner's theme or fzf's `--color=border` role.

- [x] T059 Replace the defensive three-step jump sequence with a one-hop switch using the pane reference directly (security review, 2026-09-23). The original sequence (switch session, select window, select pane) could be made to target a different session when a session name contained a colon. The one-hop form (`tmux switch-client -t "$pane_ref"`) uses the pane reference itself, which has no delimiter a session name could inject.

- [x] T060 Add a shape check on the confirmed selection's pane reference before attempting a jump or preview (code review, 2026-09-23). Before `tmux switch-client` or `scripts/preview.sh` is invoked, `popup.sh` verifies the first field matches tmux's pane identifier format (begins with `%` followed by digits). Non-matching values exit early with an error, preventing corrupted pane references from reaching tmux commands.

- [x] T061 Recalibrate the pre-fzf first-frame width seed to account for border removal (2026-09-23). The overhead constant in `_tmuxai_initial_list_width` is adjusted when `--border` is removed: tmux's native popup border uses different margins than fzf's drawn border did. The calculation now subtracts two columns and two rows for tmux's border, replacing the larger overhead that fzf's border required.

## Phase 14: Convergence

**Purpose**: A specification-accuracy pass over this feature's own documents, checked sentence by
sentence against the current source rather than against earlier drafts of these documents. Several
entries recorded in Phase 13 above have gone stale — one described the wrong arithmetic from the
day it was written, one predates a later change to the code it describes, and two are plain factual
counts that drifted stale the same way Phase 10's T046 already recorded once. Two sibling documents
(`specs/002-popup-visual-redesign/contracts/interfaces.md` and this feature's own
`contracts/interfaces.md`) also still described removed or superseded behaviour without saying so.

- [x] T062 T057 (Phase 13) describes the preview body's bounded capture with the start offset
  written as `` -S -$(pane_height - body_height) -E - `` — a literal minus sign immediately before
  the parenthesised subtraction. `scripts/preview.sh` does not do this: it assigns the
  subtraction's own result, with no leading minus sign, to `_tmuxai_body_start`
  (`_tmuxai_body_start=$((_tmuxai_pane_height - _tmuxai_body_height))`) and passes that variable,
  unmodified, as `-S`'s argument (`tmux capture-pane -p -e -t "$pane_ref" -S "$_tmuxai_body_start"
  -E -`). This is not cosmetic: a negative start offset is exactly the defect T057 itself describes
  removing — reaching backwards into scrollback rather than anchoring to the pane's current bottom
  — so as written, T057's own recorded form describes the bug this change removed, not the fix. No
  other sentence in T057 repeats the error: its `-E -` and "anchored to the pane's CURRENT BOTTOM"
  description are both accurate. Traces to Phase 13 T057 and `scripts/preview.sh`'s body-capture
  block, gap type incorrect.

  **Decision**: Recorded. Per this task list's own append-only convention (the same precedent
  T046/T048 establish for a numbered task's own text), T057 itself is left exactly as written; the
  corrected description is recorded here instead. `scripts/preview.sh` computes the start offset as
  a plain, unnegated assignment — `_tmuxai_body_start=$((_tmuxai_pane_height -
  _tmuxai_body_height))` — and captures with `tmux capture-pane -p -e -t "$pane_ref" -S
  "$_tmuxai_body_start" -E -`.

- [x] T063 T061 (Phase 13) predates a further change to the pre-fzf first-frame width seed and is
  now only partially accurate. As written, T061 says the fix "adjusts" the overhead constant in
  `_tmuxai_initial_list_width` for border removal — true of the `_tmuxai_tmux_popup_border_overhead=2`
  term specifically, still exactly what it describes — but a later change (code review, 2026-09-24,
  dated after T061 was recorded) went further and deleted the separate pre-fzf width formula T061's
  own wording still assumes exists. `scripts/popup.sh` no longer computes the list column's width as
  its own independent `popup_cols * 20 / 100 - overhead` expression; it now calls `list_column_width`
  (`scripts/lib.sh`) directly — the same pure function the `every(1)` reload already uses — passing
  it the popup's own column count and a predicted preview-column count (80% of the popup's column
  count, rounded down, minus 4). Traces to `scripts/popup.sh`'s pre-fzf seed block and to
  `contracts/interfaces.md` section 2's own seeding bullet (also stale on the same point). Gap type:
  partial — T061 was accurate when it was recorded; a later, independent change superseded part of
  what it describes.

  **Decision**: Recorded, following this task list's own append-only convention: T061's own text is
  left as written, and is still correct about the border-overhead recalibration specifically.
  Appended here as the correction: the separate pre-fzf formula T061 describes adjusting is gone
  entirely, replaced by a direct call to `list_column_width` with a predicted preview-column count,
  for the reason recorded in `scripts/popup.sh`'s own "DUPLICATED FORMULA REMOVED"/"PREDICTING
  $FZF_PREVIEW_COLUMNS" comments: the deleted formula's floored 20%-of-popup division and
  `list_column_width`'s own subtraction-based arithmetic disagreed by exactly one column whenever
  the popup's column count was a multiple of five, padding the first frame one column too wide and
  letting fzf hard-truncate a long session name with its own marker instead of this plugin's
  ellipsis, until the first `every(1)` reload corrected it. `contracts/interfaces.md` section 2's
  seeding bullet is corrected directly to match (that document carries no append-only rule of its
  own, the same precedent T047 already established for `plan.md`).

- [x] T064 `contracts/interfaces.md` section 2, and this task list's own T060, both describe the
  confirmed-selection pane-reference shape check only as accepting a value that "begins with `%`
  followed by digits." True but under-stated against what `scripts/popup.sh` actually checks: the
  remainder after `%` must be composed entirely of one or more digits, with nothing else — a bare
  `%` (zero digits following it) is explicitly rejected, since the digit-only case pattern (`'' |
  *[!0-9]*`) matches both an empty remainder and one containing any non-digit character. Traces to
  `contracts/interfaces.md` section 2 and to `scripts/popup.sh`'s pane-reference shape-check block.
  Gap type: partial (under-specified, not false).

  **Decision**: Recorded. `contracts/interfaces.md` section 2's shape-check bullet is corrected
  directly (not append-only) to state the check accepts only a literal `%` followed by one or more
  digits and nothing else, explicitly rejecting a bare `%`. T060's own text in this task list is
  left exactly as written, per the append-only convention; this entry stands as its correction.

- [x] T065 Phase 13's own purpose paragraph states "These four items document deliberate
  changes..." — true when Phase 13 held only T054 through T057, but the phase has since grown to
  eight tasks (T054 through T061) without that count being revisited. Traces to Phase 13's own
  purpose paragraph, which is not itself a numbered task. Gap type: partial (a stale count, the
  same class of drift T046 already corrected once for the closing note below T029).

  **Decision**: Recorded. Per the precedent T046 established — a plain factual count, in prose that
  is not itself a numbered task, carries none of the append-only rule's renumbering/reordering risk
  — corrected directly: "These four items" becomes "These eight items."

- [x] T066 The closing note directly below T029 — the same note T046 previously corrected from
  "twenty-case" to "thirty-one-case" — has gone stale again: running `tests/run.sh` directly now
  reports thirty-three cases, all passing, not thirty-one, following the test cases added over
  Phases 10 through 13's own work (and this Phase 14). Traces to the closing note below T029. Gap
  type: partial (the same count drifting stale a second time, for the same reason T046 already
  recorded once).

  **Decision**: Recorded. Per the same T046 precedent, corrected directly: "thirty-one-case"
  becomes "thirty-three-case" and "thirty-one passing" becomes "thirty-three passing," with no
  other wording in that note disturbed.

- [x] T067 `specs/002-popup-visual-redesign/contracts/interfaces.md` section 2 carries three
  sibling bullets recording features later superseded in this feature (`--border`, the `every(1)`
  reload's width argument, the three-step jump sequence), and each already carries a
  **SUPERSEDED** annotation pointing at its replacement here. Two more bullets in that same section
  describe features this feature removed, with no such annotation: `--border-label` /
  `transform-border-label` (removed, this task list's own Phase 13 T054) and the Spacer-Row
  selection guard (removed along with `group_rows`, Phase 11 T049) — confirmed, no match for
  "border-label" anywhere under `scripts/`, and no `#`-prefixed selection guard remains in
  `scripts/popup.sh`. Traces to `specs/002-popup-visual-redesign/contracts/interfaces.md` section 2,
  gap type contradicts (both bullets describe current behaviour that no longer exists, unmarked).

  **Decision**: Recorded and corrected. Both bullets in
  `specs/002-popup-visual-redesign/contracts/interfaces.md` section 2 gain the same **SUPERSEDED**
  annotation style as their three siblings, with their original text preserved: the border-label
  bullet now notes its removal per this feature's Phase 13 T054 (owner-reported flicker, removal
  authorised rather than a fix attempted); the selection-guard bullet now notes its removal
  following `group_rows`'s own deletion in Phase 11 T049, since with no Spacer Row ever produced
  there is nothing left for that guard to catch.

- [x] T068 `contracts/interfaces.md` section 4's "Reads, in order" list describes its second read
  as `` tmux capture-pane -p -e -t "$pane_ref" -S "-$_tmuxai_preview_lines" ``, naming a variable,
  `_tmuxai_preview_lines`, that appears nowhere in `scripts/preview.sh` (confirmed: only
  `_tmuxai_preview_lines_total` exists there, a different variable used only for the
  information-area height budget), and describes the call as "unchanged from 001/002... (bounded
  scrollback...)". Neither holds: `scripts/preview.sh`'s own "DEAD-WEIGHT FIX" comment records that
  the scrollback bound was removed entirely — the call is now `tmux capture-pane -p -e -t
  "$pane_ref"`, no `-S`/`-E` at all, one screenful only. The same section's "Writes" bullet, further
  down, still described the printed preview body as "001/002's existing captured pane content,
  unchanged in every respect" — superseded by T057's own DEFECT FIX (Phase 13): the printed body is
  now a second, independently bounded `tmux capture-pane` call (`-S "$_tmuxai_body_start" -E -`),
  anchored to the pane's current bottom, never the same capture used for the existence/state check,
  and the section's own list of reads never mentioned this second call or the `#{pane_height}`
  lookup it depends on at all. Traces to `contracts/interfaces.md` section 4, gap type contradicts
  (describes calls and behaviour absent from the current script; omits two calls the current script
  actually makes).

  **Decision**: Recorded and corrected. The "Reads, in order" list's second entry is rewritten to
  describe the actual unbounded, single-screen capture and its two current uses (the existence
  check, and, via `strip_sgr`, the plain basis `waiting_matched` searches); two further entries are
  added for the `#{pane_height}` lookup and the second, independently bounded capture that produces
  the printed body, both gated on `_tmuxai_body_height` being greater than zero. The "Writes"
  bullet's preview-body description is corrected to point at `preview_body_height`'s own entry
  (section 3) and this new fourth/fifth read entry, rather than describing the body as unchanged
  001/002 content.

Verified: `tests/run.sh` passes, thirty-three of thirty-three cases, with no tmux server reachable,
no fuzzy finder on the executable search path, and no version-control binary reachable — the same
environment-independence every earlier phase's own verification already relied on. No script or
test file is touched by this phase; every change is confined to `specs/003-three-pane-layout/`'s
own documents and to `specs/002-popup-visual-redesign/contracts/interfaces.md`.

## Phase 15: Convergence

**Purpose**: These six items come from a reconciliation pass, prompted by the owner, that compared
this feature's own specification folder against `scripts/preview.sh` and `scripts/lib.sh` as they
actually stand on disk. Five already-made code changes — each already recorded in its own comment
as a "defect fix" or "security audit" finding, dated 2026-09-24 — had never been reflected in this
task list at all, the same "recorded decisions not previously listed" gap Phase 13 closed for an
earlier batch; a sixth item is the set of corrections this reconciliation pass made to `plan.md`,
`contracts/interfaces.md` and `data-model.md` to bring their own descriptions of the git lookup
into line with the code. Nothing here is new scope: every code change this phase documents was
already made and is already visible in `scripts/preview.sh`'s and `scripts/lib.sh`'s own comments;
this phase only closes the gap between that code and the documents describing it.

- [x] T069 The memoized git lookup in `scripts/preview.sh` keys `git-status.tsv` on the pane's
  resolved working directory (`$path`), not its pane reference (defect fix, owner-reported,
  2026-09-24). A pane reference does not identify a directory, and the same pane can report a
  different `#{pane_current_path}` across invocations simply because the program running inside it
  changed directory; keyed on the pane reference, a directory change under an unchanged pane, or a
  memo left over from an earlier popup session, both matched on the unchanged pane reference and
  served a stale branch/dirty reading in place of the current directory's real one. A memo written
  by the pre-fix format has a pane reference (e.g. `%2`) in this field, which cannot equal a real
  filesystem path, so it is safely treated as "no memo yet" rather than misread. This code change
  was never recorded as a task in this list, though `plan.md`, `data-model.md` and
  `contracts/interfaces.md` each already carry their own "Since corrected"/"Amended" note
  describing it. Traces to `scripts/preview.sh`'s memo-file gate and to
  `tests/cases/preview-git-memo-stale-across-directory-change.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T070 Every git invocation the memoized lookup in `scripts/preview.sh` makes carries `-c
  core.hooksPath=/dev/null` alongside `-c core.fsmonitor=` (security audit, 2026-09-24).
  `core.fsmonitor` overridden alone left a second, independent route open: git's own
  `post-index-change` hook, run whenever the `status` call itself writes an updated index,
  reachable both through the repository's default `.git/hooks/` directory and through its own
  local `core.hooksPath` redirecting to another repository-owned directory — neither gated by
  `core.fsmonitor` at all. Overriding `core.hooksPath` on git's own command line, pointed at
  `/dev/null`, closes every hook git might run during the call by name at once, MEASURED output
  byte-identical to the call without it on ordinary repositories. This code change was never
  recorded as a task in this list, though `plan.md` and `contracts/interfaces.md` each already
  carry their own paragraph describing it. Traces to `scripts/preview.sh`'s git invocation and to
  `tests/cases/preview-post-index-change-hook-not-executed.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T071 A repository-local `filter.<name>.clean` command, assigned to a tracked path through a
  committed `.gitattributes` file, is a third, independent route through the same `status` call
  that neither `core.fsmonitor` nor `core.hooksPath` closes — the filter's name is the attacker's
  own choice, so no fixed config key can be blanked out in advance (security audit, 2026-09-24).
  `scripts/preview.sh` closes it by detection instead of by override: `_tmuxai_git_has_clean_filter`
  asks git, via a pure index listing piped into an attribute resolution (`ls-files -z` |
  `check-attr --stdin -z filter`, both carrying the same two overrides as every other call in this
  lookup), whether any tracked path resolves the `filter` attribute to anything. When one does, the
  working-tree comparison is skipped entirely and `_tmuxai_git_branch_only` obtains only the branch
  (`symbolic-ref --short HEAD`, falling back to `rev-parse --short HEAD` for a detached HEAD),
  writing the fixed sentinel `unknown` for `dirty` rather than a real `0`/`1`. `render_info`
  (`scripts/lib.sh`) renders this as the branch followed by the word "unknown," deliberately given
  no dirty-state colouring so it cannot be mistaken for "clean" or "uncommitted" at a glance.
  Accepted cost: a repository using a content filter on any tracked path — git-lfs among them —
  shows its branch but never its dirty state. This code change, and the new "unknown" rendering it
  produces, were never recorded as a task in this list. Traces to `scripts/preview.sh`'s
  `_tmuxai_git_has_clean_filter`/`_tmuxai_git_branch_only` and to `scripts/lib.sh`'s `render_info`,
  and to `tests/cases/preview-git-clean-filter-not-executed.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`. This entry's own findings are what T074, below, corrected `plan.md`,
  `contracts/interfaces.md` and `data-model.md` to describe.

- [x] T072 The memoized lookup's own gate in `scripts/preview.sh` used to collapse "no memo has been
  recorded yet" and "the recorded memo is for the same directory as this time" into one comparison,
  `$_tmuxai_memo_path != $path` (owner-reported, 2026-09-24). A pane kept on screen by tmux's
  `remain-on-exit` reports an empty `#{pane_current_path}`; on the very first invocation for such a
  pane, before any memo file exists, `$_tmuxai_memo_path` also reads back empty, so the two empty
  strings compared equal and the gate wrongly read this as "memo already matches," skipping the
  empty-path branch that sets the "not available" sentinel. `git_branch` and `git_dirty` were left
  exactly as the empty memo read them, both empty, which `render_info` then rendered as a blank
  branch next to the word "clean" — a false claim about a directory that was never examined. Fixed
  by tracking, separately, whether a memo file was actually read (`_tmuxai_have_memo`) rather than
  inferring "no memo yet" from an empty path string a real memo can also legitimately hold. This
  code change was never recorded as a task in this list. Traces to `scripts/preview.sh`'s memo-file
  gate and to `tests/cases/preview-git-unavailable-for-pathless-pane.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T073 The preview body's capture start in `scripts/preview.sh` used to be computed as
  `pane_height - body_height`, a fixed offset counted back from the TOP of the pane's fixed-size
  screen, silently assuming the pane's own content reaches all the way down to the bottom of that
  screen (UI defect, owner-reported, 2026-09-24). A pane that has produced only a few lines leaves
  everything below them blank, so that offset landed inside the blank remainder instead of anywhere
  the real content sits, and the captured body came back empty even though the pane plainly had
  output — superseding T057 (Phase 13)'s own anchor-to-current-bottom fix, which this defect
  survived. Fixed by anchoring to where the content genuinely ends instead of to the screen's own
  bottom: the last non-blank line of `_tmuxai_content_plain` (the same capture already backing the
  vanished-pane check and `waiting_matched`), found by counting the newlines command substitution
  left in it, with no second tmux round trip and no `#{pane_height}` read. This code change was
  never recorded as a task in this list. Traces to `scripts/preview.sh`'s body-capture block and to
  `tests/cases/preview-body-blank-for-short-pane-content.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T074 `plan.md`'s Technical Context carried a security-consideration subsection documenting the
  `core.fsmonitor` and `core.hooksPath` overrides (T070, above) but not the content-filter detection
  route (T071, above); `contracts/interfaces.md` section 4's "Reads, in order" item 3 still
  described the lookup as a single `status` invocation and claimed it was "the only place in this
  feature `git` is invoked," no longer true once filter detection and the branch-only fallback it
  can take are counted; section 3's `render_info` entry did not mention the `unknown` dirty-state
  word at all; section 5's `git-status.tsv` format bullet still stated `dirty` is `1`/`0` or empty,
  omitting `unknown`; and `data-model.md`'s Git Status entity described `dirty` as "a boolean."
  Traces to `plan.md`'s Technical Context, `contracts/interfaces.md` sections 3, 4 and 5, and
  `data-model.md`'s Git Status entity, gap type missing (the filter-detection route, section 4's
  git-invocation count, and the `unknown` sentinel) and contradicts (the "only place `git` is
  invoked" claim and the "boolean" claim).

  **Decision**: Recorded and corrected directly (none of these three documents carries this task
  list's own append-only rule — the same precedent `contracts/interfaces.md`'s own corrections
  throughout Phases 10 and 14 already established for that document, and T047 established for
  `plan.md`). `plan.md` gains a third security-consideration paragraph describing the
  filter-detection fix; `contracts/interfaces.md` section 4's item 3 is rewritten to enumerate every
  git invocation the lookup can make (filter detection, the branch-only fallback, and the ordinary
  `status` call) and each one's overrides; section 3's `render_info` entry and section 5's format
  bullet both gain the `unknown` sentinel; `data-model.md`'s Git Status entity states `dirty`'s
  three possible values and gains a validation-rule bullet describing the filter-detection route.

Verified: `tests/run.sh` passes, thirty-nine of thirty-nine cases, with no tmux server reachable, no
fuzzy finder on the executable search path, and no version-control binary reachable — the same
environment-independence every earlier phase's own verification already relied on. No script or
test file is touched by this phase; every change is confined to `specs/003-three-pane-layout/`'s
own documents (`plan.md`, `contracts/interfaces.md`, `data-model.md` and this task list).

## Phase 16: Convergence

**Purpose**: Phase 15 reconciled this feature's documents against `scripts/preview.sh` and
`scripts/lib.sh` as they stood on 2026-09-24, but the git lookup changed substantially again the
same day, after Phase 15's own reconciliation pass was written and closed. Phase 15's own
description of filter detection (T071/T074, above — a single pass listing every tracked file, then
resolving and checking each one's `filter` attribute against `unspecified`/`unset`) is **superseded
by this phase**: that design has since been replaced outright for performance, and extended for two
further findings (a submodule-execution route, and a memo-file spoof via an embedded tab), none of
which Phase 15 could have described, since none of them existed yet when Phase 15 was written.
Nothing in Phase 15 is corrected in place — this project's task list is append-only — this phase
only records what has changed since, in five already-made code changes plus the documentation
corrections that follow from them, the same shape Phase 15 itself used for the batch before it.

- [x] T075 The content-filter detection in `scripts/preview.sh` no longer lists every tracked file
  first (performance fix, owner-reported regression, 2026-09-24, superseding Phase 15/T071's own
  description of a single pass over every tracked path). It now enumerates the filter driver NAMEs
  that actually have a `filter.<name>.clean`/`.process` command configured
  (`_tmuxai_git_configured_filter_driver_names`, a single pure `git config --get-regexp` read) and,
  in the ordinary case where nothing is configured, stops there with no per-file cost at all — no
  filter can run for any path regardless of what any `.gitattributes` assigns. Only when a driver is
  configured does it resolve the `filter` attribute across every tracked path and match the results
  against the configured names in one exact pass by `grep` (a compiled tool), never a per-file bash
  loop, replacing a walk MEASURED to add roughly ten seconds to a single preview render against a
  repository with on the order of 160,000 tracked files. This rewrite also closed two further
  bypasses a security audit found in the interim per-file design: detection now resolves the
  repository's own top-level directory (`_tmuxai_git_filter_scope_root`) rather than the selected
  pane's own, possibly nested, subdirectory, since `ls-files` scoped to a subdirectory misses a
  filter assigned anywhere outside it while `status` itself always compares the whole index; and a
  driver name is now confirmed real by checking git's own configuration first, never by trusting
  `check-attr`'s own attribute-value text, which could otherwise be spoofed by a driver name
  colliding with git's own sentinel wording for an unassigned attribute (`unspecified`/`unset`). A
  driver configured under the empty name settles "filtered" outright, with no per-file match needed,
  since git's own attribute syntax can never assign the empty string as a filter value. Traces to
  `scripts/preview.sh`'s `_tmuxai_git_configured_filter_driver_names`/`_tmuxai_git_has_clean_filter`/
  `_tmuxai_git_filter_scope_root` and to `tests/cases/preview-git-detection-scan-scales-without-
  shell-loop.sh`, `tests/cases/preview-git-filter-name-collision-bypass.sh` and
  `tests/cases/preview-git-filter-detection-subtree-scope-bypass.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`. This entry's own findings are part of what T080, below, corrected
  `plan.md`, `contracts/interfaces.md` and `data-model.md` to describe.

- [x] T076 Every step of the rewritten filter-detection path in `scripts/preview.sh` (T075, above)
  has its own exit status checked, and any failure or inconsistency resolves to treating the
  repository as filtered, never to silently reporting "no filter" (security audit, 2026-09-24): an
  ambiguous `git config --get-regexp` exit (neither its documented "matches found" nor "no matches"
  status), a failed `ls-files` or `check-attr` in the per-file pass, a `grep` exit other than its
  documented "no match," and an enumeration that reports success but yields no captured names despite
  that success, are all treated as "filtered" rather than "no filter" — fail closed, never open, the
  same posture every other git call in this lookup already takes. This code change was never recorded
  as a task in this list. Traces to `scripts/preview.sh`'s
  `_tmuxai_git_configured_filter_driver_names`/`_tmuxai_git_has_clean_filter` and to
  `tests/cases/preview-git-detection-step-failure-fails-closed.sh` and
  `tests/cases/preview-git-detection-enumeration-output-lost-fails-closed.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T077 The rewritten filter-detection path in `scripts/preview.sh` (T075, above) creates no
  temporary file anywhere (security audit, 2026-09-24). An earlier version of the same rewrite
  captured the NUL-delimited output of `git config`/`check-attr` into a `mktemp` file, removed with
  `rm -f` at every return point, and was MEASURED to still leak files under fzf's own
  kill-and-restart-on-every-highlight-change cycle: `SIGKILL`, which fzf sends on every highlight
  change, gives a script no chance to run its own cleanup code, so a kill landing between `mktemp`
  and `rm -f` — reachable on every single invocation, not merely a rare race — left that file behind.
  Fixed by streaming that same NUL-delimited output through an anonymous pipe instead, which the
  kernel tears down the instant both ends close, including on `SIGKILL`, leaving nothing for a kill
  to strand. This code change was never recorded as a task in this list. Traces to
  `scripts/preview.sh`'s `_tmuxai_git_configured_filter_driver_names`/`_tmuxai_git_has_clean_filter`
  and to `tests/cases/preview-git-detection-temp-files-not-leaked-on-kill.sh`, gap type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T078 The `status` comparison in `scripts/preview.sh`'s memoized git lookup no longer descends
  into a superproject's submodules (security audit, 2026-09-24). Ordinary `status` also checks each
  submodule for its own dirty state, running inside the submodule's own working tree and consulting
  its own attributes and local configuration; a content filter assigned there is invisible to
  `_tmuxai_git_has_clean_filter` (T075, above) no matter how widely its own scope is drawn, since
  `ls-files` reports a submodule as one opaque gitlink entry, never its own tracked file contents.
  MEASURED: a filter inside a submodule fired during the `status` call. Closed by adding
  `--ignore-submodules=all` to that call, on the command line, which stops `status` from entering any
  submodule's working tree at all. That flag alone would let `status` legitimately report "clean"
  while an entire submodule's worth of state was never examined — true of the files actually
  compared, misleading about the directory as a whole — so `_tmuxai_git_has_submodule` additionally
  detects whether the repository contains any submodule at all (a pure index listing, matched by a
  single compiled-tool pass, the same design as T075's filter check and for the same performance
  reason) and, when it does, routes the lookup through the branch-only `unknown`-dirty path
  (`_tmuxai_git_branch_only`) exactly like a detected content filter, regardless of whether that
  particular submodule assigns a filter of its own. Recursing into the submodule's own repository to
  tell the difference was considered and rejected as the same recursive problem `status` itself has,
  just moved one layer up. Accepted cost, combined with T075's: a repository with a configured
  content filter, git-lfs among them, or with any submodule at all, shows its branch but an unknown
  dirty state. This code change, and the routing it adds, were never recorded as a task in this list.
  Traces to `scripts/preview.sh`'s `_tmuxai_git_has_submodule` and its `--ignore-submodules=all`
  addition to the `status` call, and to `tests/cases/preview-git-submodule-filter-executed.sh`, gap
  type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T079 The memoized lookup's on-disk file, `git-status.tsv`, is no longer a plain
  `path\tbranch\tdirty` tab-separated line (security audit, 2026-09-24, superseding Phase
  15/T069/T074's own description of that shape, which was accurate for the pane-ref-to-path rekeying
  those entries recorded but predates this format change). A directory name may legally contain a
  tab, and a strict split on tab is sound only as long as the path itself never contains one; MEASURED,
  a directory named after another real directory's own full path plus an embedded tab plus a forged
  branch/dirty pair made that other, unrelated directory read back the attacker's forged branch on its
  very next invocation — a display spoof. Fixed by storing the memo as a header line,
  `pathlen\tbranch\tdirty\n`, followed by the path's own raw bytes with no separator of their own:
  `pathlen` is the path's byte length, a plain integer that cannot itself contain a tab or newline,
  and the path is read back by exact byte count rather than by splitting on any byte its own content
  could collide with. A path containing an embedded newline is never written to, or matched against,
  the memo at all — the live lookup still runs for it on every invocation, so the pane in front of the
  user is never wrong, only never cached for it — since command substitution's own trailing-newline
  stripping could otherwise make a stored value spuriously match a different, shorter path. This code
  change was never recorded as a task in this list. Traces to `scripts/preview.sh`'s memo-file
  read/write block and to `tests/cases/preview-git-memo-tab-embedded-path-no-false-branch.sh`, gap
  type missing.

  **Decision**: Recorded. No code change follows from this entry; the fix is already in place and
  covered by `tests/run.sh`.

- [x] T080 `plan.md`'s third security-consideration paragraph, `contracts/interfaces.md` section 4's
  filter-detection entry and section 5's `git-status.tsv` format bullet, and `data-model.md`'s Git
  Status and Memoized Git Lookup entities all still described the git lookup exactly as Phase 15 left
  it: a single pass listing every tracked file for filter detection, no submodule handling at all, and
  a plain tab-separated memo line — none of T075 through T079, above, were reflected anywhere in this
  feature's documents. Traces to `plan.md`'s Technical Context, `contracts/interfaces.md` sections 3,
  4 and 5, and `data-model.md`'s Git Status and Memoized Git Lookup entities, gap type missing (the
  rewritten filter-detection mechanism, the fail-closed step checking, the removal of temporary files,
  submodule detection and its `unknown`-dirty cost, and the length-prefixed memo format) and
  contradicts (the "lists every tracked file" and "asks... whether any tracked path resolves the
  filter attribute to anything other than `unspecified`/`unset`" descriptions, both no longer true of
  the code).

  **Decision**: Recorded and corrected directly (per the same precedent T074/Phase 15 established:
  none of these three documents carries this task list's own append-only rule). `plan.md`'s third
  security consideration is rewritten to describe the enumerate-first, fail-closed, no-temp-file
  design and gains a fourth security consideration describing submodule detection; its Storage section
  gains a description of the length-prefixed memo format. `contracts/interfaces.md` section 4's item 3
  is rewritten to enumerate filter detection, submodule detection and the ordinary `status` fallback,
  replaces its stale "up to five" git-invocation count with a description of what varies it, and its
  `render_info` entry (section 3) and `git-status.tsv` format bullet (section 5) are both corrected for
  the submodule case and the new memo shape. `data-model.md`'s Git Status entity gains validation-rule
  bullets for the rewritten filter-detection mechanism and the new submodule route; its Memoized Git
  Lookup entity is rewritten for the length-prefixed format.

Verified: `tests/run.sh` passes, forty-seven of forty-seven cases, with no tmux server reachable, no
fuzzy finder on the executable search path, and no version-control binary reachable — the same
environment-independence every earlier phase's own verification already relied on. No script or test
file is touched by this phase; every change is confined to `specs/003-three-pane-layout/`'s own
documents (`plan.md`, `contracts/interfaces.md`, `data-model.md` and this task list).
