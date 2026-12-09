# Phase 0 Research: Popup Actions for Agents

Checked on the target machine on 2026-12-07, against Claude Code 2.1.337, tmux 3.7b (`mode-keys vi`) and fzf 0.74.2.

Labels:
- **MEASURED**: run live, on the real server or a throwaway `tmux -L` server.
- **CAPTURED**: taken from the earlier capture session.

Evidence paths:
- `ev/` is `~/.claude/jobs/28b36125/tmp/ev/`.
- `cap/` is `~/.claude/jobs/28b36125/tmp/`.
- Neither is part of the repository. Fixtures copied from them are named in R14.

## R1. The screen recogniser `claude_screen_kind`

**Decision**: a pure function. It reads a pane's captured text on stdin and prints exactly one of `permission`, `question`, `prompt` or `other`.

- Approve and reply use it. The lister and preview never call it, so state detection is unchanged.
- It applies `strip_claude_tasklist`, then removes the trailing roster block (consecutive lines starting with two spaces or `❯ `, then `●` or `◯` and a space, with any blank lines between them), then drops trailing blank lines. It examines the last 12 lines that remain (the window).
- The same window serves the anchor check (rule 2b) and the residue scan (rule 3). A long subagent roster below a dialog therefore cannot push the dialog out of the window.

Rules, in order:

1. **question**: a line in the window contains a selector footer: `Enter to select · ↑/↓ to navigate · Esc to cancel`, `↑/↓ to navigate · Enter to select · Esc to cancel` (Claude Code 2.1.339), or `Enter to select · Tab/Arrow keys to navigate · Esc to cancel`. The first and third are the same strings as the `_tmuxai_agents` table.

2. **permission**: let O be the last line in the window that is exactly ` ❯ 1. Yes`.
   - (a) **The question.**
     - Line O−1 ends with `?`.
     - Either O−1 starts with ` Do you want to `, or O−2 starts with ` Do you want to ` and O−1 starts with one space followed by a non-space. This allows the question to wrap onto one extra line in narrow panes.
   - (b) **Bottom anchoring.** Every line after O is one of:
     - blank;
     - an option, three spaces then `[2-9]. `;
     - an indented continuation, 4 or more spaces then a non-space;
     - a dialog footer: one leading space, then ` · `-separated items, one of which is exactly `Esc to cancel` (` Esc to cancel`, ` Enter to confirm · Esc to cancel`, ` Tab to amend · ctrl+x r to report unwanted prompt · Esc to cancel`). Whole items only: `Esc to cancelled` or `Press Esc to cancel` do not count. CAPTURED on v2.1.339 (`bash_live`);
     - a rule: `─` characters, optionally with a short label inside (` ─── label ─`). CAPTURED: the live Fetch and Write dialogs end in a labelled rule.

     Roster lines never appear here, because they were removed before the window was taken.

     Anything else after O fails the rule, in particular the `❯`+NBSP prompt line, `-- INSERT --` and prose.

3. **Dialog residue**: if any line in the window starts with exactly one space followed by `❯ 1. ` or `Do you want to `, the result is `other`. A screen that shows dialog-shaped text without satisfying rule 2 is therefore never treated as a prompt.

4. **prompt**: let P be the last line in the window that is exactly `❯` followed by U+00A0.
   - The next non-blank line after P is a rule (`─` characters, optional inner label, as in rule 2b; the live idle prompt draws a labelled rule above the input).
   - A later line starts with `  -- INSERT --`.
   - No line among the 6 lines above P matches the spinner shape: a glyph from `· ✢ ✳ ✶ ✻ ✽ *`, a space, any text, then `… (`.

5. **other**: everything else.

Byte matching is locale-independent (literal multibyte alternations under `LC_ALL=C`), as in `strip_claude_tasklist`.

**Rationale**:
- **Dialog kinds.**
  - **CAPTURED**: the session JSON reports both dialog kinds alike, and `waiting_matched` returns one bit and misses the Write dialog. Only the screen tells the kinds apart.
  - **CAPTURED**: the Fetch (`cap/02-…fetch.txt`) and Write (`cap/04-write-dialog.txt`) dialogs draw ` Do you want to …?` directly above ` ❯ 1. Yes`.
  - The Write dialog ends with ` Esc to cancel · Tab to amend · …` and a rule.
  - The AskUserQuestion dialog (`cap/07-askuserquestion.txt`) has the selector footer. The question rule wins first, so a "Do you want to…?" question is never approved.
