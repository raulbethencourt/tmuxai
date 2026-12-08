---

description: "Task list for popup actions for agents (reply, approve, kill)"

---

# Tasks: Popup Actions for Agents

**Input**: Design documents from `/specs/006-popup-agent-actions/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/interfaces.md, quickstart.md

**Tests**: Mandatory. TDD is the project rule: in every phase the failing test tasks come before the implementation tasks, and a test task is done only when its case has been run and seen to FAIL for the right reason. Pure logic gets `tests/cases/*.sh` cases (protocol: each file defines `expected()` and `actual()`, see `tests/run.sh`). Glue that only talks to tmux or fzf is verified by hand through the live gates and quickstart steps, and is reported as manual (Constitution IV).

**Organization**: Tasks are grouped by user story. Restart is deferred (research R8) and has no tasks.

## Format: `- [ ] T### [P?] [US#?] Description with file path`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[US#]**: story label, used only in story phases
- Existing test files are immutable. Every test task adds new files. If any task would need an existing test file changed, it says so and waits for the user's confirmation.
- Nothing is staged or committed by these tasks. Commits happen only on the owner's explicit confirmation.

## Path Conventions

- Scripts: `scripts/actions.sh` (new), `scripts/lib.sh`, `scripts/list-agents.sh`, `scripts/popup.sh`, `scripts/claude-resume.sh`
- New cases: `tests/cases/<name>.sh`
- New fixtures: `tests/fixtures/` (live captures, marked reconstructions, `actions-sandbox.sh`)
- Live evidence sources named in research.md: `cap/` is `~/.claude/jobs/28b36125/tmp/`, `ev/` is `~/.claude/jobs/28b36125/tmp/ev/`
- Live checks never touch the user's real Claude panes or sessions. They run in throwaway sessions: a scratch folder, and a throwaway `tmux -L <name>` server for anything that reorders, kills or switches panes. Run gates through `tmux run-shell` so they see the tmux server environment (quickstart.md).

---

## Phase 1: Setup

**Purpose**: baseline and shared test material

- [X] T001 Run `bash tests/run.sh` from the repo root and record the pass count (every case must pass) in a note at the top of your working log. This is the baseline for every later "suite stays green" check.
- [X] T002 [P] Copy the live captures into new fixtures in `tests/fixtures/`, one file each, with no edits to the text: `cap/02-permission-dialog-fetch.txt` to `claude-permission-dialog-fetch.txt`; `cap/04-write-dialog.txt` to `claude-permission-dialog-write.txt`; `cap/07-askuserquestion.txt` to `claude-question-dialog.txt`; `cap/03-after-key1.txt` to `claude-working-prompt.txt`; `ev/c3-reattach.txt` to `claude-idle-prompt-agents-footer.txt`. Do not copy the agent-view captures (they list unrelated sessions).
- [X] T003 [P] Create `tests/fixtures/actions-sandbox.sh`, the one shared helper for `actions.sh` sandbox cases. It builds a `mktemp -d` sandbox with stub `tmux`, `ps` and `claude` on PATH (real `jq`). Stubs serve per-call pane facts, captures, `list-panes -a` output, process lines and session lists, can change their answer after the first call, record argv of every call, and the `send-keys` stub can be told to fail on a given call. The `ps` stub records its calls so cases can assert it was never called. Cases assert exactly one `display-message -c CLIENT -l ...` line and empty stderr. Model it on `tests/fixtures/claude-restore/harness.sh` and the fake tmux in `tests/fixtures/claude-hook-reader-helpers.sh`, without editing either.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: everything every story shares: the helper extraction from `claude-resume.sh`, the lister's hidden field, the screen recogniser, the `actions.sh` common checks, and the focus guard.

**CRITICAL**: no story phase starts before this phase is complete.

### Helper extraction (behaviour of `claude-resume.sh` must not change)

- [X] T004 Run the existing `tests/cases/claude-restore-*.sh` cases through `bash tests/run.sh` and record that all 20 pass. This is the "before" evidence for the extraction.
- [X] T005 [P] Write failing unit case `tests/cases/strip-status-glyph.sh` (case 21b): one leading non-ASCII UTF-8 character plus a space is removed under any locale (run the check under `LC_ALL=C` and under a UTF-8 locale), and an ASCII-led title is unchanged.
- [X] T006 [P] Write failing unit case `tests/cases/session-id-by-name-cwd.sh` (case 21c) against inline `claude agents --json --all` JSON: prints the id for exactly one match, and prints nothing for zero matches, two matches, a wrong cwd, or an id that is not 8 lowercase hex.
- [X] T007 In `scripts/lib.sh` add `strip_status_glyph` (titles on stdin, `LC_ALL=C`, byte ranges as in the current `strip_glyph` of `scripts/claude-resume.sh`) and `session_id_by_name_cwd NAME CWD` (agents JSON on stdin, same `jq` selection and the same `^[0-9a-f]{8}$` validation as `claude-resume.sh`). Pure functions: no tmux call and no side effect at source time. Then change `scripts/claude-resume.sh` to source `lib.sh` (resolved from `BASH_SOURCE`) and call the two helpers in place of its private copies. Its behaviour must stay unchanged, including that it always ends by exec'ing claude. Contract: "Behaviour of `claude-resume.sh` is unchanged and its existing `claude-restore-*` cases are not edited." Depends on T005, T006.
- [X] T008 Run `bash tests/run.sh` again. All 20 `claude-restore-*` cases must pass unedited, the new T005 and T006 cases must pass, and the total must equal T001's baseline plus the new cases. If any existing case needs a change, stop and ask the user for confirmation before touching it. Depends on T007.

### Lister hidden fingerprint field

- [X] T009 Write failing sandbox case `tests/cases/lister-row-fingerprint-field.sh` (case 25), reusing `tests/fixtures/claude-hook-reader-helpers.sh` unmodified: every row of `scripts/list-agents.sh` has exactly 3 tab fields, field 3 equals `state.tsv` field 2 for the same pane, and the row order is unchanged.
- [X] T010 In `scripts/list-agents.sh` append the hidden field after `render_display` by joining each output line on its first field against the fingerprints recorded in the per-pane loop. Data-model constraint: "`render_display` never emits a tab inside field 2, so field 3 is always the third field." `render_row`, `order_rows` and `render_display` are not changed; the `#counts` line, cache format and row order are unchanged; an empty inventory still prints nothing. Depends on T009.
- [X] T011 Run `bash tests/run.sh`. The new T009 case passes and every pre-existing case passes unedited (only `tests/cases/lister-order-project-branch.sh` runs the lister rows and it reads field 1). If an existing case fails because of the third field, stop and ask the user for confirmation before editing it. Depends on T010.

### Screen recogniser

- [X] T012 [P] Write failing unit cases `tests/cases/claude-screen-kind-permission.sh` for `claude_screen_kind` cases 1 to 5, 9, 9a: live Fetch and Write dialogs (T002 fixtures), the existing Bash and Edit fixtures in `tests/fixtures/claude-permission-dialog-bash.txt` and `claude-permission-dialog-edit.txt`, a two-line wrapped question (reconstructed, header comment says so; see L10), a dialog followed by a task list or 1 to 3 roster lines, and a dialog followed by 5 or more roster rows built so option 1 falls outside the 12-line window unless the roster is stripped first. All give `permission`.
- [X] T013 [P] Write failing unit cases `tests/cases/claude-screen-kind-question.sh` for cases 9b, 10, 11, 12: a question dialog followed by 5 or more roster rows, the live AskUserQuestion fixture, the existing `claude-dialog-multiquestion.txt` and `claude-dialog-tasklist.txt` fixtures, and a "Do you want to ...?" question with ` ❯ 1. Yes` and an Enter-to-select footer. All give `question`.
- [X] T014 [P] Write failing unit cases `tests/cases/claude-screen-kind-prompt.sh` for case 15 and the prompt side of 7: existing `claude-idle-prompt.txt` and the live `claude-idle-prompt-agents-footer.txt` give `prompt`.
- [X] T015 [P] Write failing unit cases `tests/cases/claude-screen-kind-other.sh` for cases 6, 7, 8, 9c, 13 to 19: three-line wrap; dialog above the live prompt block; dialog with a prose line below; quoted dialog above a live prompt with 5 or more roster rows below; cursor on option 2; option 1 reading "Yes, and don't ask again..."; live working screen (`claude-working-prompt.txt`); draft text in the prompt; empty prompt with no `-- INSERT --`; empty input. All give `other`. Reconstructed fixtures carry a header comment saying so.
- [X] T016 In `scripts/lib.sh` implement `claude_screen_kind` exactly per research R1 (pane text on stdin; prints `permission`, `question`, `prompt` or `other`; strips the task list and the trailing roster block before taking the 12-line window; one window for the anchor check and the residue scan; `LC_ALL=C` with literal multibyte alternations; prompt marker is the bytes of `❯` followed by U+00A0). Data-model constraint: `permission` means a "bottom-anchored tool-permission dialog with the cursor on option 1, which reads exactly `Yes`". Contract: pure, no tmux call. Depends on T012 to T015.

### `actions.sh` common checks

- [X] T017 [P] Write failing sandbox cases using `tests/fixtures/actions-sandbox.sh`: `tests/cases/actions-pane-gone.sh` (case 30: empty facts, ref `abc`, ref `%1;x`; no send-keys, no claude call, "that pane is gone") and `tests/cases/actions-not-claude.sh` (case 31: foreground `pi`, nothing sent, "Claude Code only"). Each asserts exactly one `display-message -c CLIENT -l` and empty stderr. Run with each verb.
- [X] T018 [P] Write failing sandbox cases `tests/cases/actions-copy-mode.sh` (case 32, `pane_in_mode` = 1, "copy mode") and `tests/cases/actions-synchronized.sh` (case 33, `pane_synchronized` = 1, "synchronized"). Each asserts nothing is sent, one outcome line, empty stderr, for each verb.
- [X] T019 Create `scripts/actions.sh` with the common checks only: arguments `VERB PANE_REF SEEN_FINGERPRINT CLIENT`; pane shape; one `display-message -p` for id, pid, in_mode, synchronized and command; project via `_tmuxai_project_branch_into` on the pane's current path ("that pane" when empty); one outcome line `tmuxai: ...` via `tmux display-message -c CLIENT -l -d 4000`; unknown verb gives one refusal line; always exit 0; nothing on stderr; every value a separate argument, never assembled into a shell string. Data-model constraints: pane "must match `^%[0-9]+$`, otherwise gone"; "gone: empty id or an id different from pane. Refused when the command is not `claude`, in_mode ≠ 0, or synchronized is set." No `ps` call and no session id here. Outcome texts from the data-model catalogue verbatim. Depends on T003, T017, T018.
- [X] T020 Run `bash tests/run.sh`: T017 and T018 cases pass, the suite is otherwise green. Depends on T019.

### Focus guard (blocking gate L9)

- [X] T021 **Gate L9 (blocks T022).** In a scratch fzf run on a throwaway `tmux -L` server, with the same `every(1)` reload and `--track --id-nth 1` as `scripts/popup.sh`, bind `focus:transform-header:echo $FZF_ACTION` and record in this file's notes section: (a) the `FZF_ACTION` value when a reload moves the cursor because the selected row disappeared; (b) the value after a user move (tab, up, down); (c) the reorder step: another row's state change reorders the list while the same pane stays focused, and whether `focus` fires at all. If (c) fires `focus`, switch the guard to comparing the focused `pane_ref` with the last one seen (research R13) before T022. Never use the user's real Claude panes.
- [X] T022 In `scripts/popup.sh` add the legend and the focus guard, leaving the existing `every(1)` bind and every existing key unchanged. Legend: `--header` listing reply, approve, kill and the `M-?` toggle, hidden at start (`start:hide-header`) and toggled by `alt-?:toggle-header`. Guard (research R13): a per-popup state dir from `mktemp -d`, exported as `TMUXAI_STATE_DIR` and removed by the exit trap, written only by `scripts/focus-guard.sh` (`mark REF`, `focus REF`, `check REF`; REF is `%digits`; `check` fails closed). Each movement key popup.sh binds (tab, btab, ctrl-g, up, down, ctrl-j, ctrl-k, ctrl-n, ctrl-p, page-up, page-down) chains `execute-silent(focus-guard.sh mark {1})` after its action; `focus` runs `focus {1}` (records when empty, keeps when equal, overwrites with `-` when different); the action keys run only when `check {1}` succeeds. Pass the script path and the client through `shell_quote`. Contract: "The existing `every(1)` bind is not modified: it gains no `rebind`." The key binds themselves are added per story. Depends on T021.

**Checkpoint**: shared helpers extracted with the restore tests green, lister field in place, screen recogniser done, `actions.sh` refuses bad panes, guard in place. Stories can start.

---

## Phase 3: User Story 1 - Reply to a Claude agent that asked a question (Priority: P1)

**Goal**: `alt-r` opens a one-line entry inside the popup and submits the text to the selected Claude pane, behind every safety check.

**Independent Test**: on a scratch session at an empty prompt, `alt-r`, type a line, Enter: the line is submitted and "reply submitted to <project>" shows. A second reply cancelled with Ctrl-C sends nothing.

**Plan order note**: the plan builds approve before reply (US2 before US1) because gate L8 can block this story. See Implementation Strategy.

### Blocking gates

- [x] T023 [US1] **Gate L8 (blocks every task in this phase from T026 on; no reply implementation before it passes).** In a throwaway scratch session in a scratch folder (not any of the user's real Claude panes), finish ten turns and capture the pane after each with `tmux run-shell 'tmux capture-pane -p -t <pane>'`. Record whether any suggested prompt text appears in the empty input. If it does, stop and ask the owner before building reply (candidates in research L8: recognise dim suggestion text with `capture-pane -e`, or turn suggestions off). Record the result in the notes section.
- [X] T024 [US1] **Gate L4.** In the same scratch session at an idle prompt press Esc once, capture, and record whether vim NORMAL mode shows any marker; press `i` afterwards. Informational (blocks nothing); reply refuses any pane without `-- INSERT --` either way.

### Tests for User Story 1 (write first, confirm they FAIL)

- [X] T025 [P] [US1] Write failing unit cases `tests/cases/reply-text-check-ok.sh`, `tests/cases/reply-text-check-empty.sh`, `tests/cases/reply-text-check-refused.sh` for `reply_text_check` cases 22 to 24: `ok` for `hello`, `mail a@b.c`, `fix it; then test`, accented text; `empty` for `''` and spaces only; `refused` for ESC, tab, newline, DEL, U+0085, a first non-space character from `/ ! # ? & @`, an `@` at the start of a later word, a last non-space character of `\` or `;`.
- [X] T026 [P] [US1] Write failing sandbox cases for the send path: `tests/cases/actions-reply-send.sh` (case 35: stdin `hello`, prompt screen, matching fingerprints, exactly `send-keys -t %1 -l -- hello` then `send-keys -t %1 Enter`, once each, in that order, outcome "reply submitted to <project>"), `tests/cases/actions-reply-enter-fails.sh` (case 35a: text send ok, Enter fails, exactly one outcome line saying the text reached the pane, Enter was not sent and the text may remain, no further send-keys), `tests/cases/actions-reply-send-fails.sh` (case 35b: text send fails, "could not send keys", no Enter call). Depends on T003. Starts only after T023 passes.
- [X] T027 [P] [US1] Write failing sandbox cases for the refusals: `tests/cases/actions-reply-refused-screens.sh` (case 36 working screen and mismatched fingerprint at open, refused before any prompt is printed; case 37 permission screen, refused before any prompt, message names `M-a`), `tests/cases/actions-reply-empty-cancel.sh` (case 38: empty line gives "nothing sent", EOF gives "cancelled"), `tests/cases/actions-reply-screen-changes.sh` (case 39: capture changes between open and confirm, nothing sent, "changed since the last refresh"), `tests/cases/actions-reply-unsafe-text.sh` (case 41: `/clear` and `done;`, nothing sent, one refusal line), `tests/cases/actions-reply-no-ps.sh` (case 29a, reply half: process lines that would defeat kill's check, `ps` never called). Starts only after T023 passes.

### Implementation for User Story 1

- [X] T028a [US1] RED: write failing unit cases for `strip_prompt_suggestion` (research R3) using real fixtures captured live with `capture-pane -e -p` on 2026-12-08 (Claude Code v2.1.339): a suggestion shown (dim text after the marker and NBSP, dropped to marker plus NBSP), an empty input, real typed text (non-dim, kept), and a non-input screen (only escapes removed, equal to the plain capture). Depends on T023.
- [X] T028b [US1] GREEN: in `scripts/lib.sh` implement the pure helper `strip_prompt_suggestion`. Stdin is an escape-preserving capture; stdout is the same screen with all escape sequences removed (equal to the plain capture), except that on the input line (marker plus NBSP) text that is entirely dim (SGR 2 up to a reset) is dropped, so the line reads exactly marker plus NBSP. Depends on T028a.
- [X] T028 [US1] In `scripts/lib.sh` implement `reply_text_check TEXT` per research R3, printing `ok`, `empty` or `refused`. Data-model constraint: "Only `ok` is sent." Pure function. Depends on T025 and T023.
- [x] T029 [US1] In `scripts/actions.sh` add the `reply` verb. Data-model flow: "common checks → capture (escape-preserving, run through `strip_prompt_suggestion`) → kind must be `prompt` → fingerprint (of the plain capture, as the lister computes it) must equal the seen one → prompt and read a line (cancel ends here) → verdict must be `ok` (`empty` gives "nothing sent") → common checks again → capture (same way) → kind `prompt` and fingerprint equal to the seen one → send the text (a failure ends with "failed: send") → send Enter (a failure ends with "failed: Enter not sent", and nothing more is sent) → "submitted"." Sends are exactly `send-keys -t PANE -l -- TEXT` then `send-keys -t PANE Enter`. The reply text is never echoed. No `ps` call, no session id. Reads at most one line from the popup terminal, EOF or Ctrl-C is cancel. Depends on T026, T027, T028, T028b, T016, T019.
- [x] T030 [US1] Run `bash tests/run.sh`: every T025 to T027 case passes and the suite is otherwise green. Depends on T029.
- [x] T031 [US1] In `scripts/popup.sh` add the bind `alt-r` as fzf `execute` running `actions.sh reply {1} {3} <client>` (fzf quotes `{1}` and `{3}` itself). The bind never ends fzf. Depends on T022, T030.
- [x] T032 [US1] **Gate L7 (reply half).** In the real `--tmux` popup on a throwaway session, open the reply entry and press Ctrl-C: back at the list on the same row, one "cancelled" line. Depends on T031.
- [ ] T033 [US1] Walk quickstart.md "Story 1 - reply" steps 1 to 8 on a throwaway scratch session (prose question, empty line, Ctrl-C, working refusal, permission and question refusals, one character typed behind the popup's back, `/clear` and `done;`, session switch between open and confirm). Record the outcome as manual. Depends on T031.

**Checkpoint**: reply works and is independently testable.

---

## Phase 4: User Story 2 - Approve a pending permission prompt with one key (Priority: P2)

**Goal**: `alt-a` answers a permission dialog with the allow-this-once option (the literal `1`, no Enter), only when the screen shows a permission dialog and its fingerprint matches the row's.

**Independent Test**: with a scratch Claude session blocked on a Fetch dialog, press `alt-a`: the agent proceeds, the dialog returns next time (no always-allow), the line reads "approved once in <project>". On a working, done or question pane, nothing is sent and one line says why.

### Tests for User Story 2 (write first, confirm they FAIL)

- [X] T034 [P] [US2] Write failing sandbox case `tests/cases/actions-approve-sends.sh` (case 26): permission screen, matching fingerprint, exactly one `send-keys -t %1 -l 1`, no Enter, the line names the project, the `ps` stub is never called.
- [X] T035 [P] [US2] Write failing sandbox case `tests/cases/actions-approve-roundtrip.sh` (case 26a): the same stub capture is given to the real `scripts/list-agents.sh` and to `actions.sh approve`; the lister's field 3 for that pane is passed as the fingerprint; exactly one `send-keys -t %1 -l 1` is recorded.
- [X] T036 [P] [US2] Write failing sandbox cases for the refusals: `tests/cases/actions-approve-fingerprint-mismatch.sh` (case 27, no send, "changed since the last refresh"), `tests/cases/actions-approve-question.sh` (case 28, "only permission prompts"), `tests/cases/actions-approve-no-prompt.sh` (case 29, idle prompt, "no pending permission prompt"), `tests/cases/actions-approve-no-ps.sh` (case 29a, approve half: process lines `claude agents` or no attach line, `ps` never called, approve still sends when screen and fingerprint match).

### Implementation for User Story 2

- [X] T037 [US2] In `scripts/actions.sh` add the `approve` verb. Data-model flow: "common checks → capture once → kind must be `permission` → fingerprint must equal the seen one → send `1` → "approved"." Send is exactly `send-keys -t PANE -l 1`, no Enter, and the always-allow option is never chosen. A fingerprint that is not digits never matches. No `ps` call, no session id. Depends on T034, T035, T036, T016, T019.
- [X] T038 [US2] Run `bash tests/run.sh`: T034 to T036 pass and the suite is otherwise green. Depends on T037.
- [X] T039 [US2] In `scripts/popup.sh` add the bind `alt-a` as fzf `execute-silent` running `actions.sh approve {1} {3} <client>`. The popup stays open. Depends on T022, T038.
- [ ] T040 [US2] **Gate L6 (keys) and L5 (outcome line).** On a throwaway `tmux -L` server with scratch panes: confirm the alt keys reach fzf in the owner's terminal, that tab, btab, ctrl-g, f2, ctrl-/, enter and esc behave as before (SC-007), and that `alt-a` on an idle Claude entry shows "tmuxai: refused: <project> has no pending permission prompt" on the message line while the popup stays open and the list keeps refreshing. If tmux pauses updates during the message, add `-C` (research R11). Depends on T039 (and T031 for the `alt-r` and `alt-x` observations that apply once those binds exist).
- [X] T041 [US2] **Gate L9 (full, with real binds).** Run quickstart.md L9 steps 1 to 6 on a throwaway server with the real popup: after a reload-caused move (including a row replaced at the same index), `alt-a` does nothing and shows no line until the user moves the cursor, and a user move arms it on the new row at once; record the reorder-step result in the notes section. Depends on T039.
- [X] T042 [US2] **Gate L3.** In a scratch session, trigger a Bash permission dialog that is not auto-allowed by hooks. Save the capture as a fixture (`tests/fixtures/claude-permission-dialog-bash-live.txt`), add a new case `tests/cases/claude-screen-kind-bash-live.sh` expecting `permission`, and confirm the fingerprint is unchanged 2 s later. Do not edit the existing Bash fixture or its cases.
- [X] T043 [US2] Walk quickstart.md "Story 2 - approve" steps 1 to 4 on a scratch session: Fetch then Write dialogs approved, no always-allow rule created, question dialog refused, working and done entries refused, copy mode refused, synchronized panes refused (turn it off afterwards). Record as manual. Depends on T039.

  - **T042 and T043 manual walkthrough, 2026-12-08 (not marked [X]: gate L3 FAILED).** Claude Code v2.1.339, throwaway `tmux -L` server, scratch session started with `claude agents --setting-sources project --permission-mode default` (the user's hooks otherwise auto-resolve or deny every Bash call).
    - Live Bash dialog (`curl -sI https://example.com`) saved as `tests/fixtures/claude-permission-dialog-bash-live.txt`; new case `tests/cases/claude-screen-kind-bash-live.sh` expects `permission` and is RED (`claude_screen_kind` prints `other`). Cause: the live footer is `Tab to amend · ctrl+x r to report unwanted prompt · Esc to cancel`, and the dialog check only accepts lines starting ` Esc to cancel`. Live Write dialog (`Do you want to create hello.txt?`, same footer) and Fetch dialog (footer `Enter to confirm · Esc to cancel`) are `other` too.
    - Fingerprint NOT stable: the `●` before `Running 1 shell command…` blinks, and the fingerprint alternated between two values (e.g. 1686147539 and 3791547810) every few seconds. Even with the kind fixed, approve would refuse intermittently with "changed since the last refresh".
    - `actions.sh approve` refused all three live dialogs (Bash, Fetch, Write) with "has no pending permission prompt"; nothing was sent. Approve was therefore NOT verified, and "no always-allow rule created" is NOT verified (answers were typed with `tmux send-keys 1` directly; no `settings.local.json` appeared in the scratch folder). Live note: the Bash dialog has 4 options (option 3 switches to auto mode) and the Write dialog's option 2 switches to accept-edits mode; `1` is still Yes once.
    - Verified refusals (nothing sent, one outcome line each): working entry and done (idle) entry: "has no pending permission prompt"; copy mode: "is in copy mode; leave it and try again"; synchronized panes: "has synchronized panes; keys would reach other panes too" (turned off again, confirmed `off`). Dialog stayed pending after the copy-mode and synchronized refusals.
    - Question dialog (AskUserQuestion, footer `↑/↓ to navigate · Enter to select · Esc to cancel`): refused, nothing sent, but with "has no pending permission prompt" instead of "only permission prompts can be approved from the popup", because `claude_screen_kind` printed `other` (the question footer order differs from the one it matches).

    - **Re-run after the detection fix, 2026-12-08 (manual; T042 and T043 now [X]).** Same setup (Claude Code v2.1.339, throwaway `tmux -L` server, `claude agents --setting-sources project --permission-mode default`), driven through `scripts/actions.sh approve <pane> <fingerprint> <client>` with the fingerprint from `pane_fingerprint`.
      - Approve: live Bash dialog (`curl -sI https://example.com`), Fetch dialog and Write dialog (`Do you want to create hello.txt?`) were each approved: outcome `approved once in tmuxai-scratch.iwKEBx`, the tool ran (curl returned 200, fetch answered, `hello.txt` created).
      - No always-allow rule: no `settings*.json` or `.claude` appeared in the scratch folder, and no settings file under `~/.claude` changed during the run.
      - Fingerprint: with the Bash dialog pending the `●` before `Running 1 shell command…` was seen on and off, and the fingerprint stayed 644349525 across 8 samples over about 6 s, then 6 more. The Write dialog fingerprint was stable for 11 s. Fingerprints changed only while the model was still drawing before the dialog appeared. No line still flips the fingerprint.
      - Question dialog (AskUserQuestion): refused with `only permission prompts can be approved from the popup`, screen unchanged.
      - Refusals: idle entry and working entry: `has no pending permission prompt`; copy mode: `is in copy mode; leave it and try again`; synchronized panes: `has synchronized panes; keys would reach other panes too` (turned off again, confirmed `0`).

  - **T024 (gate L4, informational), 2026-12-08.** Claude Code v2.1.339, throwaway `tmux -L` server, `claude agents --setting-sources project --permission-mode default`, session opened from the agent view. Vim mode is not enabled with project-only setting sources (no `-- INSERT --` footer at the idle prompt; the footer was only `manual mode on`), so Esc changed nothing visible and `i` was typed into the input as the letter `i`. NORMAL-mode marker therefore NOT observed; not enabled in the user's settings. The `-- INSERT --` requirement stays unverified live.

  - **T032 and T053 (gate L7, reply and kill halves), 2026-12-08.** First reply-half run FAILED: Ctrl-C at the reply prompt killed `actions.sh` silently (exit 130, no cancelled line). Fixed test-first: new cases `tests/cases/actions-reply-sigint-cancel.sh` and `tests/cases/actions-kill-sigint-cancel.sh`; the `read_answer` helper in `scripts/actions.sh` traps INT only while waiting for the answer, and after a confirmed answer SIGINT is ignored so a send or stop completes. Re-run PASS on both halves, Claude Code 2.1.339, throwaway `tmux -L` servers: one `tmuxai: reply cancelled, nothing sent` / `tmuxai: kill cancelled, nothing stopped` line, same row, fzf still running, nothing sent or stopped. Reply's screen check needed vim mode (`-- INSERT --`), observed with editorMode vim.

  - **T044 (gate L11), 2026-12-08.** PASS on Claude Code 2.1.339: the attach client command line `claude attach c41fd960` became `/home/rabeta/.local/bin/claude agents` (same pid) after Left to the agent view and stayed so after opening session B; probe sessions stopped and removed.

  - **T057 (SC-009), 2026-12-08.** PASS: on a throwaway server, `list-keys`, global/window/pane/server options, hooks and environment were identical before load and after `uninstall.tmux`; no `actions.sh`/`focus-guard.sh` process left; `tmuxai.tmux`, `uninstall.tmux`, `tests/run.sh`, `scripts/preview.sh` unchanged vs HEAD. Incident: the tester's first attempt had a quoting bug and most likely ran `tmuxai.tmux` then `uninstall.tmux` against the owner's default tmux server, unbinding the popup key and clearing `@tmuxai-claude-*` pane options there; reported to the owner with the reload command.

  - **T058, 2026-12-08.** Scan clean: no placeholder/skip/stub markers in changed or new files, no tracked test file modified, no restart code.

**Checkpoint**: approve works and is independently testable. This is the MVP.

---

## Phase 5: User Story 3 - Stop a Claude agent from the popup (Priority: P3)

**Goal**: `alt-x` identifies the session without doubt, asks a default-no question naming the session and project, and runs `claude stop <id>`. The session stays resumable.

**Independent Test**: on a scratch session, `alt-x` then Enter (or `n`): nothing stops. `alt-x` then `y`: "stopping…" shows, the line reads `stopped "<name>" in <project>; resume with: claude attach <id>`, and `claude attach <id>` reopens the conversation.

### Blocking gate

- [x] T044 [US3] **Gate L11 (blocks T049; recurring after each Claude upgrade).** On a throwaway `tmux -L` server, re-run `ev/a.sh` (or an equivalent probe) through `tmux run-shell`: confirm the attach client's command line stops being `claude attach <id>` once the client navigates to the agent view and opens another session. Record the Claude version and result in the notes section. Never probe the user's real panes.

### Tests for User Story 3 (write first, confirm they FAIL)

- [x] T045 [P] [US3] Write failing unit case `tests/cases/claude-attach-id.sh` (cases 20, 21): `claude attach 737aaf7a` gives `737aaf7a`, a zsh line plus that line gives the same; each of `claude agents`, `/home/u/.local/bin/claude attach 737aaf7a`, two attach lines, uppercase hex, 9 hex characters, a trailing extra argument, `claude attach myname`, plain `claude` gives empty.
- [x] T046 [P] [US3] Write failing unit case `tests/cases/claude-in-agent-view.sh` (case 21a): succeeds for `claude agents` and `/home/u/.local/bin/claude agents --cwd /x`, fails for `claude attach 737aaf7a`, a zsh line and empty input.
- [x] T047 [P] [US3] Write failing sandbox cases for identification: `tests/cases/actions-kill-agent-view-refused.sh` (case 34: process lines hold `/…/claude agents` and no exact attach line, pane title `2 awaiting input · claude agents`, no prompt, no `claude stop`, "cannot tell which Claude session", refused even when the title is also a listed session name), `tests/cases/actions-kill-title-fallback.sh` (case 34a unique title matching exactly one session, prompt shows name and project, `claude stop` once with that id), `tests/cases/actions-kill-title-ambiguous.sh` (cases 34b same title in another pane of the folder, 34c two sessions share name and folder, 34d title matches nothing or is empty; each refused with no prompt and no stop), `tests/cases/actions-kill-attach-wins.sh` (case 34e exact attach line with an ambiguous title: the attach line wins).
- [x] T048 [P] [US3] Write failing sandbox cases for the confirm and stop path: `tests/cases/actions-kill-confirm-yes.sh` (case 42: with `y` the prompt shows the session's name from the stub session list and the project, "stopping…" is printed, exactly one `claude stop <id>`, outcome "stopped"), `tests/cases/actions-kill-cancel.sh` (case 43: empty answer, `n` or EOF, no `claude stop`, "kill cancelled"), `tests/cases/actions-kill-id-moves.sh` (case 44: the resolved id changes after the answer, no `claude stop`), `tests/cases/actions-kill-stop-fails.sh` (case 45: "failed: could not stop"), `tests/cases/actions-kill-no-claude.sh` (case 46: `claude` absent from PATH, "the claude command was not found", no prompt), `tests/cases/actions-kill-not-listed.sh` (case 47: id absent from the session list, refused, no prompt, no stop), `tests/cases/actions-kill-name-sanitised.sh` (case 48: a session name holding an escape byte is shown sanitised).

### Implementation for User Story 3

- [x] T049 [US3] In `scripts/lib.sh` implement `claude_attach_id` (prints the 8-hex id when exactly one line is exactly `claude attach <8 lowercase hex>`, else nothing) and `claude_in_agent_view` (exit 0 when a line is `claude agents` with any path prefix and any further arguments, else 1, prints nothing). Pure, `LC_ALL=C`. Data-model constraint: session id is "8 lowercase hex characters, or empty, which means refused. A `claude agents` process line is refused, never matched." Depends on T045, T046, T044.
- [x] T050 [US3] In `scripts/actions.sh` add the `kill` verb. Data-model flow: "common checks → `claude` on PATH → `jq` on PATH → `ps` process lines → refuse if they show `claude agents` → session id (attach line, else the unambiguous title rule) → session name, which must be listed → ask (default no) → common checks again and the id resolved again, which must be the same → print "stopping…" → `timeout 10 claude stop ID` → outcome." The id comes from `claude_attach_id` over `ps -o args= -p PID --ppid PID`, else from the shared helpers `strip_status_glyph` and `session_id_by_name_cwd` with one `list-panes -a` call (folder and title per pane, sanitised, title unique in its folder). Data-model rule: the session name is "sanitised; `(unnamed session)` when the name is empty; absent from the list means refused". Confirmation: "`y` or `yes`, in any case with surrounding spaces ignored, is yes. Everything else, including EOF, is no. The default is no." `ps` is called on this path only. Every `claude` call is wrapped in `timeout 10`. Depends on T047, T048, T049, T019.
- [x] T051 [US3] Run `bash tests/run.sh`: T045 to T048 pass, the 20 `claude-restore-*` cases still pass unedited, and the suite is otherwise green. Depends on T050.
- [x] T052 [US3] In `scripts/popup.sh` add the bind `alt-x` as fzf `execute` running `actions.sh kill {1} {3} <client>`. Depends on T022, T051.
- [x] T053 [US3] **Gate L7 (kill half).** In the real `--tmux` popup on a throwaway session, open the kill question and press Ctrl-C: back at the list on the same row, one "cancelled" line. Depends on T052.
- [ ] T054 [US3] Walk quickstart.md "Story 3 - kill" steps 1 to 4 and the "Claude-only and identity" section on throwaway sessions only: cancel with Enter and with `n`, `y` stops the session and every pane attached to it shows it stopped, `claude attach <id>` reopens it, the unique-title fallback works and a duplicate title is refused, agent-view panes are refused for kill, `alt-a` and `alt-r`, a pi or opencode entry refuses every key, and a pane closed behind the question gives "that pane is gone". Record as manual. Depends on T052.

**Checkpoint**: all three actions work independently.

---

## Phase 6: Polish and cross-cutting

- [x] T055 [P] Add the "Actions" section to `README.md`: the three keys, Claude Code only, the refusals, Ctrl-C cancels, kill affects every pane showing the same session and identifies it by the attach line or a unique title, and that restart is not offered.
- [ ] T056 **Gate L10.** In a ~50-column scratch pane trigger a Fetch or Write dialog and capture it; with 5 or more subagents running capture a dialog again for the real roster lines. If the shapes differ from the reconstructed fixtures, replace those new fixtures (and only new files from this feature) and re-run the suite. A mismatch only causes refusal, so this blocks nothing.
- [x] T057 Verify SC-009: before loading the plugin save `tmux list-keys`, `tmux show-options -g` and `tmux show-options -p -t <a claude pane>` on a throwaway server; load it, use each action once, run `tmux run-shell <plugin_dir>/uninstall.tmux`, compare (identical), and confirm no `actions.sh` process remains. Confirm `git diff --stat` shows `tmuxai.tmux`, `uninstall.tmux`, `tests/run.sh` and `scripts/preview.sh` unchanged.
- [x] T058 Run the no-fake-completion scan over every changed or new file (TODO-style placeholders, skipped or exclusive-focus tests, stub tests, unimplemented branches), confirm no existing test file was modified (`git diff --stat -- tests/cases tests/fixtures` shows only additions), and confirm no restart code or task exists.
- [ ] T059 Run `bash tests/run.sh` a final time and walk quickstart.md "Verify the non-negotiables" (SC-003, SC-004, SC-005, SC-007). Report which checks were automated (the suite) and which were manual (the gates and steps), as Constitution IV requires. Do not stage or commit; ask the owner first.

---

## Dependencies and Execution Order

### Phase dependencies

- **Setup (Phase 1)**: none. T002 and T003 run in parallel after T001.
- **Foundational (Phase 2)**: needs Setup. Blocks every story. Internal order: extraction (T004 to T008) with the before and after restore runs; lister field (T009 to T011); screen recogniser (T012 to T016); `actions.sh` common checks (T017 to T020); L9 probe T021 before the guard T022.
- **Stories**: all need Phase 2 only. US1 also needs gate L8 (T023). US3 also needs gate L11 (T044). No story depends on another story's code.
- **Polish (Phase 6)**: after the stories you intend to ship.

### Blocking gates

- **L8 (T023)** before any reply test-of-send or implementation task (T026 onward in Phase 3).
- **L9 probe (T021)** before the focus guard (T022). L9 is re-run with real binds in T041.
- **L11 (T044)** before the kill implementation (T049, T050).
- **L3** (T042), **L5/L6** (T040) and **L7** (T032, T053) sit after the bind they exercise. **L4** (T024) is informational. **L10** (T056) is non-blocking.

### Within each story

Failing test tasks first, then library functions, then `actions.sh`, then the `popup.sh` bind, then the live gates and the manual quickstart steps.

### Parallel opportunities

- Setup: T002, T003.
- Foundational: T005 with T006; T012 to T015 together; T017 with T018. T009 can run alongside the extraction work (different files), but T010 and T007 both touch `scripts/lib.sh` or its callers, so keep T007 and T016 sequential.
- US1: T025, T026, T027. US2: T034, T035, T036. US3: T045, T046, T047, T048.
- After Phase 2, the three stories can run in parallel by different people, except that T022, T031, T039 and T052 all edit `scripts/popup.sh` and T029, T037, T050 all edit `scripts/actions.sh`, so those pairs are serial.

### Parallel example: User Story 3 tests

```text
Task: "Failing unit case tests/cases/claude-attach-id.sh (cases 20, 21)"
Task: "Failing unit case tests/cases/claude-in-agent-view.sh (case 21a)"
Task: "Failing sandbox cases tests/cases/actions-kill-*.sh identification (34 to 34e)"
Task: "Failing sandbox cases tests/cases/actions-kill-*.sh confirm and stop (42 to 48)"
```

---

## Implementation Strategy

### MVP first

The MVP is Phase 1, Phase 2 and Phase 4 (US2, approve). The plan builds approve first because it is the only story with no blocking live gate besides the guard, and because gate L8 can stop reply. Ship order: Setup, Foundational, US2 (approve, with L5, L6, L9, L3), then stop and validate on a throwaway server.

### Incremental delivery

1. Setup, then Foundational (extraction guarded by the restore tests before and after).
2. US2 approve: the MVP. Validate, then it can be committed on the owner's yes.
3. US1 reply, only after L8 passes. If L8 fails, stop and ask the owner.
4. US3 kill, after L11.
5. Polish: README, L10, uninstall check, final suite run.

Each story is a separate, reloadable, observable commit (Constitution II), and each commit is made only on the owner's explicit confirmation.

### Notes section (fill in during the work)

- L8 result: PASSED with an owner decision, 2026-12-08, "treat dim as empty" (see T023 note below).
  - T023 (live, Claude Code v2.1.339, throwaway tmux server, scratch folder, ten turns, each captured plain and escape-preserving), 2026-12-08, T023 checked. Claude sometimes pre-fills its empty input with a suggested reply: after 3 of the 5 turns that ended with a question to the user (turns 2, 4, 8), after none of the 5 other turns. In the plain capture the suggestion is indistinguishable from typed text (the input line reads the marker, NBSP, then e.g. "yes"). Only the escape-preserving capture marks it: the text after the marker is wrapped in SGR 2 (dim) up to a reset. Typing over a suggestion replaced it; the submitted turn held only the typed text. Not tested: whether Enter alone submits the suggestion.
  - Decision: reply reads the pane with an escape-preserving capture. If everything after the marker on the input line is dim, the input counts as empty and reply may send (typing replaces the suggestion). Any non-dim visible character means typed text and reply refuses. The fingerprint stays on the plain text as the lister computes it (suggestion included), so a suggestion appearing after the last refresh gives "changed since the last refresh". Design: pure helper `strip_prompt_suggestion` in `scripts/lib.sh` (T028a, T028b); approve and the lister are unchanged.
- L9 results ((a) reload-caused `FZF_ACTION`, (b) user move, (c) whether `focus` fires on a reorder that keeps the pane focused):
  - Tested 2026-12-08 on fzf 0.74.2 (3337be9d), throwaway `tmux -L` server, `--layout=reverse --delimiter '\t' --with-nth 2 --track --id-nth 1`, `every(1):reload-sync(cat <scratch file>)`, probe `focus:execute-silent(echo "$FZF_ACTION|{1}" >> log)`, rows rewritten between steps.
  - (a) A reload that moves the cursor because the selected row vanished DOES fire `focus` (when the cursor index changes), but `FZF_ACTION` is NOT `reload-sync`: it is the stale last user action (`down` after `down` moves; the reload and the every(1) timer are not recorded). When the vanished row is replaced at the same index, no `focus` fires at all.
  - (b) User moves: `down` -> `down`, `tab` (bound to `up`) -> `up`; the value is the bound action name.
  - (c) YES, `focus` fires on a reorder that keeps the same pane focused (same `{1}`), with the same stale `FZF_ACTION` (`down`). A reorder that does not change the cursor index fires nothing.
  - Conclusion: `FZF_ACTION` cannot tell a reload move from a user move or a reorder (stale last user action in every case), so the plain `reload-sync` guard never disables the keys.
  - Ordering (transform probe): a key's whole chain (`execute-silent+down+execute-silent`) runs BEFORE the `focus` event it causes, so a movement key cannot `rebind` after focus; it can only leave a mark that the focus transform reads.
  - Verified design (marker guard, Raul's choice), one per-popup state dir `D` (mktemp -d, exported, removed by the exit trap) with two files: `ref` (last focused pane_ref) and `u` (epoch seconds of the last user cursor key). Every movement key is bound as `<key>:execute-silent(date +%s > $D/u)+<action>` (probed: up, down, tab, btab, ctrl-g). The `focus` transform runs a script with `{1}`: first focus (no `ref`) prints `rebind(alt-r,alt-a,alt-x)`; same ref as `ref` prints nothing (reorder, no change); otherwise it removes `u` and prints `rebind(...)` if `u` is at most 2 s old, else `unbind(...)`. The age limit stops a mark left by a key at a list edge (no focus fired) from excusing a later reload move; the reload runs every 1 s.
  - Evidence (fzf 0.74.2, `transform` form, probe in /tmp, since deleted): start alt-r works; after user moves alt-r works; selected row vanished (p5 to p4) -> alt-r dead; reorder with same ref while disabled -> still dead; user up/tab/ctrl-g -> alt-r works at once; reorder with same ref while enabled -> still works; down at the bottom edge, 4 s wait, focused row vanished -> alt-r dead (stale mark ignored).
  - Not verified: keys fzf binds by default that popup.sh does not rebind (ctrl-j/k/p/n, page-up/down, home/end, mouse click, typing): they would count as reload moves unless also wrapped with the mark; the real popup `--tmux` mode; the inline (non-script) form of the transform; one run missed a single alt-r right after four fast Downs (timing of the test harness, not reproduced in 3 repeats).
  - T041 (full L9, real popup.sh and focus-guard.sh, tmux 3.7b, fzf 0.74.2), 2026-12-08, FAILED, T041 left unchecked. Throwaway `tmux -L` server, five scratch panes running a symlink named `claude` (sleep), a pty-attached client, real `popup.sh` through `run-shell`, keys sent through the pty. `$D` does reach the `focus` transform and `execute-silent` inside the `--tmux` popup (`$D/ref` followed the cursor, `$D/u` appeared after tab); alt-a reached `actions.sh` and printed the refusal line.
  - Step 1-3 FAIL: with the cursor on p3 (middle row) and that pane killed, the reload put p4 at the same list index. fzf fired NO `focus` event (`$D/ref` stayed `%2` for 3+ s), so alt-a stayed bound: +1 s "that pane is gone", +3 s "refused: p4 has no pending permission prompt" (repeated 3 times, same result). Same with p4 killed (cursor moved to p5, ref unchanged) and with the last row p5 killed (alt-a still fires). This is the "replaced at the same index" case already noted in (a) above: the guard assumes a focus event that never comes. The T021 evidence only covered a vanished row that changes the cursor index.
  - Step 4, 5, 6 not credited: step 4 (stays off) cannot hold when the guard never turns it off. Seen anyway: a user tab then alt-a gave a line at once; a reorder that kept the same ref while keys were enabled left alt-a working (same project named), but the reorder-while-enabled run moved the focused row itself in one attempt, so it is not a clean reorder result.
  - Not verified: a kill that does change the cursor index (focus fires, guard should unbind); the reorder step cleanly; rapid double tab (one run showed the second tab not moving the cursor).
  - T041 re-run (new design: alt-a runs only when `focus-guard.sh check {1}` succeeds), 2026-12-08, PASSED, T041 checked. Throwaway `tmux -L` server, five scratch panes (sleep symlinked as `claude`), pty-attached client, real `popup.sh` via a `run-shell` bind on a test copy of `scripts/` whose `actions.sh` and `focus-guard.sh` only append a log line (approve never reaches a real session). fzf 0.74.2, tmux 3.7b.
    - alt-a on the first row at open: `check %0` passed, `approve %0` ran. After tab: acts on the new row at once (`%1`, `%2`).
    - Step 1-3 (the earlier FAIL): focused `%2` killed, `%3` took its index, no `focus` event, ref stayed `%2`: alt-a gave `check %3` failed, no `actions.sh` call, at +4 s and +8 s. Step 4: a tab then arms the new row (`approve %4`).
    - Kill of the focused last row (cursor moves): alt-a no-op (`check %4` vs ref `%3`); the next tab arms `%4`.
    - Step 6 reorder (an unrelated row above vanished, focused row kept): alt-a still works (`approve %3`).
    - Unmarked movement: ctrl-j to a different row and a typed filter that moved the cursor both left alt-a a no-op (check failed, no action).
    - Legend hidden at start, `alt-?` shows it. Harness note: about 1 alt-a in 5 never reached fzf (no `check` logged, no action), so each probe was retried until a `check` was logged; a lost key is harmless.
- L4 result:
- L11 result and Claude version:

## Notes

- [P] tasks touch different files and have no dependency on an unfinished task.
- Verify each new case fails before the implementation task, and passes after.
- Restart (spec US4, FR-010, FR-011) is deliberately absent.
- Live checks use throwaway sessions and a throwaway `tmux -L` server, never the user's real Claude panes or sessions.
