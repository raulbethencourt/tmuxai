# Interface Contracts: Popup Actions for Agents

Deltas against `specs/001-agent-status-popup/contracts/interfaces.md` and later features. Anything not mentioned stays as it was.

## 1. The lister (`scripts/list-agents.sh`), changed

- **Row shape.** Each output row is `pane_ref TAB display TAB fingerprint`.
- **Field 3.** It is the fingerprint the lister already computed for that pane this tick, and the same value it writes to `state.tsv` field 2.
  - It is added in `list-agents.sh` after `render_display`, by joining each output line on its first field against the fingerprints recorded in the per-pane loop.
  - `render_row`, `order_rows` and `render_display` and their tests are not changed.
- **Everything else is unchanged:** row order, display text, the cache format, the `#counts` line, and the rule that the lister reads no process table and sends nothing.
- An empty inventory still prints nothing.

## 2. The popup (`scripts/popup.sh`), changed

Additions to the fzf invocation:

- **Legend.** A `--header` with two lines: `M-r reply  M-a approve` and `M-x kill`.
- **Action binds.** The script path and `<client>` are passed through `shell_quote`. fzf quotes `{1}` and `{3}` itself.

  | Key | fzf action | Command |
  |---|---|---|
  | `alt-r` | `transform` | `reply-mode.sh start {1} {3} <client>` |
  | `enter, esc, ctrl-c, ctrl-q, ctrl-d, double-click` | `transform` | `reply-mode.sh key <client>` |
  | `alt-a` | `execute-silent` | `actions.sh approve {1} {3} <client>` |
  | `alt-x` | `execute` | `actions.sh kill {1} {3} <client>` |

- **Focus guard.** `scripts/focus-guard.sh` has four modes over the state dir `$TMUXAI_STATE_DIR` (one `mktemp -d` per popup, exported by `popup.sh`, removed by the exit trap): `mark REF` records REF as the chosen row, `focus REF` is the fzf focus event (records REF when nothing is recorded, keeps the record when it equals REF, overwrites it with `-` when it differs), `first REF` records it only when nothing is recorded (still in the script, no longer called by `popup.sh`), `check REF` succeeds only when exactly REF is recorded. REF must be a pane id (`%` and digits); anything else is never recorded. `check` fails closed (non-zero) on an unset or empty variable, a missing directory, nothing recorded, or a different ref. No mode prints anything (research R13).
  - **Binds.** tab, btab, ctrl-g, up, down, ctrl-j, ctrl-k, ctrl-n, ctrl-p, page-up and page-down each chain `execute-silent(focus-guard.sh mark {1})` after their movement action, so the row they land on is recorded. `focus` runs `focus-guard.sh focus {1}`: at open it records the initial row, and a reload-caused move to another row overwrites the record with `-`, so the action keys stay off until the user moves the cursor with a recording key. A mouse click or filter that lands on another row does the same (accepted limit, 2026-12-08; see research R13). `alt-a` runs `actions.sh` only when `focus-guard.sh check {1}` succeeds, otherwise it does nothing, silently. A row that vanishes and is replaced at the same index fires no `focus`, but it changes `{1}`, so `check` fails until the user moves.
  - **Quoting.** The guard script path goes through `shell_quote`; `{1}` is expanded by fzf.
- **Legend.** The header (reply, approve, kill, and the `alt-?` toggle) is hidden at start (`start:hide-header`) and toggled by `alt-?:toggle-header`.
- **Refresh chain unchanged.** The existing `every(1)` bind is not modified: it gains no `rebind`.

Rules:
- The action binds never end fzf. The popup stays open (FR-015).
- Unchanged:
  - the keys tab, btab, ctrl-g, f2, ctrl-/, and, outside reply mode (section "Reply mode" below), enter (jump) and esc, ctrl-c and ctrl-q (dismiss);
  - `--track --id-nth 1`, `--with-nth 2`, the preview `{1}` and the confirmed selection's `cut -f1`.

## 3. The action script (`scripts/actions.sh`), new

**Invocation**: `actions.sh VERB PANE_REF SEEN_FINGERPRINT CLIENT`. VERB is `reply`, `reply-check`, `approve` or `kill`. `reply-check` runs the open-time screen checks of the reply entry: it prints the project label on stdout and shows no line on success.

**Input**:
- Reply reads one line from stdin, written by `reply-mode.sh` from fzf's query; kill reads at most one line from the popup terminal. EOF counts as cancel. Ctrl-C counts as cancel for kill; in reply mode `reply-mode.sh` closes the input before `actions.sh` runs.
- Approve reads nothing.

**Output**:
- **Outcome line.** Exactly one per run, from the data-model catalogue, delivered as `tmux display-message -c CLIENT -l -d 4000 LINE`. The exception is a successful `reply-check`, which prints the project label on stdout and shows no line; its refusals still show exactly one.
- **Terminal text.** Kill's `y/N` question and `stopping…` go to the terminal. Reply shows no terminal prompt: `reply-mode.sh` discards its stdout, and the reply text arrives on stdin.
- **stderr.** Nothing reaches it. Tool errors are discarded in favour of the outcome line.
- **Exit status.** Always 0.