- **Bottom anchoring (critic finding 5).** A real dialog replaces the input box and is the last thing drawn above the task list or roster. Requiring that only dialog-shaped lines follow option 1 rejects a dialog quoted in the transcript above a live prompt. **Roster window (critic finding W3/N8):** a roster of 5 or more rows below a dialog would otherwise push option 1 out of the 12-line window, so the roster is stripped with the task list before the window is taken. Only a trailing block is stripped, because a transcript bullet (`● Fetch(…)`) starts at column 0 and must stay visible. The roster shape is reconstructed, not captured; a mismatch only causes refusal. Rule 3 makes that case `other` rather than `prompt`, so reply never types under a dialog-shaped screen.
- **Wrapping (critic finding 6).** The two-line allowance is reconstructed, not captured. Live check L10 confirms the real wrap indent. A wrap shape outside the rule fails toward refusal.
- **Spinner (critic finding 7).** **CAPTURED** in `cap/03-after-key1.txt`: a working pane shows `✶ Thundering… (17s · ↓ 1.3k tokens · …)` three lines above an empty `❯`+NBSP prompt with `-- INSERT --`. Without the spinner rule that screen would read as `prompt`. Finished-turn lines (`✻ Baked for 15s · done 2:05 PM`) have no `… (`.
- **Empty prompt.** **MEASURED**: the live input line is `❯` plus U+00A0. Submitted history lines use `❯` plus a normal space. "Empty" is therefore a byte-exact match.
- **Failure direction.** A match that fails sends nothing.

**Alternatives considered**:
- Extending `waiting_matched` or the agent table. That changes state detection (out of scope) and still yields one bit.
- `claude agents --json` state, which is identical for both dialog kinds.
- Matching the "tell Claude" marker, which the Write dialog lacks.

## R2. What approve sends

**Decision**: `tmux send-keys -t PANE -l 1`, with no Enter. Only when the kind is `permission` and the fingerprint is unchanged (R4).

**Rationale**:
- **CAPTURED**: a bare `1` approves once and records no always-allow rule. Letters are ignored.
- Rule 2 pins the cursor to option 1, whose text is exactly `Yes`, so an always-allow option can never be what `1` selects (FR-006).

## R3. Reply: when, which text, how it is sent

**Decision**:
- **When**: the kind is `prompt`, both when the entry opens and on the confirming key (R4), judged on an escape-preserving capture (`capture-pane -e`) passed through `strip_prompt_suggestion` (pure helper in `lib.sh`): all escapes removed so the screen equals the plain capture, except that on the input line (marker plus NBSP) text that is entirely dim (SGR 2) is dropped, so the input counts as empty (L8). Any non-dim character there is typed text and refuses. The fingerprint is still compared on the plain text as the lister computes it.
- **Text**: `reply_text_check TEXT` prints one of three values.
  - `empty`: empty or whitespace-only.
  - `refused`:
    - any C0 control (including tab, newline and ESC), DEL, or a U+0080–U+009F character;
    - a first non-space character from `/ ! # ? & @`;
    - an `@` at the start of any word;
    - a last non-space character of `\` or `;`.
  - `ok`: everything else.
- **Sending**: `send-keys -t PANE -l -- TEXT`, then `send-keys -t PANE Enter`. These are two calls with no delay between them.
- **Partial send** (critic finding N6): if the text call succeeds and the Enter call fails, the text may remain in Claude's input. The run stops, sends nothing more and says so in its one outcome line. It does not retry, and it does not send anything to clear the input.

**Rationale**:
- **Enter after text.** **MEASURED** (`ev/d.sh`, `ev/d1-full-capture.txt`, `ev/d2-transcript-count.txt`): 20 of 20 replies were submitted exactly, one transcript entry each, including a 751-character line. This was on an idle pane, so no sleep is needed. A busy pane is untested, and the spinner rule and fingerprint check refuse it anyway.
- **Trailing `;`.** **MEASURED** (`ev/e3.sh`, `ev/e3-semicolon-table.txt`, `ev/e2-sync-semicolon-result.txt`):
  - tmux drops one trailing `;` from a `send-keys` argument (`x;` arrives as `x`, `x ;` as `x `, `x;;` as `x;`);
  - it turns a trailing `\;` into `;`;
  - it leaves a `;` in the middle unchanged.

  Replies ending in `;` are refused. Escaping the trailing `;` as `\;` would deliver it exactly on this evidence. It was rejected because it relies on undocumented argument parsing, while refusal is equally short and cannot go wrong.
- **Command-like text.** A leading `/` followed by text is a Claude slash command and is sent literally; Enter submits it, so a prefix like `/comp` runs Claude's top completion. A bare `/` is refused (Enter would run the first item of the slash menu). A leading `!` switches to bash mode and `@` opens file completion (Enter would pick a completion). A trailing `\` inserts a newline. `#`, `?` and `&` are refused as a precaution. Control characters would arrive as keys.
- **Vim mode.**
  - **CAPTURED**: the owner's editor runs in vim mode and shows `-- INSERT --`. In NORMAL mode, text would be run as vim commands.
  - Only the INSERT marker proves it is safe to type, so panes without vim mode are always refused. That is acceptable for the single owner. L4 records whether a NORMAL marker exists.
  - Sending Esc first was rejected: double Esc can start Claude's rewind.

