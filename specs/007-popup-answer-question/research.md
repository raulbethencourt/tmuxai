# Phase 0 Research: Answer Claude Questions from the Popup

Checked on 2026-12-08 against Claude Code 2.1.339, tmux 3.7b and fzf 0.74.2.

Labels:
- **CAPTURED**: taken live for this spec, in `captures/` (summary in `captures/findings.md`, sections Q1 to Q6).
- **MEASURED**: run on this machine while planning (fzf man page, `tmux list-keys`, `claude_screen_kind` over the captures).
- **REPO**: read from the current, uncommitted spec 006 code (`scripts/actions.sh`, `scripts/popup.sh`, `scripts/lib.sh`, `tests/`).

Every requirement resolves below. No NEEDS CLARIFICATION remains.

**Revised 2026-12-08 after the critic's BLOCK.** Changed: R3 (the cursor must be on an option row; single-pick footer defined; anchored patterns; option-shaped question lines), R4 (routing simplified), R5 and R6 (residual race recorded as an accepted risk; fingerprint hold time), R7 (`sent option N` wording), R8 (fixtures match production capture; new reconstructions), live checks L0 (new, gating), L2, L5, L8 (now informational) and L9.

**Revised again 2026-12-08 after the critic's second review (REVISE, no blockers) and the owner's decisions.** Changed: R3 (rule 1 refuses a focus marker on a roster row; rule 2 notes that the `Enter to confirm` footer may belong to other dialogs; rules 3 and 6 follow gate L8), R5 (the race gap, and nothing runs between the last check and the send), R6 (answering while subagents run is refused, owner's decision (a); the 006 fingerprint is not reworked), R8 (L8 captures, roster-focus reconstruction), live checks L0 (fresh test session, each launch kind), L8 (now gating the parser, throwaway server only) and L9 (confirms the refusal only).

## R1. The answer key

**Decision**: `alt-q` ("question"), bound inside fzf only, as an `execute(...)` bind behind the same focus-guard prefix as the 006 keys: `${guard_q} check {1} && …`, the form popup.sh gives `alt-r`, `alt-a` and `alt-x` today. The legend reads `M-q answer`.

**Rationale**:
- **MEASURED** (fzf 0.74.2 man page): fzf's default alt bindings are `alt-b`, `alt-f`, `alt-d`, `alt-bs` and the alt-arrows. `alt-q` is not one of them.
- **MEASURED** (`tmux list-keys -T root`): the owner's root table binds `M-h/j/k/l` and mouse keys only, so `alt-q` reaches fzf.
- **REPO**: popup.sh binds `alt-r`, `alt-a`, `alt-x`, `alt-?`, tab, btab, ctrl-g, up, down, ctrl-j/k/n/p (focus-guard fix in progress), f2, ctrl-/ and `every(1)`. `alt-q` is free. Ctrl-Q, which dismisses the popup, is a different key.
- `alt-a` is approve, so the obvious "a for answer" is taken. `alt-q` names what is being answered.

**Alternatives considered**:
- `alt-s`: 006 reserved it for the deferred restart (006 research R8).
- `alt-o` ("option") and `alt-n`: both free, but weaker as reminders. Either one is a one-word swap if L1 shows `alt-q` is caught by the terminal.
- A printable key: it would type into the fzf filter.

## R2. How the user picks: a numbered prompt, not a nested fzf

**Decision**: the bind is `execute(...)`, so fzf hands the popup terminal to `actions.sh`, as it does for reply and kill (006 R10). `actions.sh answer` prints:

```
<question>

  1. <label 1>
  2. <label 2>
Pick an option for <project>, 1-N (empty cancels): 
```

It then reads one line with the existing `read_answer` helper. The user types the option's number and presses Enter.
- Typing the number is the explicit pick, and Enter confirms it. An empty line, EOF or Ctrl-C cancels with nothing sent (FR-006).
- Nothing is preselected: Enter alone cancels.
- The surrounding spaces of the answer are removed. The rest must be one digit from 1 to N, where N is the number of real options. Anything else is refused with nothing sent. The typed text is never echoed in the outcome line.
- The question and labels are printed after `_tmuxai_sanitize_field`, which drops control bytes (edge case "characters that would disturb the popup"). They are not shortened. The terminal wraps a long line, and the user picks by number, so wrapping changes nothing that is sent.

**Rationale**:
- **SC-001**: the tmux prefix and the popup key (2 with the default `a` binding, bound in the prefix table by `tmuxai.tmux`), the moves needed to select the agent's row, `alt-q`, the digit, Enter. That is 5 keystrokes plus the row moves, the same for every option, not only the first. The spec's "at most 4" left out the prefix and the row selection (spec amendment SC-001).
- FR-006 forbids a preselected option. fzf always has a cursor row, so Enter in a nested fzf accepts whatever row it starts on. Avoiding that needs extra binds (for example disabling `accept` until a move), which is the state machine 006 R10 already rejected.
- `read_answer` already gives one-line cancel on EOF and Ctrl-C, and ignores SIGINT after the answer so a send is never cut in half (REPO). Reply's Ctrl-C case is the model for the new test.
- Plain `read` without readline: an arrow key arrives as an escape sequence, which is not a digit, so it is refused.
- **Size**: the popup does not open below 80x15 (spec 001). The parser accepts at most 8 options (R3). A one-line question, a blank line, 8 options and the prompt take 11 rows. The two captured questions had 2 and 4 options.

**Alternatives considered**:
- A nested `fzf` inside the `execute`: a preselected cursor, a second fzf instance inside a `--tmux` popup child (untested terminal hand-off), and more code.
- tmux `display-menu` or `command-prompt`: drawn outside the popup, and their command strings would have to carry screen text (006 R10 injection concern).
- An extra `y/N` confirmation after the digit: one more keystroke breaks SC-001, and the digit plus Enter is already an explicit pick and confirm.

## R3. Reading the question: `claude_question_options`

**Decision**: a new pure function in `scripts/lib.sh`. It reads a plain pane capture on stdin and prints a verdict on line 1:

| Verdict | Meaning |
|---|---|
| `single` | exactly one single-pick question in layout L, read without doubt. Line 2 is the question text, then one line per real option, `N<TAB>label`, N = 1..count. |
| `tabs` | the bottom footer shows a tabbed (several-question) dialog |
| `multi` | the bottom footer shows a multi-pick dialog |
| `unreadable` | a single-pick footer is present but the rest does not match layout L exactly, including the pane's cursor not being on an option row |
| `none` | no question footer at the bottom |

It runs `strip_claude_tasklist`, then one `LC_ALL=C awk` with literal multibyte strings, as `claude_screen_kind` does. Every line has its trailing ASCII spaces removed first. Production captures (`capture-pane -p`, no `-J` or `-N`) carry none; the `-J` captures in `captures/` do, so the trim makes both parse the same (fixtures: R8).

**Single-pick footer**: a line that contains both `Enter to select` and `Esc to cancel`. Every rule below that speaks of "a single-pick footer" means this.

**Anchoring**: every line pattern below is a whole-line match, anchored at both ends (`^…$`), never a substring search. Text inside the question or a label can only match a shape it fully has.

**Layout L, the only answerable layout** (**CAPTURED**, findings "Layout seen live"; every live run, foreground and attached background, used it):

```
<rule>
  Ask · <header>
<blank>
  <question line(s)>
  ❯ 1. <label>           cursor "❯ " or two spaces, then "N. "; the cursor must sit on one of these rows
       <description>      7 or more spaces
    2. <label>
       <description>
    3. Type something else   the last numbered row, never with the cursor
<blank>
  ↑/↓ to navigate · Enter to select · Esc to cancel
<rule with label>             (absent on the attached session)
```

Rules, in order:

1. **Bottom.** From the end, skip blank lines, rules (`─` runs with an optional inner label, the same shape `claude_screen_kind` uses) and roster lines (`  ● …`, `  ◯ …`, `❯ ● …`, the shape 006 R1 strips). The first remaining line is the footer line E. If any skipped roster line starts with `❯ ` (the focus marker the roster main row can carry, pinned as `❯ ● main` by `tests/cases/claude-subagents-working-roster-variants.sh`), the verdict is `unreadable`: keyboard focus is then on the roster, not the dialog, and a digit's target is unknown.
2. **Footer.**
   - E contains `←/→ to switch` (**CAPTURED**, tabs layout L) or `Tab/Arrow keys to navigate` (the repo's older tabbed fixture): `tabs`.
   - E contains `Space to toggle`, or E is exactly `  ↑/↓ to navigate · Enter to confirm · Esc to cancel` (**CAPTURED**, multi-pick with the cursor on Submit): `multi`. This exact line may also be the footer of other dialogs not seen live; such a screen is then refused as "several picks", a reason that may be imprecise. Nothing is sent either way.
   - E is exactly `  ↑/↓ to navigate · Enter to select · Esc to cancel` (two-space indent): go on.
   - E is any other single-pick footer (it holds both `Enter to select` and `Esc to cancel`), with a different indent or with the items in the other order (the repo's older fixtures): `unreadable`. Likewise any other footer that contains `↑/↓ to navigate` (for example the INSERT variant `-- INSERT -- · ↑/↓ to navigate · Enter to submit · ctrl+g to edit in Nvim` shown with the free-text row focused, gate L8) is `unreadable`, not `none`: a question is visibly open. This applies on top of rule 3.
   - Otherwise: `none`. Permission footers lack `Enter to select`; the fetch dialog's ` Enter to confirm · Esc to cancel` is not the multi-pick line above, so permission dialogs give `none` here (they are routed earlier, R4).
3. **The free-text row.** Above E, skip blank lines. The next line must be exactly `    K. Type something else` (four spaces, no cursor), with K one digit. Otherwise `unreadable`. In particular **the cursor on this row is refused**, whatever the row shows: `  ❯ K. Type something else`, an empty input or typed text. In a plain capture a focused, empty inline input may look exactly like its placeholder, and Q3 proved that a digit selects and submits only with the cursor on an option row. With the cursor here, a digit could become free text, and the outcome line would then report a pick that never happened (FR-007, SC-004). Whether focus on this row always moves the `❯` onto it is settled by gate L8 before the parser is written (rule 6).
4. **The header.** The nearest line above that row matching `  Ask · ` followed by a non-space is the header H. Line H−1 must be a rule. Otherwise `unreadable`.
5. **The body**, lines H+1 to the free-text row, read top-down:
   - before the first option row: blank lines, and question lines (two spaces then a character that is neither a space nor `❯`), joined with one space. Any other line is `unreadable`.
   - option rows: the whole line is `  ❯ N. label` or `    N. label`, N one digit 1 to 9, the label starting with a non-space. The first N is 1 and each next one is the previous plus one. A gap, a repeat or an out-of-order number is `unreadable`.
   - a question line that has an option row's shape (for example a numbered list inside the question, `    1. Use Redis`) is read as an option row. The real options then repeat its number, or a question line follows it, so the screen is `unreadable`. Nothing tries to tell the two apart.
   - description lines (7 or more spaces then a non-space) only after an option row. A blank line or any other line between option rows is `unreadable`.
   - The question text must be non-empty, there must be at least one option row, and K must be the last option number plus one.
6. **Cursor.** Exactly one option row, 1 to N, starts with `  ❯ `. The free-text row never carries it (rule 3). No cursor, or two, is `unreadable`. **Follows gate L8**, which captures the last option with the cursor, then the free-text row with focus:
   - the `❯` moves onto the free-text row: rule 3 refuses it as it stands;
   - the `❯` stays on the last option, and the two captures differ in a line rules 2 to 5 already require exactly (the free-text row, the footer): those rules refuse it as they stand;
   - they differ only in a line no rule checks: one more anchored rule refuses that line's focused shape;
   - they are identical: the parser cannot tell them apart, so the cursor must sit on rows 1 to N−1, and the cursor on the last real option N is `unreadable` (a one-option question is then always refused; the user moves the cursor up in the pane, or answers there).

   In every branch both L8 captures are fixtures, and the free-text-focus one gives `unreadable`.

**What this refuses, by construction** (spec Edge Cases):
- numbering gaps and repeats (rule 5);
- an empty label: `    2.` matches neither an option row nor a description, so `unreadable`;
- a list that does not fit on screen: the header scrolls off (rule 4), or a scroll marker appears between rows (rule 5), or numbering does not start at 1;
- more than 8 options: row 10 has two digits and matches nothing;
- the cursor on the free-text row, whatever that row shows (placeholder, empty input, typed text): rule 3, and focus on it however L8 shows it: rule 6;
- the `❯ ` focus marker on a subagent roster row: rule 1;
- a free-text row whose text changed (`Type something.`, typed text): rule 3;
- an option-shaped line inside the question text: rule 5;
- Claude's agent view (`claude agents`), whose rows are not layout L: expected `none` or `unreadable` (L5 confirms on a live capture);
- checkbox rows under a single-pick footer: the free-text row reads `4. [ ] Type something else`, rule 3;
- every layout other than L, including the repo's `☐`-chip layout (rule 2) and the headerless task-list fixture (rule 2).

**The `☐`-chip layout is refused, not answered.** The repo fixtures `claude-question-dialog*.txt` (`☐ Color`, column-0 options, `Type something.`, a rule, `4. Chat about this`) carry the same version string but could not be reproduced live (findings Q5). Digit delivery was proven only on layout L (R5). Answering a layout whose key behaviour is unproven is a guess, so it is refused as `unreadable` with "answer it in the pane". L7 reopens this if the layout is seen again. FR-005's "Chat about this is never offered" holds trivially.

**Labels are display only.** The number decides what is sent (R5). `(Recommended)` is plain label text (**CAPTURED**, findings Q2) and stays in the label. There is no glyph to strip and nothing is preselected for it.

**Rationale**:
- The spec asks for refusal on any doubt (FR-010). Exact-shape rules with an `unreadable` fallback fail toward refusal.
- The free-text row is the bottom anchor because it is always the last numbered row (**CAPTURED** in every single and multi capture), so its number fixes N without guessing.
- Pure text in, text out, so every rule is a unit case against a capture or a marked reconstruction (Constitution IV).

**Alternatives considered**:
- Parsing both layouts. More rules, for a layout no live session showed and whose digit behaviour is untested.
- Reading the options from Claude's session files or hooks: not observational from tmux, and not the screen the user saw.
- Matching only within `claude_screen_kind`'s 12-line window: a 4-option question with descriptions spans about 15 lines.

## R4. Routing: `claude_screen_kind` only for permission dialogs

**Decision**: `claude_screen_kind` is not changed. `actions.sh answer` uses it for one thing: a `permission` kind is refused with the line that points to `M-a`. Every other screen is routed on `claude_question_options` alone.

| `claude_screen_kind` | `claude_question_options` | Result |
|---|---|---|
| `permission` | any | refused, permission dialog, points to `M-a` |
| any other | `single` | proceed |
| any other | `tabs` | refused, several questions |
| any other | `multi` | refused, several picks |
| any other | `unreadable` | refused, could not read |
| any other | `none` | refused, no question (idle, working, answered) |

**Rationale**:
- The parser anchors on the bottom footer itself (R3 rule 1) and `single` is stricter than `question`, so the earlier draft's "both must agree" rule added a routing table with a mismatch row and gave no extra safety (critic nit 10).
- Permission dialogs give `none` in the parser (R3 rule 2). Without the kind they would get "no question" instead of the pointer to `M-a`. That pointer is the only reason the kind is read.
- **MEASURED** (findings Q6): `claude_screen_kind` gives `question` for every single-pick layout L capture and `other` for the live multi-pick and tabbed captures. Neither is `permission`, so none of them is misrouted.
- Adding kinds to `claude_screen_kind` would change what reply and approve receive, which FR-014 forbids. Existing cases pin those lines.
- A false `tabs` or `multi` (for example a transcript quoting a footer) only changes the refusal wording. Nothing is sent either way.

**Alternatives considered**:
- Requiring `question` and `single` together (the earlier draft): redundant, see above.
- Extending `claude_screen_kind`: rejected (FR-014).
- The parser alone, without the kind: loses the `M-a` pointer on permission dialogs.

## R5. Delivery: one literal digit

**Decision**: `tmux send-keys -t PANE -l N`, where N is the confirmed option number, 1 to the option count. There is no Enter, no arrow key and no other key. The free-text row's number and anything after it are never sent.

**Rationale**:
- **CAPTURED** (findings Q3): on layout L the digit selects and submits at once, by absolute number, wherever the cursor is:
  - cursor on 1, `2` gives `Which color? → Blue`;
  - cursor moved to 2, `4` gives `Which fruit? → Date`;
  - an attached background session behaves the same.

  A following Enter would land in the chat prompt, so none is sent.
- **CAPTURED** (findings Q4): Down plus Enter is relative to the cursor. One earlier Down sends the wrong option. Arrows are rejected.
- **CAPTURED** (findings Q1): on multi-pick screens a digit only toggles. That is one more reason multi-pick is refused before any key.
- Q3 sent digits only with the cursor on an option row. The parser requires exactly that (R3 rules 3 and 6), so the proven case is the only one in which a digit is sent.
- The free-text row's digit was deliberately not tried live. The input check (R2) only accepts 1 to N, and N stops before that row (R3 rule 5).

**Residual race, an accepted risk.** The confirm-time capture (R6) and the `send-keys` are two separate tmux commands, and tmux has no atomic check-and-send. In the gap between them, tens of milliseconds covering the fingerprint pipeline and the two awk runs (`claude_screen_kind`, `claude_question_options`), the screen can still change:
- the question can close (answered from another client, the session stopped) and a permission dialog open, where `1` approves once and `2` means "Yes, and don't ask again";
- the chat input can take the digit as text.

No check can close this window from outside the pane, so no extra machinery is added. The window is kept as short as the checks allow: nothing else runs between the last check and the send (no prompt, no output, no other tmux call; only the test that the digit is in the option list). 006's approve and reply carry the same kind of window. Because of it the outcome line says a digit was sent, not that the question was answered (R7). The spec needs the matching limit on SC-003 and FR-009 (plan, spec amendments).

**Alternatives considered**: arrows plus Enter, which depend on the cursor; sending the digit then Enter, where Enter would reach the chat input after the question closes.

## R6. Where the checks run

**Decision**: one function, `answer_screen_check`, runs twice: when the key is pressed (before anything is printed) and again after the confirming Enter (FR-008, FR-009). Each run:

1. captures the pane once with `capture-pane -p -t PANE` (the lister's flags, as approve does);
2. compares `pane_fingerprint` of that capture with the row's `{3}`. A mismatch gives "changed since the last refresh; nothing sent";
3. routes by kind and verdict (R4) and keeps the question and option list.

At confirm, `common_checks` runs first (pane exists, is the same id, runs `claude`, is not in a mode, is not synchronized: FR-008, 006 FR-012 and FR-021), then `answer_screen_check`. The confirmed number must be within the option list from that second read.

**Fingerprint before kind.** Approve classifies first. Answer compares the fingerprint first so that any change between the list and the confirm, including the question being answered in the pane or asked again with other options, ends with "the screen changed" (acceptance scenario 1.4 and the edge cases). The routing then still runs on the confirm-time capture's own text, and the sent number must be in that read's option list. What no check covers is a change after that capture, before the digit lands: R5, residual race.

**Rationale**:
- 006 R4 (REPO): the whole-screen fingerprint is the identity proof for keys sent without a session id, and fzf is paused during `execute`, so `{3}` stays the refresh the user saw.
- Same footer-churn trade-off as 006 R4: if anything on the screen changes while the picker is open, the answer is refused and must be repeated. The picker stays open for seconds (reading, typing the digit), much longer than approve's single keypress. L2 (no subagents) holds the picker open about 30 s, then confirms; it depends on the still-open **006-L3** (a live dialog's fingerprint stable for 2 s); spec 004 L2 measured 3 s on a permission dialog. A refusal is safe, since nothing is sent.
- **Subagents running, owner's decision (a).** Background subagents add roster lines below the dialog whose timers change the screen, so the fingerprint check refuses "changed" and answering is refused while they run. This is a stated limit of this slice. The 006 fingerprint is not reworked. L9 only confirms that the refusal says the screen changed and that nothing is sent.
- No `ps`, no session id and no new tmux call shape. The answer path reuses `common_checks`, `pane_fingerprint`, `read_answer` and `outcome` unchanged.

**Alternatives considered**: checking only at the confirm (FR-009 requires both); a narrower fingerprint (rejected in 006 R4).

## R7. Outcome lines and legend

**Decision**: one `tmuxai: …` line per run through the existing `outcome` helper (`display-message -c CLIENT -l -d 4000`). New lines:

| Outcome | Line (after `tmuxai: `) |
|---|---|
| sent | `sent option <N> "<label>" to <project>` |
| cancelled (empty line, EOF, Ctrl-C) | `answer cancelled, nothing sent` |
| refused: bad number | `refused: that is not one of the listed option numbers; nothing sent` |
| refused: permission | `refused: <project> has a permission prompt open, not a question; use M-a to approve or jump to it` |
| refused: no question | `refused: <project> has no question to answer` |
| refused: tabs | `refused: <project>'s question has several parts; answer it in the pane` |
| refused: multi | `refused: <project>'s question allows several picks; answer it in the pane` |
| refused: unreadable | `refused: could not read <project>'s question without doubt; answer it in the pane` |

Reused unchanged: "that pane is gone", "not running Claude Code (actions are for Claude Code only)" (FR-003), copy mode, synchronized, "changed since the last refresh; nothing sent", "failed: could not send keys to <project>".

The label in the sent line is the sanitised label from the confirm-time read. tmux cuts the line at the client's width. The line says "sent", not "answered": the plugin proves that the digit was sent to a screen that matched, not that Claude took it (R5, residual race).

**Unchanged 006 lines that now under-inform.** Reply's question refusal (`has a question open; jump to it to answer`) and approve's (`only permission prompts can be approved from the popup`) do not mention `alt-q`. FR-014 requires them unchanged, so they stay. The legend and the README point to `alt-q`.

**Legend**: `M-q answer` is inserted after `M-a approve` in the existing one-line header: `M-r reply  M-a approve  M-q answer  M-x kill  M-? hide this`. It stays hidden at start and is toggled by `alt-?`, as in 006.

**Rationale**: the same catalogue style as 006, naming the project in every line where the project is known (FR-011). The bad-number line does not echo input, so control bytes never reach the message line. The sent line holds the number the user typed, already validated as one digit.

## R8. Tests and fixtures

**Decision**:
- **Live copies** into `tests/fixtures/` (plain `.txt` only; answer never uses `-e`), each with its trailing spaces stripped (`sed 's/ *$//'`), so it equals what production `capture-pane -p` returns. The captures were taken with `-J -p` (findings header) on a 150-column pane. No line is wider than 150 columns (**MEASURED**), so `-J` joined nothing and its kept trailing spaces are the only difference. Any later capture, and any capture from a narrower pane, is taken with plain `capture-pane -p`, since there `-J` would join wrapped lines.

  | Capture | Fixture |
  |---|---|
  | `single-2opt-A.txt` | `claude-ask-single-2opt-2.1.339.txt` |
  | `single-4opt-recommended-A.txt` | `claude-ask-single-4opt-recommended-2.1.339.txt` |
  | `single-4opt-cursor-on-2.txt` | `claude-ask-single-4opt-cursor2-2.1.339.txt` |
  | `attached-bg-single-2opt.txt` | `claude-ask-attached-bg-2.1.339.txt` |
  | `multi-3opt-A-initial.txt` | `claude-ask-multi-2.1.339.txt` |
  | `multi-3opt-D-cursor-on-submit.txt` | `claude-ask-multi-submit-2.1.339.txt` |
  | `multiquestion-2tabs-A.txt` | `claude-ask-tabs-2.1.339.txt` |
  | `single-2opt-A-after-digit2.txt` | `claude-ask-answered-2.1.339.txt` |

  The two L8 captures, taken on a throwaway server with plain `capture-pane -p`, are copied the same way as `claude-ask-last-option-2.1.339.txt` and `claude-ask-freetext-focus-2.1.339.txt`.

  They hold a scratch path, test prompts and hook notices, and nothing private.
- **Reconstructions** are built inline in each case from a live copy with `sed`, with a header comment saying so: a gap, a repeat, an empty label, a missing header, no rule above the header, a blank line between options, an unknown line between options, two cursors, no cursor, a changed free-text row, checkbox rows under a single-pick footer, a two-line question, roster rows after the footer, a task list after the footer, a label holding a control byte, the cursor on the free-text row (`  ❯ 5. Type something else`, option 1 without the cursor), an option-shaped line inside the question text (`    1. Use Redis` between the question and option 1), and roster rows after the footer whose main row is `❯ ● main` (`unreadable`, R3 rule 1).
- **Existing fixtures** reused as they are: the older question fixtures (`unreadable`), `claude-dialog-multiquestion.txt` (`tabs`), `claude-dialog-tasklist.txt` (`unreadable`), the permission, idle and working fixtures.
- **Sandbox cases** use `tests/fixtures/actions-sandbox.sh` unchanged: `as_capture`, `as_capture_then`, `as_facts_then`, `as_stdin`, `as_sendkeys_fail`, `as_summary`, `as_sent` and `as_stdout` cover every branch. The Ctrl-C case copies the pattern of `actions-reply-sigint-cancel.sh`. The round trip copies `actions-approve-roundtrip.sh`.
- **A pin case** on `claude_screen_kind` over the new fixtures records today's results (`question` for single-pick L, `other` for multi-pick and tabbed L, never `permission`). Answer reads only `permission` from it (R4), but reply's and approve's refusals on layout L depend on these values (FR-014), so a later change to the recogniser shows up here.
- **A popup source case** in the style of `popup-focus-bindings.sh` checks the `alt-q` bind with the guard form popup.sh uses today, `${guard_q} check {1} && `, and the legend.
- **Existing cases are not edited.**

**Rationale**: the safety claims (SC-003, SC-004, SC-005) are about which digit is sent and when nothing is sent. Recording stubs prove both on every branch.

## Live checks

007's own numbering. 006 gates are cited as 006-L3, 006-L5, 006-L7, 006-L9.

Every check on the owner's own tmux server or real Claude sessions is done by the user, by hand. Automated agents never touch that server or its Claude panes; they use only throwaway servers started with `tmux -f /dev/null -L <name>` (findings, incident note).

| Id | Check | Status / result | Evidence | Blocks |
|---|---|---|---|---|
| L-digit | Digit selects and submits by absolute number, no Enter; foreground and attached background | **CLOSED, PASSED** (R5) | findings Q3; `single-2opt-A*`, `single-4opt-*digit4*`, `attached-bg-*` | — |
| L-arrow | Arrows plus Enter | **CLOSED**: relative to the cursor, rejected (R5) | findings Q4 | — |
| L-multi | Multi-pick shape; digit only toggles | **CLOSED**: refuse (R3, R4) | findings Q1; `multi-3opt-*` | — |
| L-tabs | Tabbed layout L shape | **CLOSED**: footer `←/→ to switch`, refuse | findings Q5; `multiquestion-2tabs-A` | — |
| L-kind | `claude_screen_kind` on each capture | **CLOSED** (R4) | findings Q6 | — |
| L0 | **Gating, before any implementation.** Layout L was seen only on throwaway servers, while the repo's 006 fixture of the same version shows the `☐`-chip layout, and that fixture came from a job session. On his own server the user starts a fresh test session for this check, not a working one, and raises one single-pick question in each launch kind he uses: plain foreground `claude`, `claude attach` of a `claude --bg` session, and a job started from the agent view. He captures each with plain `tmux capture-pane -p -t <pane>` and checks it is layout L (`Ask · <header>`, `Type something else` last, no "Chat about this"). Once the parser exists (implementation step 3), the user runs each capture through `claude_question_options`: each must give `single`. The captures stay out of the repo unless the user vets them for private content | OPEN | — | **all implementation**: a `☐`-chip result in any launch kind means the plan is revisited before any code (R3, R5) |
| L1 | `alt-q` reaches fzf in the owner's terminal; the legend shows `M-q answer`; every other popup key behaves as before (SC-006) | OPEN | — | US1 |
| L2 | Happy path in a scratch session: a 2-option and a 4-option question, with the pane's cursor moved first; the picked option is the one Claude reports; the popup stays open; the outcome line is visible (006-L5); the row leaves waiting on the next refresh. Then, with no background subagents, hold the picker open about 30 s before confirming and record whether it sends or refuses "changed" (R6; depends on 006-L3) | OPEN | — | US1 |
| L3 | Ctrl-C at the pick prompt inside the real `--tmux` popup returns to the list with the same row (as 006-L7) | OPEN | — | US1 |
| L4 | Answer the question in the pane while the picker is open, then confirm: "changed", nothing sent. Same with the question re-asked with other options | OPEN | — | US1 |
| L5 | Multi-pick, tabbed, permission, idle and working screens each refused with their reason, nothing reaches the pane. Also Claude's agent view (`claude agents`) with a waiting question: capture it, expect `none` or `unreadable`, nothing sent; keep the capture as a fixture if it holds nothing private. A `single` there blocks US1 until the parser refuses it | OPEN | — | US2 (US1 if the agent view gives `single`) |
| L6 | The answer key is inert after a reload moved the selection until the user moves (006-L9 guard, with whatever focus-guard form lands) | OPEN | — | US1 |
| L7 | If a `☐`-chip question appears again: capture it and test the digit in a scratch session. Until then it is refused | OPEN, watch | — | none |
| L8 | **Gating, before the parser is written.** Does Claude move the `❯` onto "Type something else" when that row has focus, or leave it on the last option while the inline input has focus? R3 rules 3 and 6 depend on it. Run only on a throwaway `tmux -f /dev/null -L <name>` server: an agent may run it there, never on the owner's tmux server or his Claude panes. In a scratch session raise the 4-option question, press Down until the cursor is on option 4 and capture (last-option capture), press Down once more and capture again (free-text-focus capture), then Esc. Plain `capture-pane -p`, no digit sent. Compare the two (`cmp`), apply the matching branch of R3 rule 6, and keep both captures as fixtures (R8) | OPEN | — | **the parser** (implementation step 3) |
| L9 | A question with 5 or more background subagents (roster below), and one in a ~60-column pane (wrapped question or labels): parsed, or refused as `unreadable`. Replace the reconstructed fixtures if shapes differ. With the subagents running, `alt-q` on the question and confirm: answering is refused while subagents run (owner's decision (a), R6), so this only confirms that the refusal says the screen changed and that nothing is sent | OPEN; a mismatch or a refusal sends nothing | — | none |
