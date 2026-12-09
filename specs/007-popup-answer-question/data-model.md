# Data Model: Answer Claude Questions from the Popup

Nothing here is persisted. Every value lives inside one run of `scripts/actions.sh answer`. The fzf row is unchanged from spec 006: field 1 pane reference, field 2 display, field 3 screen fingerprint.

## Action Target

As in spec 006 data-model "Action Target", with verb `answer` added. Answer reads no session id and runs no `ps`. Its identity proof is the whole-screen fingerprint at the keypress and again at the confirm (research R6).

## Question Screen

The output of `claude_question_options` over one plain capture (research R3):

| Verdict | Meaning | Allows |
|---|---|---|
| `single` | one question, one pick, layout L read without doubt, the pane's cursor on an option row | the picker, unless `claude_screen_kind` says `permission` |
| `tabs` | several questions on tabs | nothing |
| `multi` | several picks allowed | nothing |
| `unreadable` | a single-pick footer (a line with both `Enter to select` and `Esc to cancel`), but the layout is not L exactly (gaps, repeats, empty labels, no header, the free-text row focused (gate L8), the `❯ ` focus marker on a subagent roster row, an option-shaped line in the question, older `☐`-chip layout, …) | nothing |
| `none` | no question footer at the bottom | nothing |

For `single`, the output also carries:

| Part | Content | Rule |
|---|---|---|
| question | the question line(s) between the header and option 1, indent removed, joined with one space | non-empty |
| options | one `N<TAB>label` line per real option | N runs 1, 2, … with no gap or repeat; label non-empty as on screen; at most 8 |

The free-text row ("Type something else", number N+1) is read as the anchor and never output.

## Answer Option

| Attribute | Source | Rule |
|---|---|---|
| number | the `N.` of the option row | one digit, 1..count. The only value ever sent. |
| label | the row text after `N. ` | display only, printed and logged after `_tmuxai_sanitize_field`; `(Recommended)` stays as text |

## Pick Input

One line read by `read_answer` in the popup terminal.

| Input | Result |
|---|---|
| EOF, Ctrl-C, or blank after removing spaces | cancelled |
| exactly one digit 1..count after removing spaces | the pick |
| anything else (0, count+1, two digits, letters, escape sequences) | refused, input not echoed |

## Action Outcome (additions)

Same delivery as spec 006: one line per run, prefixed `tmuxai: `, `display-message -c CLIENT -l -d 4000`. `<project>` is the project label or "that pane".

| Outcome | Line (after the prefix) |
|---|---|
| sent | `sent option <N> "<label>" to <project>` |
| cancelled | `answer cancelled, nothing sent` |
| refused: bad number | `refused: that is not one of the listed option numbers; nothing sent` |
| refused: permission | `refused: <project> has a permission prompt open, not a question; use M-a to approve or jump to it` |
| refused: no question | `refused: <project> has no question to answer` |
| refused: tabs | `refused: <project>'s question has several parts; answer it in the pane` |
| refused: multi | `refused: <project>'s question allows several picks; answer it in the pane` |
| refused: unreadable | `refused: could not read <project>'s question without doubt; answer it in the pane` |

Reused from spec 006 unchanged: gone, not Claude, copy mode, synchronized, screen changed, failed send.

## Run flow

Any failed step ends the run with its outcome line, and nothing after it runs.

- **answer**: common checks → `answer_screen_check`, which captures once (`capture-pane -p`), requires the fingerprint to equal the seen one, then refuses a `permission` kind and otherwise routes by `claude_question_options` (research R4) → print the question, the options and the prompt → read one line (cancel ends here) → the line must be one digit 1..count → common checks again → `answer_screen_check` again → the digit must be within the option list from this read → nothing else runs → `send-keys -t PANE -l DIGIT` (a failure ends with "failed: send") → "sent option N".

Not covered: a change on the screen after the confirm-time capture, in the tens of milliseconds before the digit lands. tmux has no atomic check-and-send; accepted risk (research R5).

Not answered: a question while background subagents run. Their roster timers change the screen, so the fingerprint check refuses "changed"; a stated limit of this slice (owner's decision, research R6).