**Alternatives considered**: `paste-buffer`, which has a buffer side effect and bracketed paste. Escaping characters, which means guessing Claude's parser.

## R4. "The screen the user last saw" (FR-013)

**Decision**:
- **The seen fingerprint.** `list-agents.sh` appends a hidden third field to every row: the `pane_fingerprint` it already computes and writes to `state.tsv` field 2. It is appended after `render_display` by joining on pane_ref, so `render_row`, `render_display` and their tests are untouched. The binds pass `{3}`.
- **Blink-stable fingerprint.** `pane_fingerprint` reads a leading `● ` as two spaces on lines that end in `…` (an in-progress line such as `● Running 1 shell command…`), because Claude blinks that marker while a dialog is pending. Finished `● ` lines and all other text stay raw. The lister and `actions.sh approve` both call it, so they agree. The Claude hook's pin job (spec 004) is outside this repo; a raw `cksum` pin taken while the marker was lit no longer equals the lister's value, which only costs the pin fallback.
- **The comparison.** `actions.sh` captures the pane once (`capture-pane -p`, the lister's flags), classifies that text and fingerprints the same text. It acts only when the fingerprint equals `{3}`.
  - Approve compares at the keypress.
  - Reply compares when the entry opens, before the user types (critic finding 7), and again after the confirming key.
  - fzf is paused while a transform or `execute` runs, and reply does not read the live row at confirmation: Alt+R stores `{1}` and `{3}` in the reply state file, so both reply comparisons use the refresh the user opened the entry from (`data-model.md`, Reply State).
- **Identity of approve and reply** (owner decision B1, 2026-12-07): this fingerprint check is their whole identity proof. It runs at the keypress for approve, and when the entry opens, and again on confirm, for reply. The two actions read no session id and run no `ps`. A session switch changes the screen, so the fingerprint no longer matches and nothing is sent.
- **Kill** has no screen check, as the spec's Assumptions specify. It identifies the session instead (R5).

**Footer churn (critic finding 8), the conservative choice**: the whole visible screen is fingerprinted, as FR-013 states. If Claude's own status or footer lines change while the user types, the reply is refused with "changed since the last refresh" and must be typed again. Examples are `← 3 agents` (other sessions waiting), git counters such as `!1?1`, and `ctx 18%`. This is recorded in the spec's Assumptions.

A narrower fingerprint that excludes everything below the input box was rejected. The lister would have to compute a second fingerprint, and "footer" would need a per-layout definition. That is neither simpler nor clearly safe.

**Rationale**:
- `{3}` belongs to the row on screen at the keypress. Reading `state.tsv` instead would race with a reload.
- **MEASURED**: with `--delimiter '\t' --with-nth 2`, a trailing third field leaves rendering unchanged (35/36/37-character boundary), and `{3}` expands in binds.
- Spec 004 L2 measured a permission dialog's fingerprint stable for 3 s.

## R5. Session identity (kill only)

**Decision (owner decision B1, 2026-12-07)**: only kill identifies the session. Approve and reply do not, and run no `ps` (R4).

- **Pane facts, all verbs.** One call, `tmux display-message -p -t PANE` with a format giving `#{pane_id}`, `#{pane_pid}`, `#{pane_in_mode}`, `#{pane_synchronized}` and `#{pane_current_command}`, tab-separated, command last.
  - An empty `pane_id`, or one different from PANE, means the pane is gone.
  - A command other than `claude` means it is not Claude Code.
  - `pane_pid` is used by kill only.
- **Kill, step 1: the process line.** One call, `ps -o args= -p PID --ppid PID`. procps selects the union. **MEASURED**: the pid and its children are both listed.
  - `claude_attach_id` prints the 8-hex id only when exactly one line is exactly `claude attach <8 lowercase hex>`. There is no path prefix and nothing after the id.
  - `claude_in_agent_view` succeeds when a line is `claude agents`, with or without a path prefix on `claude`, and with or without further arguments. A pane that has navigated to Claude's agent view reads like this, and its title then reads like "N awaiting input · claude agents". Such a pane is refused, never matched, even if the fallback below could find a name.
- **Kill, step 2: spec 005's unambiguous rule**, used only when step 1 gave no id and the pane is not in the agent view. It must pass in full, otherwise kill is refused with one line:
  - the pane title, with any leading status glyph stripped as in spec 005 FR-004, matches exactly one session name with this pane's folder in `claude agents --json --all`;
  - no other pane in the same folder has the same title, glyph stripped.
- **Shared helper.** This is spec 005's logic, not a second design. It lives in `scripts/lib.sh` as `strip_status_glyph` (the sed filter of `claude-resume.sh`) and `session_id_by_name_cwd` (the jq selection of `claude-resume.sh`, which requires exactly one match and an 8-hex id). `scripts/claude-resume.sh` is changed to source `lib.sh` and call them, with its behaviour unchanged. Its 21 existing `claude-restore-*` cases are the guard and are not edited. The pane list needed for the second condition comes from one extra `tmux list-panes -a -F` call (folder and title, sanitised), made by `actions.sh` only on this path.
- **Re-check.** Kill resolves the id before the question and again just before `claude stop`, and requires the same id from the same method (FR-012, FR-022).
- **Refusal.** Any other shape is refused with one line saying the session cannot be identified.

**Rationale (critic finding 2), MEASURED in `ev/a.sh`**:
- `ev/a1-ps-before.txt`: a pane running `claude attach 577cccab` has that exact command line.
- `ev/a2-after-left.txt` and `ev/a4-ps-after-B.txt`: after Left to the agent view, the same process's command line becomes `/home/rabeta/.local/bin/claude agents`. It stays so after opening another session B (`ev/a3-after-dispatch.txt`, `ev/a4-opened-B.txt`), while the pane shows B.
- `ev/a5-proc-inspect.txt`: the process environment's `CLAUDE_AGENTS_SELECT` still holds the initial id 577cccab, so it is never trusted.
- The pane title was observed not to be unique, which is why the fallback needs both conditions.
- The exact form is the only one seen while the client shows the session it was started on. `claude-resume.sh` execs exactly `claude attach <id>`, so restored panes qualify.

**Residual assumption**: whenever the attach client leaves the session it was started on, Claude rewrites the client's command line, as observed in 2.1.337 for navigation through the agent view. A path that switches sessions without that rewrite would defeat the kill check. **L11** re-runs the `ev/a.sh` probe after every Claude Code upgrade, through `tmux run-shell`.

**Alternatives considered**:
- Requiring the id for approve and reply as well. Rejected by the owner: the whole-screen check already proves the target, and it needs no `ps`.
- A second title matcher written for the action path. Rejected: it would duplicate spec 005.
- `CLAUDE_AGENTS_SELECT`, which is stale.
- `claude agents --json`, which has no pane mapping.
- `/proc/*/children`, which depends on a kernel option.

**Note**: this supersedes 001 R2 ("no process inspection") for the kill path only.

## R6. Panes where sent keys would go astray

**Decision**: refuse every action when `pane_in_mode` is not `0` or `pane_synchronized` is not empty or `0`. Both values come from the same call as the other pane facts (R5). The check is uniform for all three verbs, which is simpler. Kill sends no keys, but refusing it there is harmless.

**Rationale**:
- **Copy mode.** **MEASURED** (`ev/e.sh`, `ev/e1-copymode-result.txt`, `ev/e1-cat.txt`). With `mode-keys vi` and the pane in copy mode:
  - `send-keys -l 1` was taken as a copy-mode count;
  - `hello q world` ran as copy-mode commands: `q` left the mode and the rest failed with "not in a mode";
  - the program in the pane never received the text.
- **Synchronized panes.** **MEASURED** (`ev/e2.sh`, `ev/p0.txt`, `ev/p1.txt`, `ev/p2.txt`): with `synchronize-panes on`, `send-keys` aimed at one pane reached all three panes.

## R7. Kill

**Decision**:
1. Check that `claude` is on PATH; otherwise "the claude command was not found".
2. Resolve the session id (R5): the attach line, else spec 005's unambiguous rule. Then look the session up: `timeout 10 claude agents --json --all`, then `jq` selects the entry whose `id` equals that id and prints its `name`, or `(unnamed session)` when the name is empty. No entry means refused (not in Claude's session list). A missing `jq` gives one line. The confirmation therefore always shows the session's readable name and the project.
3. Print one question in the popup:

   `Stop Claude session "<name>" in <project>? Every pane showing it stops too. [y/N] `

   The name is passed through `_tmuxai_sanitize_field`, the project is the row's project label (R11), and the answer is read with `read -r`. Only `y` or `yes`, case-insensitive with surrounding spaces ignored, counts as yes. Parsing is inline in `actions.sh`, not a library function.
