---

description: "Task list for answering Claude questions from the popup (alt-q)"

---

# Tasks: Answer Claude Questions from the Popup

**Input**: Design documents from `/specs/007-popup-answer-question/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/interfaces.md, quickstart.md, captures/ (with findings.md)

**Tests**: Mandatory. TDD is the project rule: every new test case file under `tests/cases/` is written first and run to confirm it FAILS for the right reason (the function or verb does not exist yet) before the code it covers. Pure logic gets `tests/cases/*.sh` cases (protocol: each file defines `expected()` and `actual()`, see `tests/run.sh`). Glue that only talks to tmux or fzf is verified by the live checks and reported as manual (Constitution IV).

**Organization**: Tasks are grouped by user story. US1 (P1) is the MVP: pick one option. US2 (P2) is the clear refusals. Gates come before any code.

## Format: `- [ ] T### [P?] [US#?] Description with file path`

- **[P]**: can run in parallel (different file, no dependency on an unfinished task)
- **[US#]**: story label, used only in story phases
- Existing test files and `tests/fixtures/actions-sandbox.sh` are immutable. Every test task adds new files. If any task would need an existing test file changed, it stops and asks the user.
- Nothing is staged or committed by these tasks. Commits happen only on the owner's explicit confirmation. The user pushes.

## Path Conventions

- Scripts: `scripts/lib.sh` (+ `claude_question_options`), `scripts/actions.sh` (+ verb `answer`), `scripts/popup.sh` (+ `alt-q` bind and legend entry), `README.md`
- Unchanged: `scripts/focus-guard.sh`, `scripts/list-agents.sh`, `scripts/preview.sh`, `tmuxai.tmux`, `uninstall.tmux`, `tests/run.sh`, `tests/fixtures/actions-sandbox.sh`, and `claude_screen_kind` (FR-014)
- New cases: `tests/cases/<name>.sh`. New fixtures: `tests/fixtures/claude-ask-*-2.1.339.txt`
- Evidence sources: `specs/007-popup-answer-question/captures/*.txt` (plain captures; the `.esc.txt` copies are not used)

## Who runs the live checks

- **User only** (owner's own tmux server and real Claude panes; automated agents never touch them): L0, L1, L2, L3, L4, L5, L6, L7, L9.
- **An agent may run it, on a throwaway server only** (`tmux -f /dev/null -L <name>`, own socket, never the owner's server, never his Claude panes): L8, and the FR-015 uninstall comparison (T050). Never start a throwaway server with the user's config: tmux-continuum restored real sessions into one once (findings "Incident note"). A tester once ran a plugin load and unload against the owner's default server by mistake (spec 006, T057): every command of a throwaway run names `-L <name>` explicitly.
- Run live checks through `tmux run-shell` so they see the server environment (quickstart.md). Captures for fixtures are taken with plain `tmux capture-pane -p -t <pane>`, never `-J`.

---

## Phase 1: Setup

**Purpose**: baseline and precondition

- [x] T001 Run `bash tests/run.sh` from the repo root and record the pass count (every case must pass) in the Notes section of `specs/007-popup-answer-question/tasks.md`. This is the baseline for every later "suite stays green" check.
- [x] T002 **Gate (precondition).** Confirm spec 006 is committed with its focus-guard fix, so 007's diff does not mix with 006's: `git status --short` shows nothing outside `specs/007-popup-answer-question/`, `git log` holds the 006 commits, and `scripts/popup.sh` gives `alt-r`, `alt-a` and `alt-x` the guard form `${guard_q} check {1} && ` that the plan and contracts rely on. If not, stop and ask the owner (plan implementation order step 1).

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the live gates, the fixtures, and the pure parser `claude_question_options` with the `claude_screen_kind` pin. Both stories read the parser's verdicts.

**CRITICAL**: no story phase starts before this phase is complete. **L0 gates all implementation. L8 gates the parser.**

### Gates (before any code)

- [x] T003 **Gate L0, capture half. USER ONLY, blocks all implementation (T005 onward).** On your own tmux server, in a fresh Claude test session in a scratch folder (not a working session), raise one single-select question in each launch kind you use: plain foreground `claude`; `claude attach` of a `claude --bg` session; a job started from the agent view (the `☐`-chip fixture came from a job session, so do not skip it). Prompt: `Use your AskUserQuestion tool to ask one single-select question "Which color?" with header Color and exactly 2 options: Red and Blue (each with a short description). Do nothing else.` Capture each with `tmux capture-pane -p -t <pane> > /tmp/l0-<kind>.txt`, check by eye (`Ask · <header>` under a rule, numbered options, `Type something else` last, no "Chat about this", footer `↑/↓ to navigate · Enter to select · Esc to cancel`), then answer in the pane. A `☐ <header>` or "Chat about this" result in any kind stops everything: the plan is revisited. Keep the captures out of the repo unless vetted for private content. Record the result in the Notes section.
- [x] T004 **Gate L8, free-text focus. An agent may run it, throwaway server only (never the owner's server or Claude panes). Blocks the parser (T006 to T019) and the fixture task T005.** On a `tmux -f /dev/null -L <name>` server, in a scratch session, raise the 4-option question (wording in quickstart.md Prerequisites, 4 options). Press Down until the cursor is on option 4 and capture with plain `capture-pane -p` (last-option capture). Press Down once more so "Type something else" has focus and capture again (free-text-focus capture). Press Esc; send no digit. Compare with `cmp` and record which branch of research R3 rule 6 applies: the `❯` moves onto the free-text row; or stays on the last option while the captures differ in a line rules 2 to 5 already check; or differ only in an unchecked line (one more anchored rule is needed); or are identical (the cursor on the last real option N becomes `unreadable`). Save both captures under `/tmp/` for T005 and record the branch in the Notes section. Kill the server afterwards.

### Fixtures

- [x] T005 Create the ten fixtures in `tests/fixtures/`, each with trailing spaces stripped (`sed 's/ *$//'`) so it equals what production `capture-pane -p` returns (research R8). Eight live copies from `specs/007-popup-answer-question/captures/`: `single-2opt-A.txt` to `claude-ask-single-2opt-2.1.339.txt`; `single-4opt-recommended-A.txt` to `claude-ask-single-4opt-recommended-2.1.339.txt`; `single-4opt-cursor-on-2.txt` to `claude-ask-single-4opt-cursor2-2.1.339.txt`; `attached-bg-single-2opt.txt` to `claude-ask-attached-bg-2.1.339.txt`; `multi-3opt-A-initial.txt` to `claude-ask-multi-2.1.339.txt`; `multi-3opt-D-cursor-on-submit.txt` to `claude-ask-multi-submit-2.1.339.txt`; `multiquestion-2tabs-A.txt` to `claude-ask-tabs-2.1.339.txt`; `single-2opt-A-after-digit2.txt` to `claude-ask-answered-2.1.339.txt`. Plus the two L8 captures from T004: `claude-ask-last-option-2.1.339.txt` and `claude-ask-freetext-focus-2.1.339.txt`. Check each copy holds no private content (scratch path and test prompts only). Do not edit any existing fixture. Depends on T003, T004.

### Tests for the parser (write first; each file new)

Each reconstruction is built inline in its case from a live copy with `sed`, with a header comment saying it is a reconstruction (research R8). Parse outcomes are the data-model verdicts: `single`, `tabs`, `multi`, `unreadable`, `none`. For `single`, line 2 is the question text and then one `N<TAB>label` line per real option, with no "Type something else" line.

- [x] T006 [P] Write failing unit case `tests/cases/claude-question-options-single-live.sh` (plan cases 1 to 4): 2-option fixture gives `single`, question `Which color?`, `1<TAB>Red`, `2<TAB>Blue`; 4-option recommended fixture gives `single` with `1 Apple (Recommended)`, `2 Banana`, `3 Cherry`, `4 Date`; the cursor-on-2 fixture gives the same output as the recommended one; the attached-background fixture (footer is the last line, no rule below it) gives the same output as the 2-option one. Depends on T005.
- [x] T007 [P] Write failing unit case `tests/cases/claude-question-options-multi-tabs.sh` (plan cases 5, 6): the live multi-pick fixtures (cursor on an option, cursor on Submit) each give `multi`; `claude-ask-tabs-2.1.339.txt` and the existing `tests/fixtures/claude-dialog-multiquestion.txt` each give `tabs`. Depends on T005.
- [x] T008 [P] Write failing unit case `tests/cases/claude-question-options-none.sh` (plan case 7): the answered fixture, `claude-idle-prompt.txt`, `claude-working-prompt.txt`, a permission dialog (`claude-permission-dialog-fetch-2.1.339.txt`) and empty input each give `none`. Depends on T005.
- [x] T009 [P] Write failing unit case `tests/cases/claude-question-options-older-layouts.sh` (plan case 8): the existing `claude-question-dialog.txt`, `claude-question-dialog-2.1.339.txt` and `claude-dialog-tasklist.txt` each give `unreadable`. Depends on T005.
- [x] T010 [P] Write failing unit case `tests/cases/claude-question-options-unreadable-numbering.sh` (plan case 9, numbering and label): from the 4-option fixture, option numbers 1, 3, 4, 5 (gap); 1, 1, 3, 4 (repeat); an empty label (`    2.`). Each gives `unreadable`. Data-model rule: "N runs 1, 2, … with no gap or repeat; label non-empty as on screen; at most 8". Add an inline 9-option reconstruction (row 9 or the two-digit row 10) giving `unreadable`. Depends on T005.
- [x] T011 [P] Write failing unit case `tests/cases/claude-question-options-unreadable-structure.sh` (plan case 9, structure): from the 4-option fixture, each `unreadable`: no `Ask · ` header; the header without a rule directly above it; a blank line between two options; an unknown line between options (`    ↓ 2 more`); two rows with `❯ `; no row with `❯ `; the last numbered row changed to `Type something.` or to typed text; checkbox rows (`1. [ ] …`, `5. [ ] Type something else`) under the single-pick footer; an option-shaped line inside the question text (`    1. Use Redis` between `  Which fruit?` and option 1). Depends on T005.
- [x] T012 [P] Write failing unit case `tests/cases/claude-question-options-freetext-focus.sh` (plan case 9, research R3 rules 3 and 6): the reconstruction with the cursor on the free-text row (`  ❯ 5. Type something else`, option 1 as `    1. Apple (Recommended)`) gives `unreadable`; the live `claude-ask-freetext-focus-2.1.339.txt` gives `unreadable`; and `claude-ask-last-option-2.1.339.txt` gives the result the T004 branch dictates (`single` with the cursor on the last option, or `unreadable` when the two L8 captures are identical). State the T004 branch in the header comment. Depends on T005, T004.
- [x] T013 [P] Write failing unit case `tests/cases/claude-question-options-roster-focus.sh` (plan case 9, last item, research R3 rule 1): from the 2-option fixture, roster rows after the footer with the main row `❯ ● main` instead of `  ● main` (the shape `tests/cases/claude-subagents-working-roster-variants.sh` pins) gives `unreadable`. Depends on T005.
- [x] T014 [P] Write failing unit case `tests/cases/claude-question-options-single-variants.sh` (plan case 10): from the 2-option fixture, each gives `single`: the question wrapped onto two lines (joined with one space); five roster rows after the footer, none starting with `❯ `; a task-list block after the footer. Depends on T005.
- [x] T015 [P] Write failing unit case `tests/cases/claude-question-options-control-byte.sh` (plan case 11): a reconstructed label holding a control byte gives `single` with the label as read (cleaning is the caller's job, see T030). Depends on T005.
- [x] T016 [P] Write the pin case `tests/cases/claude-screen-kind-ask-pin.sh` (plan case 12, FR-014 guard): `claude_screen_kind` over the single-pick L fixtures (2-option, 4-option recommended, 4-option cursor2, attached-background) gives `question`; over the multi-pick, multi-submit and tabbed L fixtures gives `other`. This case passes on arrival because `claude_screen_kind` is unchanged: it is a characterization pin, not a RED case. Confirm it passes now and again after T018. Depends on T005.
- [x] T017 Run `bash tests/run.sh`. Confirm every new parser case T006 to T015 FAILS because `claude_question_options` does not exist (not because of a typo in the case), T016 passes, and every pre-existing case still passes. Record the failing list in the Notes section. Depends on T006 to T016.

### Implementation of the parser

- [x] T018 In `scripts/lib.sh` implement the pure function `claude_question_options` per research R3 (pane text on stdin, no tmux call, no side effect at source time, `LC_ALL=C`, literal multibyte strings, every line pattern a whole-line match, trailing ASCII spaces trimmed per line, calls `strip_claude_tasklist` first). Output line 1 is one of `single`, `tabs`, `multi`, `unreadable`, `none`. For `single` only: line 2 the question text, then one `N<TAB>label` line per real option. Data-model constraints: "N runs 1, 2, … with no gap or repeat; label non-empty as on screen; at most 8"; "The free-text row ("Type something else", number N+1) is read as the anchor and never output."; `single` means "one question, one pick, layout L read without doubt, the pane's cursor on an option row". Apply the R3 rule 6 branch recorded by T004 (a cursor on the free-text row or a `❯ ` focus marker on a subagent roster row is `unreadable`). Do not touch `claude_screen_kind` or any existing function. Depends on T017.
- [x] T019 Run `bash tests/run.sh`: T006 to T016 pass, the suite is otherwise green, and `git diff scripts/lib.sh` shows additions only (no line of `claude_screen_kind` changed). Total equals T001's baseline plus the new cases. If any existing case fails, stop and ask before touching it. Depends on T018.
- [x] T020 **Gate L0, parse half. USER ONLY, blocks `actions.sh` (T035 onward).** Run each L0 capture from T003 through `bash -c 'source scripts/lib.sh; claude_question_options < /tmp/l0-<kind>.txt'`. Each must print `single` on line 1. Any other verdict: stop before T021 and report the capture to the owner. Record the result per launch kind in the Notes section. Depends on T019, T003.

**Checkpoint**: gates passed, fixtures and parser in place, `claude_screen_kind` provably unchanged. Stories can start.

---

## Phase 3: User Story 1 - Pick one option of a Claude question (Priority: P1) MVP

**Goal**: `alt-q` shows the question and its real options in the popup terminal, the user types an option's number and Enter, and exactly that digit is sent, behind every check.

**Independent Test**: raise a 2-option question on a scratch Claude session, open the popup, select its row, `alt-q`, type `2`, Enter: Claude receives Blue, the line reads `sent option 2 "Blue" to <project>`, the popup stays open. Repeat with Enter alone: nothing sent, question unchanged.

**Safe default for this phase**: until US2, `answer_screen_check` refuses every verdict other than `single` (and `permission`) with the "could not read" line, so US1 is shippable alone and still sends nothing on any other screen.

### Tests for User Story 1 (write first, confirm they FAIL)

All sandbox cases `source "$repo_root/tests/fixtures/actions-sandbox.sh"`, run the real `scripts/actions.sh answer`, and assert exactly one `display-message -c CLIENT -l …`, empty stderr, exit 0 and zero `ps` calls (plan cases 13 to 26). Reconstructions are written to temp files inside the case.

- [x] T021 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-send.sh` (plan case 13): 2-option fixture, matching fingerprint, stdin `2`: exactly one `send-keys -t %1 -l 2`, no Enter, outcome `sent option 2 "Blue" to myproj`.
- [x] T022 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-every-option.sh` (plan case 14, SC-004): `claude-ask-single-4opt-cursor2-2.1.339.txt` (pane cursor on option 2); for each of stdin `1`, `2`, `3`, `4`: exactly one `send-keys -t %1 -l <n>` and `sent option <n> "<label>"` with the matching label.
- [x] T023 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-picker-text.sh` (plan case 15): the picker text on stdout is the question, then `1. Red` and `2. Blue`, with no `Type something else`, and the prompt ending `(empty cancels): `.
- [x] T024 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-cancel.sh` (plan case 16): stdin an empty line, spaces only, or EOF: no send, outcome `answer cancelled, nothing sent`. Data-model: "EOF, Ctrl-C, or blank after removing spaces | cancelled".
- [x] T025 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-sigint-cancel.sh` (plan case 17): Ctrl-C at the prompt, copying the pattern of `tests/cases/actions-reply-sigint-cancel.sh` (fifo held open, perl resets SIGINT, bounded waits): no send, `answer cancelled, nothing sent`.
- [x] T026 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-bad-number.sh` (plan case 18): on the 2-option fixture, stdin `3` (the free-text number), `0`, `12`, `x`, and an escape sequence: no send, `refused: that is not one of the listed option numbers; nothing sent`, input not echoed. Data-model: "exactly one digit 1..count after removing spaces | the pick"; "anything else (0, count+1, two digits, letters, escape sequences) | refused, input not echoed".
- [x] T027 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-fingerprint-mismatch.sh` (plan case 19): the seen fingerprint differs from the capture's at the keypress: no prompt on stdout, no send, `changed since the last refresh`.
- [x] T028 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-screen-changes.sh` (plan case 20): the capture changes after the prompt (`as_capture_then` the answered fixture, and separately a reconstructed re-ask with other labels): no send, `changed since the last refresh`.
- [x] T029 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-facts-change.sh` (plan case 21): pane facts change after the prompt (`as_facts_then` copy mode, synchronized, gone, command `zsh`): no send, the 006 outcome line for each.
- [x] T030 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-label-sanitised.sh` (plan case 24): a label holding ESC or BEL (reconstruction): the picker stdout and the outcome line contain no such byte.
- [x] T031 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-send-fails.sh` (plan case 25): `as_sendkeys_fail 1`: `failed: could not send keys to myproj`, exactly one send attempt.
- [x] T032 [P] [US1] Write failing sandbox case `tests/cases/actions-answer-roundtrip.sh` (plan case 26), pattern of `tests/cases/actions-approve-roundtrip.sh`: the 2-option fixture through the real `scripts/list-agents.sh`; its field 3 passed to `answer` with stdin `1` gives exactly one `send-keys -t %1 -l 1`.
- [x] T033 [P] [US1] Write failing source case `tests/cases/popup-answer-binding.sh` (plan case 27), in the style of `tests/cases/popup-focus-bindings.sh`: `alt-q` is bound once, with `execute(` (not `execute-silent`), the guard prefix in the form popup.sh gives `alt-r` today (`${guard_q} check {1} && `), and `actions.sh answer {1} {3}`; the `--header` contains `M-q answer`; no other bind uses `alt-q`. No existing case pins the header text (checked), so none is edited.
- [x] T034 [US1] Run `bash tests/run.sh`. Confirm T021 to T033 FAIL for the right reason (unknown verb `answer` is refused; no `alt-q` bind), and every pre-existing case passes. Record the failing list in the Notes section. Depends on T021 to T033.

### Implementation for User Story 1

- [x] T035 [US1] In `scripts/actions.sh` add `answer_screen_check`, next to the 006 helpers, reusing `pane_fingerprint` unchanged. It captures once with `capture-pane -p -t PANE`, requires the fingerprint to equal the seen one (else "changed since the last refresh; nothing sent"), refuses the `permission` kind of the unchanged `claude_screen_kind`, otherwise reads `claude_question_options`; verdict `single` keeps the question and option list, every other verdict gets the "could not read" refusal for now (US2 refines it). Fingerprint is compared before kind (research R6). No `ps`, no session id. Depends on T020, T034.
- [x] T036 [US1] In `scripts/actions.sh` add the `answer` verb to the verb list (`reply | approve | kill | answer`) and the `answer()` function, flow per data-model "Run flow": common checks → `answer_screen_check` → print the sanitised question, a blank line, one `  N. label` per real option (labels through `_tmuxai_sanitize_field`) and `Pick an option for <project>, 1-N (empty cancels): ` → `read_answer` (cancel ends here) → the line must be one digit 1..count → common checks again → `answer_screen_check` again → the digit must be within the option list of this second read → nothing else runs → `send-keys -t PANE -l DIGIT`. Data-model constraints: "number | one digit, 1..count. The only value ever sent."; the contract write is `tmux send-keys -t PANE -l N`, "with N one digit from 1 to the option count of the confirm-time read, in which the pane's cursor sat on an option row. No Enter, no other key."; a send failure ends with `failed: could not send keys to <project>`; success is `sent option N "<label>" to <project>` (sanitised label from the confirm-time read). Reuse `common_checks`, `read_answer`, `outcome`, `pane_fingerprint` unchanged. `approve`, `reply`, `kill_session` are not touched. Depends on T035.
- [x] T037 [US1] Run `bash tests/run.sh`: T021 to T032 pass (T033 still FAILS until T038) and the suite is otherwise green. Depends on T036.
- [x] T038 [US1] In `scripts/popup.sh` add the bind `--bind "alt-q:execute(${guard_q} check {1} && ${script_dir_q}/actions.sh answer {1} {3} $(shell_quote "$invoking_client"))"` next to the `alt-r` bind, and add `M-q answer` after `M-a approve` in the `--header` (`M-r reply  M-a approve  M-q answer  M-x kill  M-? hide this`). The legend stays hidden at start and toggled by `alt-?`. No other bind, the refresh chain, the row shape or `--track --id-nth 1` change. Depends on T033, T037.
- [x] T039 [US1] Run `bash tests/run.sh`: T033 passes and the whole suite is green, total equal to T001's baseline plus every new case. `git diff --stat` shows `scripts/lib.sh`, `scripts/actions.sh`, `scripts/popup.sh` and new files only. Depends on T038.

**Checkpoint**: US1 works and is independently testable by the automated suite. Its live walk (L1 to L4, L6) is a user step in T056. This is the MVP.

---

## Phase 4: User Story 2 - Clear refusal for questions this slice does not handle (Priority: P2)

**Goal**: every screen the slice cannot answer safely is refused with nothing sent and one line naming the reason.

**Independent Test**: press `alt-q` on a multi-pick question, a tabbed question, a permission dialog, an idle row and a working row in turn: nothing reaches the pane and each outcome line names its reason.

### Tests for User Story 2 (write first, confirm they FAIL)

All cases are sandbox cases on `actions.sh answer`: refusal at the keypress, no prompt on stdout, no send, exactly one outcome line, empty stderr, no `ps`.

- [x] T040 [P] [US2] Write failing sandbox case `tests/cases/actions-answer-refused-permission.sh` (plan case 22, permission): a permission fixture gives `refused: myproj has a permission prompt open, not a question; use M-a to approve or jump to it`.
- [x] T041 [P] [US2] Write failing sandbox case `tests/cases/actions-answer-refused-no-question.sh` (plan case 22, no question): the idle prompt and the working prompt each give `refused: myproj has no question to answer`.
- [x] T042 [P] [US2] Write failing sandbox case `tests/cases/actions-answer-refused-multi.sh` (plan case 22, several picks): both live multi-pick fixtures give `refused: myproj's question allows several picks; answer it in the pane`.
- [x] T043 [P] [US2] Write failing sandbox case `tests/cases/actions-answer-refused-tabs.sh` (plan case 22, several parts): `claude-ask-tabs-2.1.339.txt` gives `refused: myproj's question has several parts; answer it in the pane`.
- [x] T044 [P] [US2] Write sandbox case `tests/cases/actions-answer-refused-unreadable.sh` (plan case 22, unreadable): the older `claude-question-dialog.txt` (`☐`-chip), the cursor-on-free-text reconstruction, the live `claude-ask-freetext-focus-2.1.339.txt` and the focused-roster-row reconstruction each give `refused: could not read myproj's question without doubt; answer it in the pane`. This case may already pass after T036 (the safe default); it must still be written and must assert the exact line.
- [x] T045 [P] [US2] Write sandbox case `tests/cases/actions-answer-common-refusals.sh` (plan case 23, FR-003): a `pi` pane, copy mode, synchronized panes, a gone pane and a malformed ref `%1;x` each give the 006 outcome line, no prompt, no send. May already pass through the reused `common_checks`; it must still be written and assert each line.
- [x] T046 [US2] Run `bash tests/run.sh`. Confirm T040 to T043 FAIL for the right reason (the generic "could not read" line comes out instead of the specific one), note which of T044 and T045 already pass, and every pre-existing case passes. Depends on T040 to T045.

### Implementation for User Story 2

- [x] T047 [US2] In `scripts/actions.sh` refine `answer_screen_check` to the routing of research R4 with the data-model outcome catalogue verbatim: a `permission` kind gives the `use M-a` line; otherwise `tabs`, `multi`, `none` and `unreadable` each give their own line (several parts, several picks, no question to answer, could not read). `claude_screen_kind` is only read for `permission`; reply's and approve's wording is unchanged (FR-014). Nothing is sent on any of them. Depends on T046.
- [x] T048 [US2] Run `bash tests/run.sh`: T040 to T045 pass and the whole suite is green. Depends on T047.

**Checkpoint**: both stories work and are independently testable.

---

## Phase 5: Polish and cross-cutting

- [x] T049 [P] Update `README.md` "Actions": add one `alt-q` bullet (answers a waiting single-pick question: type the option's number and Enter; Enter alone, EOF or Ctrl-C cancels; tabbed, multi-pick, permission and unreadable screens are refused; answering is refused while background subagents run; the outcome line says the digit was sent), and change approve's "Question dialogs are refused: answer those in the pane." to point to `alt-q`. Depends on T038.
- [x] T050 FR-015 and unchanged-files check, on a throwaway `tmux -f /dev/null -L <name>` server only (an agent may run it): save `tmux list-keys`, `tmux show-options -g`, `tmux show-options -p -t <pane>`, load the plugin, open the popup and trigger `answer` once (stub or scratch pane), run `tmux run-shell <plugin_dir>/uninstall.tmux`, compare (identical), confirm no `actions.sh` process remains. Confirm `git diff --stat` shows `tmuxai.tmux`, `uninstall.tmux`, `tests/run.sh`, `scripts/focus-guard.sh`, `scripts/list-agents.sh`, `scripts/preview.sh` and `tests/fixtures/actions-sandbox.sh` unchanged. Every command names `-L <name>`. Record as manual. Depends on T048.
- [x] T051 Run the no-fake-completion scan over every changed or new file (TODO-style placeholders, skipped or exclusive-focus tests, stub tests, unimplemented branches), confirm no existing test file or fixture was modified (`git diff --stat -- tests/cases tests/fixtures` shows additions only; `git status --short` shows new files only under `tests/`), and confirm no code sends anything but one digit (`grep` of `send-keys` in `scripts/actions.sh` shows no new form besides `send-keys -t PANE -l N` in `answer`). Depends on T048.
- [x] T052 Run `bash tests/run.sh` a final time: every case passes, total equal to T001's baseline plus the new cases. Record the pass count. Depends on T049, T051.
- [x] T053 Run `code-reviewer` over the full diff as a separate pass, not by the author: bugs, style, Red Flags, test quality, and that the `popup.sh` and `actions.sh` edits are additive. Record APPROVE or REJECT in the Notes section. Depends on T052.
- [x] T054 Run `security-auditor` over the diff (the action sends keys to panes): untrusted pane text reaching the message line, control bytes in labels, the digit range and no-Enter rule, argument handling (`PANE_REF` shape, no shell string assembly), `execute` quoting of `{1}`, `{3}` and the client, the accepted residual race (research R5), and that no key can reach a pane other than the target. Record PASS or FAIL in the Notes section. Depends on T052.
- [x] T055 Fix every REJECT or FAIL finding from T053 and T054 test-first (new case files only, never edit an existing case), then re-run `bash tests/run.sh` and the failed review. If both returned APPROVE and PASS, record "no findings" and stop. A `CONFIDENCE: LOW` result is reported to the owner, who decides on the deep tier. Depends on T053, T054.
- [ ] T056 **Closing task, USER ONLY. Manual checks, kept separate from the automated suite.** Report these as manual (Constitution IV). Steps are in quickstart.md; checks on your own server and real Claude sessions are done by you, and agents never touch them:
  - **L1** key and legend: `alt-?` shows `M-q answer`; `alt-q` on an idle row refuses; every existing key unchanged (SC-006).
  - **L2** happy path: 2-option question and 4-option question with the pane's cursor moved first; the picked option is what Claude reports; the popup stays open; the row leaves waiting; then the 30 s hold with no subagents, result recorded (depends on 006-L3).
  - **L3** Ctrl-C at the prompt in the real `--tmux` popup: one cancelled line, same row, question still open.
  - **L4** changed screen: answer or re-ask in the pane while the picker is open, then confirm: "changed since the last refresh", nothing sent.
  - **L5** refusals: multi-pick, two-question, permission, idle, working, and the agent view (`claude agents`); nothing reaches the pane (SC-005).
  - **L6** guard: inert after a reload moved the selection, live again after a user move.
  - **L7** older layout, only if a `☐`-chip question appears again: capture it, confirm it is refused, test its digit in a scratch session. Watch item, blocks nothing.
  - **L9** roster and narrow pane: 5 or more subagents running, then a ~60-column pane; and with subagents running `alt-q` is refused as "changed since the last refresh" with nothing sent. Replace reconstructed fixtures if live shapes differ.
  - Story steps from quickstart.md "Verify each user story by hand" and the SC-003 / SC-004 / SC-005 / SC-006 watch ("none of the other panes receives a key").

  In the final report state which checks were automated (the suite, T052) and which were manual (T003, T004, T020, T050, T056). Do not stage or commit; ask the owner first. Depends on T055.

---

## Dependencies and Execution Order

### Phase dependencies

- **Setup (Phase 1)**: none. T002 is a gate: stop if 006 is not committed.
- **Foundational (Phase 2)**: needs Setup. Blocks both stories. Order: gates T003 (L0 capture, user) and T004 (L8, throwaway server; can run in parallel with T003) → fixtures T005 → parser tests T006 to T016 → RED run T017 → parser T018 → suite T019 → gate T020 (L0 parse, user).
- **US1 (Phase 3)**: needs Phase 2 complete, including T020. No dependency on US2.
- **US2 (Phase 4)**: needs Phase 2; its code (T047) edits the same function as T035, so it is serial after US1's T036. Its test files do not depend on US1 and can be written alongside US1's.
- **Polish (Phase 5)**: after both stories you intend to ship. T056 is last.

### Blocking gates

- **T002** (006 committed) before anything.
- **T003 L0 capture (user)** before all implementation (T005 onward).
- **T004 L8 (throwaway server)** before the fixtures and the parser (T005, T012, T018).
- **T020 L0 parse (user)** before any `actions.sh` work (T035 onward).
- RED confirmations T017, T034, T046 are checkpoints, not live gates, but code tasks T018, T035, T047 do not start without them.

### Within each story

Failing test files first, confirmed RED, then `lib.sh`, then `actions.sh`, then `popup.sh`, then the suite, then the live checks.

### Parallel opportunities

- T003 with T004 (different servers, different people).
- Parser tests T006 to T016 all in parallel (eleven new files) once T005 is done. T016 is a pin and passes at once.
- US1 tests T021 to T033 in parallel (thirteen new files) once T020 is done.
- US2 tests T040 to T045 in parallel (six new files).
- T049 (README) in parallel with T050 and T051.
- Not parallel: T018 and T035 to T038 and T047 all edit shared files (`scripts/lib.sh`, `scripts/actions.sh`, `scripts/popup.sh`), so they are serial.

### Parallel example: parser tests (Phase 2)

```text
Task: "Failing unit case tests/cases/claude-question-options-single-live.sh (cases 1 to 4)"
Task: "Failing unit case tests/cases/claude-question-options-multi-tabs.sh (cases 5, 6)"
Task: "Failing unit case tests/cases/claude-question-options-unreadable-structure.sh (case 9)"
Task: "Failing unit case tests/cases/claude-question-options-freetext-focus.sh (case 9, L8)"
```

### Parallel example: User Story 1 tests

```text
Task: "Failing sandbox case tests/cases/actions-answer-send.sh (case 13)"
Task: "Failing sandbox case tests/cases/actions-answer-every-option.sh (case 14)"
Task: "Failing sandbox case tests/cases/actions-answer-sigint-cancel.sh (case 17)"
Task: "Failing source case tests/cases/popup-answer-binding.sh (case 27)"
```

---

## Implementation Strategy

### MVP first (US1)

1. Phase 1, then Phase 2 with every gate passed (L0 capture, L8, L0 parse).
2. Phase 3 (US1). Stop and validate: the automated suite is green, then the user walks L1 to L4 and L6 on his own server. US1 alone is safe, because any screen that is not a readable single-pick question is refused by the generic "could not read" line.
3. Phase 4 (US2) adds the specific refusal reasons, then Phase 5.

### Incremental delivery

- Commit 1 (on the owner's yes): the parser, its fixtures and cases (Phase 2). Commit 2: the `answer` verb, bind, legend and their cases (Phase 3). Then US2, then README. Each is small, reloadable and reversible (Constitution II, V). No commit is made without the owner's explicit confirmation, and nothing is pushed.

### Notes section (fill in during the work)

- T001 baseline pass count: 202/202 cases pass (2026-12-09).
- L0 result per launch kind (capture, T003) and parse result (T020): see the T020 line under Notes.
- L8 result and R3 rule 6 branch (T004):
- RED lists (T017, T034, T046):
  - T017 (2026-12-09): `bash tests/run.sh` gives 203/213. The 10 new parser cases FAIL, every row with `claude_question_options: command not found` (the function is missing, no case error): `claude-question-options-single-live.sh` (T006), `-multi-tabs.sh` (T007), `-none.sh` (T008), `-older-layouts.sh` (T009), `-unreadable-numbering.sh` (T010), `-unreadable-structure.sh` (T011), `-freetext-focus.sh` (T012), `-roster-focus.sh` (T013), `-single-variants.sh` (T014), `-control-byte.sh` (T015). `claude-screen-kind-ask-pin.sh` (T016) passes. The 202 pre-existing cases pass. T012 states branch 1: freetext-focus fixture expects `unreadable`, last-option fixture expects `single` with 4 options.
  - T034 (2026-12-09): `bash tests/run.sh` gives 213/226. The 13 new cases FAIL, the 213 earlier cases pass. Sandbox cases fail with the outcome `refused: unknown action` (verb `answer` refused, nothing sent): `actions-answer-send.sh` (T021), `-every-option.sh` (T022), `-picker-text.sh` (T023), `-cancel.sh` (T024), `-sigint-cancel.sh` (T025), `-bad-number.sh` (T026), `-fingerprint-mismatch.sh` (T027), `-screen-changes.sh` (T028), `-facts-change.sh` (T029), `-label-sanitised.sh` (T030), `-send-fails.sh` (T031), `-roundtrip.sh` (T032). `popup-answer-binding.sh` (T033) fails: no `alt-q` bind, no `M-q answer` in the header.
- Final pass count (T052): 232/232 before the T055 fix; 233/233 after (new case `actions-answer-nonascii-digit.sh`).
- T051: scan passed: no existing test or fixture modified, no placeholders, only the new `send-keys -t PANE -l N` form.
- T053: code-reviewer APPROVE, CONFIDENCE HIGH, no Critical or Important; minor: surviving test-gap mutants left optional.
- T054: security-auditor PASS, CONFIDENCE HIGH, 2 Low: the non-ASCII digit stderr leak, fixed test-first in T055; C1 and bidi characters surviving `_tmuxai_sanitize_field`, display-only, left as-is.
- T055: no REJECT or FAIL; the optional Low fix is recorded with the new case `actions-answer-nonascii-digit.sh`, totals 232/232 before, 233/233 after.
- L1 to L7, L9 results (T056):

## Notes

- [P] tasks touch different files and have no dependency on an unfinished task.
- Verify each new case fails before its implementation task and passes after (the pin T016 and the possibly-already-passing T044 and T045 are the stated exceptions).
- Checks on the owner's tmux server and his real Claude sessions are never run by an agent. Throwaway servers always start with `tmux -f /dev/null -L <name>`.
- Out of scope, deliberately without tasks: tabbed and multi-pick answering, the free-text row and "Chat about this", the `☐`-chip layout, the agent view, answering while subagents run, restart, any change to `claude_screen_kind`, reply, approve or kill.
- **T018 and T019 done (2026-12-09).** `claude_question_options` added to `scripts/lib.sh` (additions only); `bash tests/run.sh` gives 213/213 (202 baseline plus 11 new cases). Rule 2 extended in research.md: a footer containing `↑/↓ to navigate` that is neither the single-pick nor the multi-pick footer gives `unreadable`.
- **T004 result (2026-12-08, throwaway server, Claude Code 2.1.339): R3 rule 6, branch 1 applies.** Down onto "Type something else" moves the `❯` onto that row (`  ❯ 5. Type something else`, option 4 loses it), so rule 3 refuses it as it stands. The footer also changes to `-- INSERT -- · ↑/↓ to navigate · Enter to submit · ctrl+g to edit in Nvim · Esc to cancel`, which rule 2 would not accept as a single-pick footer. `cmp` differs at line 45. Captures (plain, 160 columns, with trailing spaces): `/tmp/l8-last-option.txt` (cursor on option 4) and `/tmp/l8-freetext-focus.txt` (free-text focus); strip trailing spaces for T005. No digit or Enter sent; Esc twice (first leaves the input's insert mode, second cancels). Plain `claude` opened the agent view, so the prompt started a job in the shared daemon; it was stopped and removed. Server killed.
- **T003 result (2026-12-08, Claude Code 2.1.339): gate L0 capture half passed for one launch kind only.** The owner captured plain foreground `claude` (their normal way of opening Claude) in a scratch folder, saved at `/tmp/l0-plain.txt`. The `claude attach` of a `claude --bg` session and the agent-view job kinds were not captured, because the owner does not use them as a normal launch: they stay unverified for L0. Eye check passed: `Ask · Color` sits under a rule; two numbered options, Red and Blue, each with a description line; `3. Type something else` is the last option; no "Chat about this" and no `☐` chip; footer `↑/↓ to navigate · Enter to select · Esc to cancel`. The cursor `❯` started on option 2. The bottom rule carries the session name on its right (`ask-user-color-question`). The capture stays out of the repo. T020 (the parse half) still has to run against this file once the parser exists.
- **T001 done (2026-12-09).** Baseline: 202/202 cases pass.
- **T002 done (2026-12-09).** Only the `specs/007-popup-answer-question/` folder is untracked; the 006 commits are present. Alt+A and Alt+X carry the guard form in `scripts/popup.sh`. Alt+R now opens the inline reply box, whose start runs the same focus-guard check in `scripts/reply-mode.sh`, so the guard still holds.
- **T004 note (2026-12-09):** `/tmp` was cleared, so the L8 captures were re-made on a throwaway server on Claude Code 2.1.340, foreground UI, no daemon job. Branch 1 still holds: the `❯` moves to "5. Type something else" and the footer becomes the INSERT variant. On 2.1.340 the INSERT footer ends with "ctrl+g to edit in Nvim", without "· Esc to cancel". The fixture names keep the 2.1.339 suffix for task consistency.
- **T003 note (2026-12-09):** `/tmp/l0-plain.txt` was lost. The owner must capture it again before T020.
- **T005 done (2026-12-09).** Ten fixtures `tests/fixtures/claude-ask-*-2.1.339.txt`, trailing spaces stripped, line counts unchanged. Private lines neutralized (model, effort and plan tier in the header and status line, the MCP-auth line, hook "says:" lines, the bottom rule label, the L8 scratch path); the rule above "Ask ·" through the footer is byte-identical to the captures. `bash tests/run.sh` still 202/202.
- **T020 passed (2026-12-09).** The owner's plain-`claude` L0 capture on Claude Code 2.1.340 parses to `single`, question `Which color?`, options `1 Red`, `2 Blue`. The attach and agent-view launch kinds remain unverified, as T003 notes.
- **T035 to T039 done (2026-12-09).** `answer_screen_check` and `answer()` added to `scripts/actions.sh`, `alt-q` bind and `M-q answer` legend added to `scripts/popup.sh`. `bash tests/run.sh` gives 226/226 (T034's 213 plus the 13 new cases, all passing). Cases expect the digit sent as `send-keys -t PANE -l N` (no `--`, no Enter); labels keep "(Recommended)"; control bytes are cleaned by `_tmuxai_sanitize_field` in picker and outcome.
- **T040 to T046 done (2026-12-09), RED confirmed.** Six new cases; `bash tests/run.sh` gives 228/232. FAIL (right reason): `actions-answer-refused-permission` (the `answer` line lacks ", not a question"), `actions-answer-refused-no-question` (idle and working prompts), `actions-answer-refused-multi` (both live multi-pick fixtures) and `actions-answer-refused-tabs` (the generic "could not read" line comes out instead of the specific one; the permission case gets the old M-a wording). PASS on arrival: `actions-answer-refused-unreadable` (T044) and `actions-answer-common-refusals` (T045). All 226 pre-existing cases pass; no existing file, fixture or `scripts/` change.
- **T047 and T048 done (2026-12-09).** `answer_screen_check` in `scripts/actions.sh` now gives each refusal its own line (permission with ", not a question", tabs, multi, none, unreadable); reply and approve wording unchanged. `bash tests/run.sh` gives 232/232 (228 before, the four RED cases T040 to T043 now pass).
- **T050 recorded as a manual check (2026-12-09).** PASS, throwaway server (`tmux -f /dev/null -L <name>`, killed at the end). `list-keys`, global, server and global-window options, pane options, global environment and hooks were identical before loading `tmuxai.tmux` and after `uninstall.tmux` (the loaded state differed only by the `a` popup bind and `@tmuxai-bound-key`, so the load was real). `actions.sh answer` was triggered on a scratch pane and on a gone pane (both refuse); no `actions.sh` process remained. `git diff --stat` and `git status` show `tmuxai.tmux`, `uninstall.tmux`, `tests/run.sh`, `scripts/focus-guard.sh`, `scripts/list-agents.sh`, `scripts/preview.sh` and `tests/fixtures/actions-sandbox.sh` unchanged.
