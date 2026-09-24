---

description: "Task list template for feature implementation"
---

# Tasks: AI Agent Status Popup

**Input**: Design documents from `/specs/001-agent-status-popup/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/interfaces.md, quickstart.md

**Tests**: Test tasks are included, but deliberately only for logic that runs without tmux. The
constitution's Principle IV requires automated tests for tmux-independent logic and permits a
declared manual check for the glue that cannot run without a live server. Do not write a test
that mocks tmux in order to claim coverage of the popup, the refresh, the jump or the preview;
those are verified by hand, and each user story phase ends with the live check that does it.

**Organization**: Tasks are grouped by user story so each story can be implemented, tested and
delivered independently.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to
- Exact file paths appear in every task description

## Path Conventions

Paths are relative to the repository root and follow the Source Code layout in
`specs/001-agent-status-popup/plan.md`: the plugin entry point `tmuxai.tmux` at the root, helper
scripts under `scripts/`, tests under `tests/`. There is no source and library split, because
there is no library to share.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The repository skeleton and the test harness, so every later task has somewhere to
land and a way to be verified.

- [X] T001 Create the plugin skeleton at the repository root: the directories `scripts/`, `tests/`, `tests/fixtures/` and `tests/cases/`, matching the Source Code layout in `specs/001-agent-status-popup/plan.md`
- [X] T002 Create the dependency-free test runner at `tests/run.sh`: it takes no arguments, sources `scripts/lib.sh`, runs every case in `tests/cases/`, prints expected versus actual for failing cases only, and exits non-zero if any case fails. It must require neither a tmux server nor fzf, per `specs/001-agent-status-popup/research.md` R10
- [X] T003 [P] Create `scripts/lib.sh` as a sourceable library that does nothing at load time, issues no tmux command, and requires no terminal, no running server and no cache file. This no-side-effects property is a contract, not a habit, per section 5 of `specs/001-agent-status-popup/contracts/interfaces.md`
- [X] T004 [P] Record a real pane listing into `tests/fixtures/panes-mixed.txt` from a live tmux server. It must contain at least one pane for each of claude, pi and opencode alongside several ordinary shell panes that must not match. Per `specs/001-agent-status-popup/quickstart.md`, never hand-write a fixture into a shape the real tools would not produce
- [X] T005 [P] Record two captured pane snapshots into `tests/fixtures/`, one from a quiet agent pane and one from a pane actively producing output, for the classifier tests to use

**Checkpoint**: The skeleton exists and `tests/run.sh` runs, reporting zero cases.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The agent table and the two pure functions every user story sits on. Nothing can be
listed until a pane listing can be parsed and an agent recognised.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T006 Define the recognised agent table in `scripts/lib.sh` with exactly three rows whose name values are `claude`, `pi` and `opencode`. Per `specs/001-agent-status-popup/data-model.md`, recognition is an exact match of the pane's reported foreground command against name, and this table is the single place those names are defined (FR-005). Adding an agent later means adding one row and verifying it against a live pane
- [X] T007 [P] Write a failing test at `tests/cases/parse-pane-list.sh` asserting that parsing `tests/fixtures/panes-mixed.txt` yields one record per pane carrying pane reference, session, window index and name, pane index, reported command, current path and title. Confirm it fails before T008
- [X] T008 Implement the pane-list parsing function in `scripts/lib.sh` to make `tests/cases/parse-pane-list.sh` pass. It accepts the listing on standard input and never invokes tmux itself
- [X] T009 [P] Write a failing test at `tests/cases/match-agent.sh` asserting that, given the parsed fixture, exactly the claude, pi and opencode panes are recognised and every shell pane is rejected. Confirm it fails before T010
- [X] T010 Implement agent matching in `scripts/lib.sh` against the T006 table to make `tests/cases/match-agent.sh` pass. Do not read a process table and do not inspect a process tree: `specs/001-agent-status-popup/research.md` R2 records that all three agents report their own name, and that the pane process id is the shell, never the agent
- [X] T011 Create the plugin entry point `tmuxai.tmux` at the repository root: it reads the key-binding option, falls back to a built-in default when that option is unset, installs exactly one binding, and returns. It starts nothing and writes nothing, per section 1 of `specs/001-agent-status-popup/contracts/interfaces.md`
- [X] T012 Create `scripts/popup.sh` carrying its precondition checks only: confirm fzf is present and a tmux server is reachable, emitting one readable line and a non-zero exit when either is missing, never a trace (FR-017)

**Checkpoint**: A pane listing parses, agents are recognised, and the key binding reaches a
script that fails readably. User story work can begin.

---

## Phase 3: User Story 1 — See every running agent in one place (Priority: P1) 🎯 MVP

**Goal**: One keystroke from anywhere lists every pane on the server running a recognised agent,
naming the agent and where it lives, and says so plainly when there are none.

**Independent Test**: Start agents in three different sessions, press the key from an unrelated
fourth pane, and confirm all three appear with the correct session, window and pane and nothing
else does. Stop them all and confirm an explicit no-agents message rather than an empty box.

### Tests for User Story 1

- [X] T013 [P] [US1] Write a failing test at `tests/cases/render-row.sh` asserting the lister's line format: tab separated, with the pane reference first so it can serve as the identity column for cursor tracking, then state, agent, session, window, pane, title and path, per section 2 of `specs/001-agent-status-popup/contracts/interfaces.md`. Confirm it fails before T015
- [X] T014 [P] [US1] Write a failing test at `tests/cases/drop-invalid-rows.sh` asserting the validation rules in `specs/001-agent-status-popup/data-model.md`: a row without a pane reference is dropped, a row whose agent is not one of the three is dropped, and panes tmux reports as dead are excluded before classification. Confirm it fails before T015

### Implementation for User Story 1

- [X] T015 [US1] Implement the row rendering and row validation functions in `scripts/lib.sh` to make T013 and T014 pass
- [X] T016 [US1] Create `scripts/list-agents.sh`: read the pane listing for all sessions with an explicit format string, pipe it through the pure functions, and write the rows to standard output. Exit zero even when the inventory is empty, and non-zero only when it could not be gathered at all, per section 2 of `specs/001-agent-status-popup/contracts/interfaces.md`. Emit a fixed placeholder in the state column for now; real states are User Story 2
- [X] T017 [US1] Extend `scripts/popup.sh` to open fzf inside a tmux popup seeded by `scripts/list-agents.sh`, sized as a proportion of the terminal and clamped by the script, because tmux's behaviour when a requested popup exceeds the terminal could not be confirmed (`specs/001-agent-status-popup/research.md` R4)
- [X] T018 [US1] Handle the empty inventory in `scripts/popup.sh`: when the lister produces no rows, show an explicit statement that no agents are running rather than an empty list (FR-006). `scripts/list-agents.sh` must not do this itself; empty output is valid output
- [X] T019 [US1] Verify in a live session against the Story 1 checks in `specs/001-agent-status-popup/quickstart.md` and state the result explicitly when reporting the work

**Checkpoint**: The inventory works end to end. States, jumping and preview are not present yet,
and the feature is already useful.

---

## Phase 4: User Story 2 — Tell the agents that need me apart from the ones still thinking (Priority: P2)

**Goal**: Every row carries working, waiting or done, and the list keeps itself current once a
second while it stays open.

**Independent Test**: With the popup open, an agent actively producing output reads working; when
it stops, that row becomes done on its own within about two seconds with no keystroke; an agent
blocked on a prompt reads waiting. An agent started elsewhere appears without reopening.

### Tests for User Story 2

- [X] T020 [P] [US2] Write a failing test at `tests/cases/cache-roundtrip.sh` asserting the record format in section 6 of `specs/001-agent-status-popup/contracts/interfaces.md` — tab separated pane reference, fingerprint, moment of last change — and asserting that absent, empty or unparseable content is not an error but a first sighting of that pane. Confirm it fails before T022
- [X] T021 [P] [US2] Write a failing test at `tests/cases/classify-state.sh` asserting the classification order in `specs/001-agent-status-popup/research.md` R9: waiting is tested first, working is a fingerprint that changed within the last two ticks, and done is the fall-through. Include the case that matters most — a waiting prompt whose display animates must still classify as waiting, not working. Confirm it fails before T023

### Implementation for User Story 2

- [X] T022 [US2] Implement the cache read and write helpers in `scripts/lib.sh` to make T020 pass. The file is written in full each tick and never appended to, so records for panes absent from a tick disappear and it cannot grow without bound
- [X] T023 [US2] Implement the classifier in `scripts/lib.sh` to make T021 pass, with exactly the three values working, waiting and done and no unknown member. Anything unclassifiable falls through to done, which `specs/001-agent-status-popup/data-model.md` records as the safe direction
- [X] T024 [US2] Add the waiting signatures for claude, pi and opencode to the table in `scripts/lib.sh`, matched against the tail of captured content. Record beside them that this is the design's known fragile point per `specs/001-agent-status-popup/research.md` R9, that it fails safe because a missed prompt reads as done rather than crashing, and that pi was observed rendering a boxed "Ready for input" indicator as a starting signature
- [X] T025 [US2] Extend `scripts/list-agents.sh` to capture content from detected agent panes only, fingerprint it, consult and rewrite the cache, and emit the real state. It must read no process table and send nothing to any pane, per section 2 of `specs/001-agent-status-popup/contracts/interfaces.md`
- [X] T026 [US2] Add the one-second refresh to `scripts/popup.sh` by binding fzf's `every(1)` timer event to a synchronous reload of `scripts/list-agents.sh`, and pin cursor tracking to the pane-reference column so the selection does not move out from under the user every tick (`specs/001-agent-status-popup/research.md` R5)
- [X] T027 [US2] Verify in a live session against the Story 2 checks in `specs/001-agent-status-popup/quickstart.md` and state the result explicitly when reporting the work

**Checkpoint**: The popup answers the question the feature exists for — which agent wants me —
without the user touching anything.

---

## Phase 5: User Story 3 — Jump straight to the agent I picked (Priority: P3)

**Goal**: Move the cursor to an agent, confirm, and land in its pane with the popup gone.

**Independent Test**: With agents in several sessions, open the popup, move the selection to one
in a different session, confirm, and verify the client is now in exactly that pane. Reopen and
dismiss without choosing, and verify nothing changed.

### Implementation for User Story 3

- [X] T028 [US3] Record the invoking client in `scripts/popup.sh` before the popup opens, so the later switch targets the client that opened it rather than whichever is implicitly current when several clients are attached (`specs/001-agent-status-popup/research.md` R7)
- [X] T029 [US3] Implement the switch in `scripts/popup.sh` after fzf exits carrying a selection, using the defensive sequence of switching the session, then selecting the window, then selecting the pane, per `specs/001-agent-status-popup/research.md` R7. Superseded (security review, 2026-09-23): replaced by a single switch against the pane's own identifier, per `specs/001-agent-status-popup/research.md` R7's own superseded note, because the three-step sequence's window step could be made to target the wrong session when a session name contained a colon; this task's original implementation no longer holds.
- [X] T030 [US3] Handle in `scripts/popup.sh` a pane that vanished between the last refresh and the switch: report it in one readable line and leave the client exactly where it was (FR-012)
- [X] T031 [US3] Handle dismissal without a selection in `scripts/popup.sh`: exit zero having changed nothing at all, leaving the user in the pane they started from (FR-011)
- [X] T032 [US3] Verify in a live session against the Story 3 checks in `specs/001-agent-status-popup/quickstart.md`, including closing a listed pane from elsewhere while the popup is open, and state the result explicitly when reporting the work

**Checkpoint**: Identifying an agent and reaching it are now one motion.

---

## Phase 6: User Story 4 — Peek at what an agent is saying without leaving the list (Priority: P4)

**Goal**: See the selected agent's recent output on request, and return to the list with the same
row still selected.

**Independent Test**: Select an agent that has produced output, request the preview, confirm it
shows that pane's recent output, dismiss it, and confirm the same row is still selected.

### Implementation for User Story 4

- [X] T033 [P] [US4] Create `scripts/preview.sh` taking one pane reference as its argument and writing that pane's recent output to standard output, bounded to a fixed number of scrollback lines with colour preserved, per section 3 of `specs/001-agent-status-popup/contracts/interfaces.md`
- [X] T034 [US4] Handle the degenerate cases in `scripts/preview.sh`: a pane that no longer exists, and a pane that has produced nothing, each yielding a short human-readable line rather than an error or silence
- [X] T035 [US4] Wire the preview window into the fzf invocation in `scripts/popup.sh`, driven by the selected row's pane reference, and confirm dismissing the preview returns to the list with the same row still selected
- [X] T036 [US4] Verify in a live session against the Story 4 checks in `specs/001-agent-status-popup/quickstart.md` and state the result explicitly when reporting the work

**Checkpoint**: All four stories are independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: The guarantees that span every story. The four verification tasks here matter more
than the feature tasks above, because they are what catch this plugin doing harm rather than
merely failing.

- [X] T037 [P] Write `README.md` at the repository root covering installation with a plugin manager, the default key binding, the two options in section 8 of `specs/001-agent-status-popup/contracts/interfaces.md`, and the fzf prerequisite
- [X] T038 Implement and verify clean unload in `tmuxai.tmux`: removing the plugin and reloading the configuration must leave no key binding, hook or option behind (FR-018)
- [X] T039 Audit every tmux command the plugin issues in `scripts/` and `tmuxai.tmux` against the allowed list in section 7 of `specs/001-agent-status-popup/contracts/interfaces.md`. Anything that sends keys to a pane, resizes a pane, or enables a monitoring option violates FR-015 or FR-016 and must be removed
- [X] T040 Verify the no-harm guarantee described under Verify the non-negotiables in `specs/001-agent-status-popup/quickstart.md`: record an agent pane's content, run the popup for a minute with repeated previews, dismiss, and confirm the content and the agent's state are identical and no keystroke was received (SC-007)
- [X] T041 Verify the no-leak guarantee from `specs/001-agent-status-popup/quickstart.md`: hold the popup open for ten minutes, close it, and confirm no plugin process remains and the cache holds only panes that currently exist (SC-009, FR-019)
- [X] T042 Verify the failure path from `specs/001-agent-status-popup/quickstart.md`: make fzf unavailable on the path, press the key, and confirm one readable line naming the missing dependency and no trace (FR-017)
- [X] T043 [P] Confirm `tests/run.sh` passes with no tmux server running and no fzf installed. That property is what makes the suite a real regression net rather than a restatement of the implementation (`specs/001-agent-status-popup/research.md` R10)
- [X] T044 Run the whole of `specs/001-agent-status-popup/quickstart.md` end to end and record which checks were automated and which were manual, as the constitution's Principle IV requires of every completed change

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies. Starts immediately.
- **Foundational (Phase 2)**: Depends on Setup. Blocks every user story.
- **User Story 1 (Phase 3)**: Depends on Foundational only.
- **User Story 2 (Phase 4)**: Depends on User Story 1, because states are rendered into rows the lister already produces. This is the one genuine inter-story dependency in the feature.
- **User Story 3 (Phase 5)**: Depends on Foundational and on the popup existing from User Story 1. Independent of Stories 2 and 4.
- **User Story 4 (Phase 6)**: Depends on Foundational and on the popup existing from User Story 1. Independent of Stories 2 and 3.
- **Polish (Phase 7)**: Depends on whichever stories were taken.

### Within Each User Story

- Tests, where a phase has them, are written first and must fail before the implementation that satisfies them.
- Pure functions in `scripts/lib.sh` come before the scripts that call them.
- The live-session check closes each story, and its result is stated when the work is reported.

### Parallel Opportunities

- T003, T004 and T005 in Setup are independent of each other.
- T007 and T009 in Foundational are independent test-writing tasks, as are their sibling pairs T013 with T014 and T020 with T021.
- Stories 3 and 4 are independent of each other and of Story 2 once Story 1 has landed, so they can proceed in either order or at the same time.
- T037 and T043 in Polish are independent of everything else in that phase.

### Parallel Example: User Story 2

Once Story 1 has landed, these two can be written at the same time because they touch different
files and neither depends on the other:

- Write the cache format test in `tests/cases/cache-roundtrip.sh`
- Write the classification order test in `tests/cases/classify-state.sh`

Their implementations, T022 and T023, both land in `scripts/lib.sh` and so are not parallel.

---

## Implementation Strategy

### MVP First

1. Complete Phase 1 and Phase 2.
2. Complete Phase 3, User Story 1.
3. Stop and use it. An inventory of every running agent with its location, from one keystroke, already removes the chore of hunting through sessions.

### Incremental Delivery

1. Setup and Foundational give a parser, an agent table and a readable failure path.
2. Story 1 gives the inventory. This is the MVP.
3. Story 2 gives the states and the live refresh, and is where the feature earns its keep.
4. Story 3 gives the jump. Story 4 gives the preview. Either order.
5. Polish converts the guarantees from intentions into checked facts.

### A Note on Sequencing

This is a single-maintainer plugin, so the parallel opportunities above are about which tasks can
be reordered freely, not about staffing. The constitution's second principle asks for changes
small enough to reason about in one sitting and reload into a live session immediately, and the
phases are cut to that size deliberately.

---

## Notes

- [P] marks tasks touching different files with no dependency on each other.
- Every task names the file it changes, and cites the design document that constrains it.
- The verification tasks are not optional and are not a formality: FR-015 and FR-016 are the difference between a plugin that watches agents and one that disturbs them.
- Commit after each task or logical group, in the small reversible steps the constitution's fifth principle requires.
- Stop at any checkpoint. Every checkpoint is a working plugin, just a smaller one.

---

## Phase 8: Convergence

**Purpose**: Gaps found by assessing the code as built against the specification, the plan and
the constitution, rather than against these task checkboxes, which by themselves only confirm
that work was marked done. The first finding below is at the level of the constitution itself.

- [ ] T045 CRITICAL Run the interactive acceptance checks that no automated run can perform, and record the outcome: pressing the bound key and seeing the popup; the cursor following movement and staying on the same agent across a once-per-second refresh; confirming an entry lands the client in that exact pane; dismissing without changing anything; the preview toggle showing and hiding while the row stays selected; a working agent becoming done on screen; and an agent started elsewhere appearing without reopening. Traces to the User Story 1 through 4 acceptance scenarios and to Constitution Principle IV, which holds no change complete until it has been exercised in a live session; this also covers the timing criteria SC-001, SC-004 and SC-005, and the literal ten-minute open-popup form of SC-009, for which a sustained-tick equivalent was substituted. Gap type: partial
- [x] T046 Capture the real waiting prompts for claude and opencode from live agents and populate their entries in the agent table in `scripts/lib.sh`. opencode's entry is currently empty, so opencode can never report waiting at all, and claude's is provisional and has never been matched against a real prompt. Traces to FR-004. Gap type: partial
- [x] T047 Detect a terminal too small to draw the popup and emit one readable line instead, in `scripts/popup.sh`. The existing clamp only enforces a percentage floor and does not check absolute terminal size, so a very small terminal currently gets a clipped popup rather than a message. Traces to the spec's Edge Cases. Gap type: missing
- [x] T048 Give the inventory an explicit, stable ordering in `scripts/list-agents.sh`. Row order currently depends on whatever order tmux returns panes in, which was observed stable but is not guaranteed by the code. Traces to FR-014. Gap type: partial
- [X] T049 Review `parse_pane_list` and `match_agents` in `scripts/lib.sh`, which have no production caller — the lister does its matching inside `filter_valid_rows` instead — and either wire them into the production path or remove them together with their tests. Removing them means deleting existing test files, which requires the project owner's agreement first, so this task is a decision before it is a change. Traces to Constitution Principle I. Gap type: unrequested

---

## Phase 9: Convergence — Pre-Commit Review Findings

**Purpose**: Gaps found by an automated pre-commit reviewer while evaluating this directory's
design documents for commit, distinct from Phase 8's post-implementation assessment above.
Fixing every finding below is deliberately deferred — the commit carrying these design
documents proceeds without them, on the project owner's explicit authorisation — so this phase
exists to make sure the deferral is recorded rather than silently dropped. The first two
findings are security-relevant and are recorded first, as the most severe.

- [ ] T050 CRITICAL Escape, or otherwise reject, tab and newline characters in the pane title and working-directory fields before they are placed into the tab-separated rows `scripts/list-agents.sh` emits (rendered by `render_row` in `scripts/lib.sh`, contracts/interfaces.md section 2). Unescaped, a title containing a tab shifts every later field on that row, and one containing a newline forges an entire additional row. Because the first field is the pane reference that `scripts/popup.sh` (T029) uses to decide which pane the user is switched to on selection, a forged row could send the user to the wrong pane. Pane titles are set by the program running inside the pane via escape sequences (research.md R2 records the title as attacker-influenceable display text), so this is influenceable rather than merely theoretical — but reachability was not conclusively demonstrated during review: setting a tab-bearing title through tmux's own title-setting command appeared to be rejected. The first step is establishing whether the vector is reachable at all before a fix is designed. Traces to contracts/interfaces.md section 2, FR-009, research.md R2. Gap type: missing
- [ ] T051 CRITICAL Decide, and record the decision in the documents, whether `scripts/preview.sh`'s escape-sequence passthrough should be restricted or explicitly accepted as risk. `scripts/preview.sh` captures with `tmux capture-pane -p -e`, preserving every colour and other escape sequence present in the observed pane's content, and `scripts/popup.sh` (T035) feeds that straight into fzf's preview window, which renders it directly in the user's own terminal. Untrusted content the agent (or anything upstream of it) put on screen therefore reaches the user's terminal emulator unfiltered — a different concern from FR-015/R6, which protect only the *observed pane* from being disturbed, not the *user's own terminal* from what it is asked to render. No document currently states whether this passthrough is an accepted, deliberate risk or something that should be constrained. Do not presume which; that decision belongs to the project owner. Traces to contracts/interfaces.md section 3, research.md R6. Gap type: unrequested
- [x] T052 Correct the documents' claim that a plugin manager runs `uninstall.tmux` automatically when the plugin is removed. `tmuxai.tmux`'s own comment states TPM "runs [uninstall.tmux] automatically when the plugin is removed"; `uninstall.tmux`'s comment, quickstart.md's "It comes out cleanly" section, and contracts/interfaces.md section 1 all repeat variants of the same premise. Reading TPM's own `clean_plugins.sh` confirms this is false: it only deletes the plugin's directory and never invokes any script inside it. Following the quickstart as written therefore leaves the key binding in place after the plugin is removed. The documents must describe the real removal procedure — running `tmux run-shell <plugin_dir>/uninstall.tmux` by hand before, or instead of, removing the plugin directory. Traces to contracts/interfaces.md section 1, FR-018, quickstart.md "It comes out cleanly". Gap type: incorrect
- [x] T053 Handle, or document as a limitation, the loss of a stale key binding when `@tmuxai-key` changes. `tmuxai.tmux` unconditionally runs `tmux bind-key` for whichever key is currently configured and overwrites `@tmuxai-bound-key` with it on every load — it never unbinds whatever key was previously recorded there. If the user changes `@tmuxai-key` and reloads, the previous key stays bound to the popup, is no longer recorded anywhere (the tracking option now holds only the new key), and `uninstall.tmux` — which only ever unbinds the single key currently in `@tmuxai-bound-key` — can never reach it. Separately, `tmux bind-key` silently overwrites whatever binding, if any, already existed on that key before the plugin ever loaded, and neither script saves or restores it, so FR-018's "restoring the prior state exactly" does not hold for a key that was bound to something else beforehand. Traces to contracts/interfaces.md sections 1 and 8, FR-018. Gap type: missing
- [ ] T054 Document, or fix, that an agent finishing while the popup is closed still reads as working for about two seconds the next time the popup is opened. `scripts/list-agents.sh` only rewrites the cache file while it runs, and it only runs while the popup is open (via fzf's `every(1)` reload) — the cache is untouched while the popup is closed. When the popup reopens, the first tick's fresh content fingerprint no longer matches whatever was cached when the popup last closed, so `classify_state`'s two-tick grace window (research.md R9, data-model.md "Activity State") reads that pane as working — even if the agent finished and went quiet well before the popup reopened — until it settles about two seconds later. No document currently mentions this behaviour. Traces to research.md R8/R9, data-model.md "Sample Record" Lifecycle. Gap type: missing
- [ ] T055 Fix, or document as a limitation, that the pi waiting signature also matches a merely-idle pi pane. `_tmuxai_agents[pi]` in `scripts/lib.sh` is the literal substring "Ready for input", matched by `waiting_matched` against the pane's last five lines regardless of whether pi is actually blocked on a decision or simply sitting idle at rest — pi appears to render the same boxed indicator in both cases. Because the waiting check runs before working/done in `classify_state` (R9's deliberate order), pi effectively never reaches done: an idle pi pane reads as waiting indefinitely. This contradicts spec.md's Assumptions, which claim pi's signature is "confirmed ... [against] direct observation of that agent genuinely blocked on the user," and User Story 2's Acceptance Scenario 3, which expects waiting to read distinctly from both working and done. Traces to spec.md FR-004 and User Story 2 Acceptance Scenario 3, data-model.md "Recognised Agent Set", `scripts/lib.sh`. Gap type: partial
- [ ] T056 Restate the working/done timing figures in the terms the code actually uses. research.md R9 and data-model.md "Activity State" describe the smoothing window as "the last two ticks" and derive worst-case figures (2 seconds, then 3 seconds) by treating a tick as a fixed one-second unit. The code does not count ticks: `classify_state`'s second argument is `$((now - changed_at))` (`scripts/list-agents.sh`), a plain difference between two `date +%s` readings taken whenever the lister happens to run — a whole-second wall-clock delta, not a counter incremented once per refresh cycle. The two coincide only when the lister runs at an exact, uninterrupted one-second cadence, which T054 above shows is not always true. Restate research.md R9 and data-model.md's Activity State section in terms of elapsed seconds between the lister's invocations, not ticks. Traces to research.md R9, data-model.md "Activity State", `scripts/lib.sh` `classify_state`. Gap type: incorrect
- [ ] T057 Write the cache file atomically and create it with owner-only permissions. `write_cache` in `scripts/lib.sh` (contracts/interfaces.md section 6) writes new content directly into the cache file in place (`cat >"$path"`) with no temporary-file-plus-rename step, so a crash or power loss partway through a write leaves a truncated, partially-overwritten file rather than either the old or the new complete content. Neither `scripts/list-agents.sh`'s `mkdir -p "$_tmuxai_cache_dir"` nor `write_cache` sets restrictive permissions on the directory or file, so both are created under the ambient umask rather than explicitly owner-only. Traces to contracts/interfaces.md section 6, research.md R8. Gap type: missing