4. Re-check the pane facts and resolve the id again by the same method. It must equal the first.
5. Print `stopping…`.
6. Run `timeout 10 claude stop ID`, output discarded. A non-zero exit gives "failed: could not stop …".

**Rationale**:
- **Verified (old L2 closed).** **MEASURED** (`ev/c1-stop-out.txt`, `ev/c2-after-stop.txt`, `ev/c3-reattach.txt`):
  - `claude stop` printed `stopped <id>` with exit 0;
  - the attached pane showed `Session <id> has exited — run \`claude attach <id>\` to resume it.` and then its shell prompt;
  - the session is listed as done with `--all`;
  - `claude attach <id>` reopened it with its conversation.

  FR-009 and SC-008 hold.
- **Several panes.** Stopping acts on the session, so every pane attached to the same session shows it exiting. The confirmation and README say so (FR-009 and FR-014 as amended).

## R8. Restart: deferred

**Live result (gate L1 FAILED)**, **MEASURED** in `ev/b1-before-respawn.txt`, `ev/b2-respawn-out.txt`, `ev/b3-during-1..6.txt`, `ev/b4-after-respawn-list.txt` and `ev/b5-reattached-after-respawn.txt`:
- `claude respawn <id>` printed `restarted <id>` with exit 0, and the session came back (listed, idle).
- The pane's attach client exited to the shell within 1 s with `Session <id> has exited — run \`claude attach <id>\` to resume it.`
- A manual `claude attach <id>` reopened the conversation and accepted a new turn.

