# Data Model: Popup Actions for Agents

Nothing here is persisted. Every value below lives inside one fzf row or one run of `scripts/actions.sh`.

## Agent Row (extended)

| Field | Content | Change |
|---|---|---|
| 1 | pane reference, `%N` | unchanged; fzf tracks the cursor by it |
| 2 | rendered display text | unchanged; the only field shown (`--with-nth 2`) |
| 3 | screen fingerprint: digits, this tick's `pane_fingerprint` | NEW, hidden. Appended after `render_display` by joining on field 1. Equal to `state.tsv` field 2 for the same tick. |

Validation: `render_display` never emits a tab inside field 2, so field 3 is always the third field.

## Action Target

| Attribute | Source | Rule |
|---|---|---|
| verb | bind | `reply`, `approve` or `kill`; anything else gives one refusal line |
| pane | fzf `{1}` | must match `^%[0-9]+$`, otherwise gone |
| seen fingerprint | fzf `{3}` | digits; anything else never matches |
| client | invoking client recorded by `popup.sh` | the outcome line goes here |
| pane facts | one `display-message -p` for id, pid, in_mode, synchronized and command | gone: empty id or an id different from pane. Refused when the command is not `claude`, in_mode ≠ 0, or synchronized is set. |
| project | `_tmuxai_project_branch_into` on the pane's current path | used in prompts and lines; "that pane" when empty |
| session id (kill only) | `claude_attach_id` over `ps -o args= -p PID --ppid PID`; else spec 005's unambiguous rule on the pane title (glyph stripped), the folder and `claude agents --json --all` | 8 lowercase hex characters, or empty, which means refused. A `claude agents` process line is refused, never matched. |
| pane title and same-folder panes (kill fallback only) | one `list-panes -a` call: folder and title per pane, sanitised | the title must be unique in its folder |
| session name (kill only) | `claude agents --json --all` and `jq`, by id | sanitised; `(unnamed session)` when the name is empty; absent from the list means refused |

**Identity.** For approve and reply it is the pane plus the whole-screen fingerprint: at the keypress for approve, and when the entry opens and on confirm for reply. They read no session id. For kill it is the pane plus the session id, resolved before the question and again just before acting, by the same method, and required to be equal.

## Screen Kind

Output of `claude_screen_kind` over one capture (research R1):

| Value | Meaning | Allows |
|---|---|---|
| `permission` | bottom-anchored tool-permission dialog with the cursor on option 1, which reads exactly `Yes` | approve |
| `question` | AskUserQuestion selector, single or tabbed | nothing |
| `prompt` | empty `❯`+NBSP input, vim INSERT, no spinner above, no dialog residue | reply |
| `other` | anything else, including working screens and unknown layouts | nothing |

## Reply Text Verdict

Output of `reply_text_check TEXT`: `ok`, `empty` or `refused` (research R3). Only `ok` is sent.

## Confirmation Answer

Read inline in `actions.sh`. `y` or `yes`, in any case with surrounding spaces ignored, is yes. Everything else, including EOF, is no. The default is no.

## Action Outcome

Exactly one line per run, prefixed `tmuxai: `, sent with `display-message -c CLIENT -l -d 4000`. `<project>` is the project label or "that pane". `<name>` is the sanitised session name. Reply text is never echoed.

| Outcome | Line (after the prefix) |
|---|---|
| reply submitted | `reply submitted to <project>` |
| reply empty | `nothing sent (empty reply)` |
| reply cancelled | `reply cancelled, nothing sent` |
| approved | `approved once in <project>` |
| stopped | `stopped "<name>" in <project>; resume with: claude attach <id>` |
| kill cancelled | `kill cancelled, nothing stopped` |
| refused: gone | `refused: that pane is gone` |
| refused: not Claude | `refused: <project> is not running Claude Code (actions are for Claude Code only)` |
| refused: copy mode | `refused: <project> is in copy mode; leave it and try again` |
| refused: synchronized | `refused: <project> has synchronized panes; keys would reach other panes too` |
| refused: no session (kill only) | `refused: cannot tell which Claude session <project> shows (agent view, or no single matching session); reattach it with claude attach to kill it` |
| refused: identity moved | `refused: <project> no longer shows the same Claude session` |
| refused: screen changed | `refused: <project> changed since the last refresh; nothing sent` |
| refused: reply on permission | `refused: <project> has a permission prompt open; use M-a to approve or jump to it` |
| refused: reply on question | `refused: <project> has a question open; jump to it to answer` |
| refused: reply not ready | `refused: <project> is not at an empty prompt (busy, draft text, or not in insert mode)` |
| refused: reply text | `refused: the reply has characters Claude would not take as plain text (control keys, a leading / ! # ? & @, an @mention, or a trailing \ or ;)` |
| refused: approve on question | `refused: only permission prompts can be approved from the popup` |
| refused: approve, none | `refused: <project> has no pending permission prompt` |
| refused: not listed | `refused: <project>'s session is not in Claude's session list` |
| failed: no CLI | `failed: the claude command was not found` |
| failed: no jq | `failed: the jq command was not found` |
| failed: stop | `failed: could not stop "<name>" (it may have already ended)` |
| failed: send | `failed: could not send keys to <project>` |
| failed: Enter not sent | `failed: the text reached <project> but Enter was not sent; the text may remain in its input` |

## Run flows

Any failed step ends the run with its outcome line, and nothing after it runs.

- **Common checks**: pane shape → pane facts (gone, not claude, copy mode, synchronized) → project. No session id and no `ps` call.
- **approve**: common checks → capture once → kind must be `permission` → fingerprint must equal the seen one → send `1` → "approved".
- **reply**: common checks → capture (escape-preserving, through `strip_prompt_suggestion`) → kind must be `prompt` → fingerprint (plain text, as the lister computes it) must equal the seen one → prompt and read a line (cancel ends here) → verdict must be `ok` (`empty` gives "nothing sent") → common checks again → capture (same way) → kind `prompt` and fingerprint equal to the seen one → send the text (a failure ends with "failed: send") → send Enter (a failure ends with "failed: Enter not sent", and nothing more is sent) → "submitted".
- **kill**: common checks → `claude` on PATH → `jq` on PATH → `ps` process lines → refuse if they show `claude agents` → session id (attach line, else the unambiguous title rule) → session name, which must be listed → ask (default no) → common checks again and the id resolved again, which must be the same → print "stopping…" → `timeout 10 claude stop ID` → outcome.