**Order of checks**: as in data-model.md "Run flows". No key is sent and no CLI is called with side effects before every check for that verb has passed (FR-012, FR-013, FR-014, FR-021, FR-022).

**Session identity is kill only** (FR-022). Approve and reply make no `ps` call and read no session id; their identity proof is the whole-screen fingerprint check (FR-013). Kill resolves the id from the process line `claude attach <8hex>`, else by spec 005's unambiguous rule through the shared helpers in section 4, and refuses a `claude agents` process line.

**Writes, the only ones this feature makes**:
- approve: `send-keys -t PANE -l 1`.
- reply: `send-keys -t PANE -l -- TEXT`, then `send-keys -t PANE Enter`. If the second call fails after the first succeeded, the run ends with the "Enter not sent" line (data-model catalogue), which says the text may remain in the input, and sends nothing more.
- kill: `timeout 10 claude stop ID`.

Every target is the pane's own `%N`, and every value is a separate argument, never assembled into a shell string.

## 4. Pure functions (`scripts/lib.sh`), new

Same contract as 001 section 5: text in, text out, no tmux call and no side effect at source time.

| Function | Input | Output |
|---|---|---|
| `claude_screen_kind` | pane text on stdin | `permission`, `question`, `prompt` or `other` (research R1) |
| `claude_attach_id` | process command lines on stdin | the 8-hex id when exactly one line is exactly `claude attach <8 lowercase hex>`; otherwise nothing |
| `reply_text_check TEXT` | argument | `ok`, `empty` or `refused` (research R3) |
| `claude_in_agent_view` | process command lines on stdin | exit status 0 when a line is `claude agents` (any path prefix, any further arguments); otherwise 1. Prints nothing. |
| `strip_status_glyph` | titles on stdin | the same titles without a leading status glyph (one non-ASCII UTF-8 character and a space), locale-independent. Moved from `claude-resume.sh`. |
| `session_id_by_name_cwd NAME CWD` | `claude agents --json --all` output on stdin | the 8-hex id when exactly one session has that name and cwd; otherwise nothing. Moved from `claude-resume.sh`. |

**Shared helper (spec 005 reuse).** `strip_status_glyph` and `session_id_by_name_cwd` are the only copies of spec 005's matching logic. `scripts/claude-resume.sh` sources `lib.sh` and calls them, and `actions.sh kill` calls the same functions. Behaviour of `claude-resume.sh` is unchanged and its existing `claude-restore-*` cases are not edited.

Matching is locale-independent (`LC_ALL=C`, literal multibyte alternations). The prompt marker is the bytes of `❯` followed by U+00A0.

## 5. tmux commands issued (additions to 001 section 7)

- **Sending keys** to one pane, only from `actions.sh`, only in the two forms in section 3. This supersedes 001 FR-015 and FR-016 for Claude Code panes and these three actions only (spec FR-018).
- **Capturing** one screenful of one pane (`capture-pane -p`, no `-S`/`-E`/`-e`), identical to the lister's capture.
- **Displaying a message**, read-only with `-p`, to read a pane's id, pid, in-mode flag, synchronized flag and command (one call), and its current path (one call). Kill's fallback also lists every pane's folder and title (`list-panes -a`, one call).
- **Displaying a message** to a client with `-l`, for the outcome line.

## 6. External commands (additions on the popup path)

- `ps -o args= -p PID --ppid PID` (procps-ng), read-only, kill only.
- `timeout` around each `claude` call.
- `claude agents --json --all`, read-only, and `jq` to select the entry by id.
- `claude stop ID`.

A missing `claude` or `jq` gives one line.

## 7. Unchanged

`tmuxai.tmux`, `uninstall.tmux`, the options table, the cache file and `scripts/preview.sh`. No tmux binding, option, hook or file is added (FR-020, SC-009).


## Reply mode (`scripts/reply-mode.sh`)

Alt+R runs `start`: guard check, `actions.sh reply-check`, then the state file `$TMUXAI_STATE_DIR/reply` (pane, fingerprint, reply prompt, saved query; written via tmp + mv) and the actions `disable-search+clear-query+change-prompt:❯ `. The six leave keys run `key`, which decides the mode: state file present and `$FZF_PROMPT` equal to the stored prompt is reply; no state file and `$FZF_INPUT_STATE` enabled is normal (fzf's default action for the key); anything else is lost.

- Reply mode: Enter removes the state file (if that fails, one cancel line and restore). An empty or whitespace-only query restores prompt, search and saved query with no message and does not call `actions.sh`. Otherwise Enter sends the query through `actions.sh reply` to the locked pane, then restores. Esc and Ctrl-C restore silently. Ctrl-Q removes the state file and aborts silently. Ctrl-D is `delete-char`. Double-click is ignored.
- Lost mode: state file removed, one cancel line, nothing sent, prompt and search reset (Ctrl-Q aborts).
- One line per action: reply-check's refusal, or the line of `reply` at Enter, or the cancel line (lost or inconsistent reply state, or a state file that cannot be written). Silent cancels (Esc, Ctrl-C, Ctrl-Q, empty Enter in reply mode) show no line.