**Owner decision**: restart is deferred. US4, FR-010, FR-011 and `alt-s` are removed from this slice.

Options for a follow-up feature:
- respawn, then re-attach the pane. Typing into the shell is unsafe because the shell's state is unknown. `respawn-pane -k` running `claude attach <id>` costs the pane's shell.
- stop plus a fresh attach, with the same trade-off.

## R9. Keys

**Decision**: `alt-r` reply, `alt-a` approve, `alt-x` kill. Bound inside fzf only.

**Rationale**:
- Printable keys type into the filter.
- fzf's default alt bindings are alt-b, alt-f, alt-d, alt-bs, alt-/ and the alt-arrows.
- **MEASURED**: the owner's tmux root table binds `M-h/j/k/l` and `C-h/j/k/l`, so `alt-k` would never reach fzf.
- alt-r, alt-a and alt-x are bound in neither layer.
- L6 confirms they reach fzf in the owner's terminal.

## R10. Collecting the reply line and the yes/no answer

**Decision**:
- **Reply** no longer uses `execute`. Alt+R runs `transform(reply-mode.sh start {1} {3} <client>)`, which turns fzf's query line into the reply entry: `disable-search+clear-query+change-prompt:❯ `. The list and preview stay visible and typing does not filter. Enter, Esc, Ctrl-C, Ctrl-Q, Ctrl-D and double-click share one transform, `reply-mode.sh key <client>`. It reads `$FZF_KEY`, `$FZF_QUERY` and `$FZF_PROMPT` from fzf's environment, so no `{q}` appears in any bind and the typed text never goes through fzf's shell quoting.
  - In reply mode, Enter pipes the query to `actions.sh reply` on stdin (a here-string) and restores the saved filter.
  - Esc and Ctrl-C restore the filter silently; the popup stays open. An empty or whitespace-only Enter does the same, without calling `actions.sh`.
  - Ctrl-Q closes the popup silently.
  - Ctrl-D is `delete-char` in reply mode, so it never closes the popup. Double-click does nothing.
