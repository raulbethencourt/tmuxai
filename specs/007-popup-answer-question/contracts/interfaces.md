# Interface Contracts: Answer Claude Questions from the Popup

Deltas against `specs/006-popup-agent-actions/contracts/interfaces.md`. Anything not mentioned stays as it was.

## 1. The popup (`scripts/popup.sh`), changed

- **Bind.** One more action bind, the same shape as `alt-r`:

  | Key | fzf action | Command |
  |---|---|---|
  | `alt-q` | `execute` | `focus-guard.sh check {1} && actions.sh answer {1} {3} <client>` |

  The script paths and `<client>` go through `shell_quote`, and fzf quotes `{1}` and `{3}`, as for the 006 binds. The guard prefix is the form popup.sh gives `alt-r`, `alt-a` and `alt-x` today, `${guard_q} check {1} && `, and the source case (plan case 27) pins that form. If 006's focus-guard fix changes the form for the other binds, answer and its case follow.
- **Legend.** The header gains `M-q answer` after `M-a approve`: `M-r reply  M-a approve  M-q answer  M-x kill  M-? hide this`. Hidden at start, toggled by `alt-?`, as before.
- **Unchanged**: every other bind, the refresh chain, the row shape, `--track --id-nth 1`, the preview and the jump on Enter.

## 2. The action script (`scripts/actions.sh`), changed

**Invocation**: `actions.sh answer PANE_REF SEEN_FINGERPRINT CLIENT`. The verb list becomes `reply | approve | kill | answer`. Unknown verbs are still refused.

**Input**: at most one line from the popup terminal, the option number. EOF or Ctrl-C counts as cancel.

**Terminal text**: the sanitised question, a blank line, one `  N. label` line per real option, then `Pick an option for <project>, 1-N (empty cancels): `. Nothing is printed when the keypress checks refuse.

**Output**: exactly one outcome line, the 006 rules (nothing on stderr, exit status 0).

**Order of checks**: data-model.md "Run flow". No key is sent before every check of the second pass has succeeded (FR-008, FR-009).

**Write, the only one this verb makes**: `tmux send-keys -t PANE -l N`, with N one digit from 1 to the option count of the confirm-time read, in which the pane's cursor sat on an option row. No Enter, no other key. The confirm-time capture and this write are two tmux commands with no atomic link; a change between them is an accepted risk (research R5). Nothing else runs between the end of the confirm-time check and this write.

**Success line**: `sent option N "<label>" to <project>` (research R7).

**Reuse**: `common_checks`, `read_answer`, `outcome` and `pane_fingerprint` are called unchanged. `approve`, `reply` and `kill_session` are not touched.

## 3. Pure function (`scripts/lib.sh`), new

Same contract as 001 section 5: text in, text out, no tmux call, no side effect at source time.

| Function | Input | Output |
|---|---|---|
| `claude_question_options` | plain pane text on stdin | line 1: `single`, `tabs`, `multi`, `unreadable` or `none`. For `single` only: line 2 the question text, then one `N<TAB>label` line per real option, in screen order (research R3). `single` requires the cursor on an option row; focus on the free-text row (as gate L8 records it) and a `❯ ` focus marker on a subagent roster row are `unreadable`. |

Matching is locale-independent (`LC_ALL=C`, literal multibyte strings), and every line pattern is a whole-line match. The function calls `strip_claude_tasklist` first. `claude_screen_kind` is not changed (FR-014); `actions.sh answer` reads only its `permission` result (research R4).

## 4. tmux commands issued (additions to 006 section 5)

- **Sending keys**: one more form, `send-keys -t PANE -l N` (one digit), only from `actions.sh answer`. This extends 006 FR-018 to a fourth action, Claude Code panes only (FR-014).
- No new read form: `capture-pane -p` and the `display-message -p` pane facts are the ones approve already uses.

## 5. Unchanged

`tmuxai.tmux`, `uninstall.tmux`, the options table, the cache file, `scripts/list-agents.sh`, `scripts/preview.sh`, `scripts/focus-guard.sh` and `tests/fixtures/actions-sandbox.sh`. No tmux binding, option, hook or file is added (FR-015).