- **Kill** still binds `execute(...)`. fzf hands the popup's terminal to `actions.sh`, then redraws the same list with the same row. Its question is read with plain `read -r` under an INT trap.
  - Enter confirms; an empty line cancels.
  - Ctrl-C, or Ctrl-D on an empty line, cancels.
  - Plain `read` is safe: without readline, the escape sequence of an arrow key is read as text and is refused by the answer check.
- **Approve** binds `execute-silent(...)`.
- **No size check.** popup.sh already refuses to open below 80×15 (spec 001). One prompt line fits at that size, and plain `read` works at any width if the user later shrinks the non-modal popup with the mouse. This also covers the spec's small-terminal edge case.

**Rationale**:
- **MEASURED** on a throwaway server: Ctrl-C in an `execute` child with an INT trap ends only the child, and fzf stays open. This is why kill's question survives Ctrl-C.
- L7 repeats the Ctrl-C check inside the real `--tmux` popup.
- fzf is paused while a transform or `execute` runs, so the row cannot move under the user during a key. Reply also takes `{1}` and `{3}` from the state file written at Alt+R.
- **Why the query line.** The first design ran reply as `execute` with a `read`. fzf gave its screen to the command, so the popup showed a blank screen while the reply was typed. A transform keeps fzf drawn and uses its own query line as the input.
- **Probes** (fzf 0.74.2, tmux 3.7b, throwaway `tmux -L` servers only, each killed afterwards; scratch files outside the repository):

  | # | Question | Result |
  |---|---|---|
  | P1 | Are `FZF_KEY`, `FZF_QUERY`, `FZF_PROMPT` and `FZF_INPUT_STATE` exported to transform children? | Yes, in plain fzf and inside `fzf --tmux`. `$TMUXAI_STATE_DIR` set before fzf reaches the child under `--tmux`. `FZF_QUERY` keeps leading and trailing spaces. `FZF_INPUT_STATE` is `enabled`, or `disabled` after `disable-search`. |
  | P2 | Names of `FZF_KEY` | `enter`, `esc`, `ctrl-c`, `ctrl-q`, `ctrl-d`, `alt-r`, `double-click`. |
  | P3 | One comma-separated bind for the six leave keys | Accepted, and fires for each key. |
  | P4 | Ctrl-C and Ctrl-D inside `--tmux` | Ctrl-C arrives as key `ctrl-c`, with no signal. `delete-char/eof` on an empty normal query exits 130, as the default does. `delete-char` in reply mode does not exit. |
  | P5 | `accept` and `abort` printed by a transform | `accept` prints the current row and exits 0; `abort` exits 130. Same as the default keys, so popup.sh's exit handling is unchanged. |
  | P6 | Leave-action order under `--track` with `every(1):reload-sync` | The cursor stayed on the same row after leave and after the next reload, for every order tried. The actions of one transform are applied before the next search, so the order does not matter here; v2 still puts `clear-query` first. |
  | P7 | Empty `change-query:` as the last action | Sets an empty query, no error. The leave action therefore always emits `change-query:`. |
  | P8 | `change-query:` with ` a)b+c,:x ` | Restored verbatim, including the leading and trailing space. |
  | P9 | Can the query hold a newline? | No. A pasted LF arrives as the Enter key: the first line reaches the Enter transform as `FZF_QUERY`, and the rest is typed afterwards. A pasted Tab acts as the Tab key. `paste-buffer` without `-S` shows control characters as `^X` text. `FZF_QUERY` never held LF, TAB or a raw control byte. |

**Alternatives considered**:
- An fzf query-mode state machine: first rejected as more moving parts, then adopted when `execute` showed a blank popup. Its mode lives in `$TMUXAI_STATE_DIR/reply` and is checked on every key against fzf's prompt (`scripts/reply-mode.sh`).
- tmux `command-prompt` or `confirm-before`: they draw outside the popup and carry an injection risk.

## R11. Outcome line and naming

**Decision**: every run ends with exactly one `tmux display-message -c CLIENT -l -d 4000 'tmuxai: …'`.

- Lines name the project: the same label the row shows, from `_tmuxai_project_branch_into` on `#{pane_current_path}` (read in its own call and sanitised as the lister does). When no label is known, the line says "that pane".
- Lines never name `%N`.
- Kill lines also carry the session's sanitised name and the id needed to resume.

**Rationale**:
- The constitution requires tmux's own messaging, and the owner decided this line goes to the invoking client's message line (FR-016 and SC-002 as amended).
- `-l` prevents format expansion of the project or session name.
- **MEASURED**: status is on, at the top, so the line is visible beside the 90% popup.
- 4 s gives time to read a reason.
- L5 confirms the line is visible while the popup is open and fzf keeps refreshing. If tmux pauses updates during the message, add `-C`.

**Alternatives considered**:
- fzf `--footer`: **MEASURED**, drawn in the 25% list column and truncated.
- The preview label: hidden when the preview is off.

## R12. Legend

**Decision**: a two-line `--header`, `M-r reply  M-a approve` and `M-x kill`, coloured by the existing `header` role.

**Rationale**: 22 characters fit from about 105-column clients. At the 80×15 floor, two header lines still leave 5 list rows (001 SC-003).

## R13. Guard against a selection moved without a keypress

**Decision (owner decision W2, 2026-12-07, revised after live check L9, 2026-12-08)**:
- **`FZF_ACTION` is not usable.** Measured on fzf 0.74.2: a reload-caused `focus` reports the stale last user action (`down`), never `reload-sync`; a reorder that keeps the same pane focused also fires `focus` with that stale value.
- **Chosen-row guard.** The earlier timestamp guard failed live (T041): when the focused row vanishes and another takes its index, fzf fires no `focus`, so the keys stayed armed. The guard now compares rows instead of events:
  - `scripts/focus-guard.sh` records one pane id in the per-popup `$TMUXAI_STATE_DIR` (`mark` always; `focus` records when empty, keeps the record when equal, overwrites it with `-` when different; `first` records only when empty but is no longer called by `popup.sh`) and `check REF` succeeds only when exactly REF is recorded; it fails closed and prints nothing. `-` never matches a pane id, and a `focus` event can only overwrite the record, never restore it, so only a recording key re-arms the action keys.
  - tab, btab, ctrl-g, up, down, ctrl-j, ctrl-k, ctrl-n, ctrl-p, page-up and page-down chain `execute-silent(focus-guard.sh mark {1})` after their movement (fzf expands `{1}` when the chained action runs, so it sees the row after the move; probed on fzf 0.74.2). `focus` calls `focus {1}`. `alt-a` runs only when `check {1}` succeeds.
- **The refresh chain is unchanged.** The `every(1)` bind keeps its existing `reload-sync(…list-agents.sh…)` and gains no `rebind`.

**Effect**: when a reload puts another row under the cursor (for example the tracked pane vanished), `alt-a` does nothing until the user moves the cursor with a marking key. A reload or reorder that keeps the same focused `pane_ref` changes nothing. A key pressed while the check fails starts no action, so no outcome line appears.

**Accepted limit (owner approval, 2026-12-08)**: a mouse click, or typing a filter, that lands the cursor on another row also turns the action keys off, until the user moves with a recording key. This is fail-closed. It narrows FR-023's sentence that a user move must not disable the keys; FR-023 itself is not rewritten.

**Rationale**:
- `rebind` of a key that is not unbound is a no-op.
- The guard is a small standalone shell script that does not source `lib.sh`; it runs on every key press.
- **Why no timer rebind.** The owner chose the stricter rule: an automatic move leaves the user looking at a different row than the one they chose, so keys stay off until the user confirms the new position by moving the cursor.

**Measured in L9 (2026-12-08, fzf 0.74.2)**: see tasks.md notes. Still unverified: default fzf movement keys not rebound by popup.sh (they must be wrapped with the mark too), and the real `--tmux` popup.

**Live check L9**:
- confirm the action name reported in a reload-caused focus event;
- confirm the keys stay disabled until the user moves the cursor, and that user moves enable them at once;
- **reorder step**: let another agent's state change reorder the rows while the selected pane stays focused. Record whether `focus` fires.
  - **Expected**: the selected row keeps the cursor and the keys stay enabled. A reorder that does not change the focused `pane_ref` is not a move.
  - **Result**: `focus` does fire on such a reorder, with a stale `FZF_ACTION`; the `ref` comparison above is therefore mandatory, and `ref` is the per-popup state file that this feature adds.


## R14. Testing approach

**Decision**:
- **Pure cases** use fixtures.
  - **Live copies**:
    - `cap/02-permission-dialog-fetch.txt` becomes `claude-permission-dialog-fetch.txt`;
    - `cap/04-write-dialog.txt` becomes `claude-permission-dialog-write.txt`;
    - `cap/07-askuserquestion.txt` becomes `claude-question-dialog.txt`;
    - `cap/03-after-key1.txt` becomes `claude-working-prompt.txt`;
    - `ev/c3-reattach.txt` becomes `claude-idle-prompt-agents-footer.txt`.
  - **Reconstructions**, each saying so in a header comment inside its case:
    - narrow-pane wraps, two and three lines;
    - a dialog with the prompt block below it;
    - a dialog followed by a task list, built inline in the case;
    - a permission dialog and a question dialog each followed by 5 or more roster rows (so that, without the roster strip, option 1 or the selector footer would fall outside the 12-line window).
  - The agent-view captures are not copied, because they list unrelated sessions.
- **Sandbox cases** run `actions.sh` with stub `tmux`, `ps` and `claude` in a `mktemp -d` on PATH, using one new helper, `tests/fixtures/actions-sandbox.sh`.
  - The stubs serve per-call facts, captures, pane lists and process lines, and can change after the first call. The `ps` stub records its calls, so cases can assert that approve and reply never call it.
  - The `send-keys` stub can be told to fail on a given call, for the partial-send case.
  - They record argv. Real `jq` is used.
  - Cases assert the exact sends, the absence of sends, and the single outcome line.
- **The round-trip case** (critic finding N4) feeds one stub capture to the real `list-agents.sh` and to `actions.sh approve`, passing the lister's field 3 as the fingerprint, and expects one send. It proves that the lister and the action fingerprint a capture the same way.
- **The lister case** reuses the existing `claude-hook-reader-helpers.sh` fake tmux, unmodified.
- **Manual checks** cover live behaviour and are reported as such.

**Rationale**: the safety claims (SC-003, SC-004, SC-006) are about what is *not* sent. Recording stubs prove them on every branch.

## Live checks

| Id | Check | Status / result | Evidence | Blocks |
|---|---|---|---|---|
| L1 | Attach client survives `claude respawn` | **CLOSED, FAILED**: the client exits within 1 s; restart deferred (R8) | `ev/b1…b5` | (restart removed) |
| L2 | Pane after `claude stop` | **CLOSED, PASSED**: exit message, then shell; resumable | `ev/c1…c3` | — |
| L-id | Attach command line after navigation | **CLOSED**: rewritten to `claude agents`; `CLAUDE_AGENTS_SELECT` stale (R5) | `ev/a1…a5` | — |
| L-cm | Keys in copy mode | **CLOSED**: misinterpreted, so refuse (R6) | `ev/e1-*` | — |
| L-sync | Keys with synchronized panes | **CLOSED**: reach all panes, so refuse (R6) | `ev/e2-*`, `ev/p0..p2` | — |
| L-semi | Trailing `;` in `send-keys` | **CLOSED**: altered, so refuse (R3) | `ev/e3-*`, `ev/s.txt` | — |
| L-enter | Text then Enter, no delay | **CLOSED, PASSED** 20/20, idle pane; busy pane untested (refused anyway) | `ev/d1`, `ev/d2` | — |
| L3 | Live Bash permission dialog matches R1 rule 2; fingerprint stable for 2 s | OPEN (the `cap/06` attempt raised no dialog) | — | Approve's Bash coverage |
| L4 | Vim NORMAL mode shows a marker | OPEN | — | none |
| L5 | Outcome line visible while the popup is open; refresh and keys continue | OPEN | — | every story |
| L6 | alt-r, alt-a and alt-x reach fzf in the owner's terminal | OPEN | — | every story |
| L7 | Ctrl-C cancels reply and kill prompts inside the real `--tmux` popup | OPEN | — | US1, US3 |
| L8 | Prompt suggestions drawn in an empty input | **CLOSED, 2026-12-08, owner: treat dim as empty**: suggestions do appear (3 of 5 question turns: 2, 4, 8; none after the other 5), plain capture cannot tell them from typed text, `capture-pane -e` wraps them in SGR 2 (dim); typing over one replaces it (Enter alone not tested). Reply strips dim-only input text (R3) | live run v2.1.339, ten turns | **US1** |
| L9 | Moved-selection guard (R13): reload-caused focus name; keys stay off until the user moves; reorder step with the selected pane staying focused (record whether `focus` fires) | OPEN | — | every story |
| L10 | Real wrap shape of a permission question in a ~50-column pane, and the real roster lines below a dialog with 5 or more subagents | OPEN; a mismatch only causes refusal | — | none; replace the reconstructed fixtures |
| L11 | Re-run the `ev/a.sh` probe after each Claude Code upgrade | RECURRING | `ev/a.sh` | kill after an upgrade |

