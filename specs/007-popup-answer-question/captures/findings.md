# Spec 007 live captures — Claude Code 2.1.339

Captured 2026-12-08 on a throwaway tmux server (`tmux -f /dev/null -L <unique>`), 150x45, Claude in `/tmp/tmuxai-scratch.iwKEBx`, model Opus 5.5, auto mode on.
Each capture `X.txt` is `capture-pane -J -p`; `X.esc.txt` is the same with `-e`.
Naming: `-A` / `-B` suffixes only order captures of one run; they do NOT mean layout A/B.

## Layout seen live (call it layout L)

Every live question in this session (foreground session and attached background session alike) used one layout, different from the repo fixtures:

```
────────────────  (rule)
  Ask · Color              <- bold "Ask", " · ", header (no checkbox glyph)
  Which color?
  ❯ 1. Red                 <- cursor "❯", dim "1." ; Red is highlighted
       A warm, bold color.
    2. Blue
       A cool, calm color.
    3. Type something else <- LAST numbered option, no description
                           <- blank
  ↑/↓ to navigate · Enter to select · Esc to cancel
────────────────  (rule, label = session name at the right)
```

No "Chat about this" entry, no rule between options (fixtures have `☐ Color` header, `3. Type something.`, a rule, `4. Chat about this`). Same version string as the fixtures, so the layout is not version-bound (unknown trigger: probably a server-side flag or session kind). The fixture layout could not be reproduced here.

## Q1 Multi-pick layout
Files: `multi-3opt-A-initial`, `-B-space-on-1`, `-C-after-digit3`, `-D-cursor-on-submit`.
- Each option has a checkbox after the number: `1. [ ] Cheese` -> `1. [✔] Cheese` when ticked.
- `Type something else` is also numbered and boxed: `4. [ ] Type something else`.
- A final un-numbered `Submit` row follows the options (`❯    Submit` when focused).
- Footer is `↑/↓ to navigate · Space to toggle · Esc to cancel`; when the cursor is on Submit it becomes `↑/↓ to navigate · Enter to confirm · Esc to cancel`.
- Digit keys only toggle (digit 3 ticked Olives, cursor stayed on 1, nothing submitted). Enter on Submit returned `→ Cheese, Olives`.
- Reliable discriminators vs single-pick: `[ ]`/`[✔]` after `N. ` and the `Space to toggle` footer (also the `Submit` row). The single-pick footer never contains `Space to toggle`.

## Q2 Single-pick, 2 and 4 options
Files: `single-2opt-A` (2 options + "Type something else" as 3), `single-4opt-recommended-A` (4 options + "Type something else" as 5).
- Recommended: the model's own text `(Recommended)` appears inside the label (`1. Apple (Recommended)`); no separate marker glyph, no extra styling to rely on. It was the first option because the model put it first; nothing in the UI forces that.
- Cursor starts on option 1 in every capture (`❯ 1.`), recommended or not.

## Q3 Number key
Files: `single-2opt-A` -> `single-2opt-A-after-digit2`; `single-4opt-cursor-on-2` -> `single-4opt-after-digit4-from-cursor2`; `attached-bg-single-2opt` -> `attached-bg-single-2opt-after-digit2`.
- Cursor on 1, press `2`: selects AND submits at once, no Enter. Claude received `Which color? → Blue` ("You selected Blue.").
- Cursor moved to 2 (Down), press `4`: selects and submits option 4 at once. Claude received `Which fruit? → Date`.
- Same in the attached background session: `2` -> `Which color? → Blue`.
- So the digit is absolute (option number, independent of cursor), and no Enter is needed; a following Enter would land in the chat prompt. Not tried: the digit of the "Type something else" row (deliberately, to avoid the free-text path).

## Q4 Arrows + Enter
Files: `single-4opt-after-down2-enter` (result), `single-4opt-after-down1-then-down2`.
- From the initial cursor (option 1): Down x2 then Enter -> `→ Cherry` (option 3). Down x(n-1) + Enter works from the start position.
- Not start-independent: after one Down (cursor on 2), Down x2 more put the cursor on `❯ 4. Date` and Enter returned `→ Date`. Down x(n-1) is relative to the current cursor, so it only equals "option n" when the cursor is on 1. Wrap-around behaviour was not tested.

## Q5 Attached background-session variant
Files: `attached-bg-single-2opt`, `attached-bg-single-2opt-after-digit2`.
- Reproduced with `claude --bg '<prompt>'` in the scratch dir, then `claude attach <id>` in a pane (session stopped and removed afterwards).
- The layout is exactly layout L: `Ask · Color` header, `3. Type something else` last, no "Chat about this". But a plain foreground `claude '<prompt>'` session showed the same layout, so it is NOT specific to attached sessions; the fixture layout (`☐` header, "Chat about this") did not appear in any live run here. Why the fixtures differ from live sessions of the same version could not be determined.
- Layout L also exists with 2 tabbed questions: `multiquestion-2tabs-A` (header `Ask  Color   Size   Submit`, footer `↑/↓ to navigate · ←/→ to switch · Enter to select · Esc to cancel`).

## Q6 claude_screen_kind on each capture
(`bash -c 'source scripts/lib.sh; claude_screen_kind < file'`)

| capture | result |
|---|---|
| single-2opt-A | question |
| single-4opt-recommended-A | question |
| single-4opt-cursor-on-2 | question |
| single-4opt-after-down1-then-down2 | question |
| attached-bg-single-2opt | question |
| multi-3opt-A-initial / B / C / D | other (footer `Space to toggle` / `Enter to confirm` not recognised) |
| multiquestion-2tabs-A | other (footer `←/→ to switch` not recognised) |
| *-after-digit*, single-4opt-after-down2-enter (question answered) | other (expected) |

Repo fixtures `claude-question-dialog.txt` and `claude-dialog-multiquestion.txt` -> question. Consequence for the plan: single-pick layout L is already `question`; multi-pick and tabbed layout L screens classify `other`, so the "several picks"/"several questions" refusals need their own detection (checkbox `[ ]`/`[✔]`, `Space to toggle`, `←/→ to switch`) rather than relying on `question`.

## Incident note
The first throwaway server was started with the user's tmux.conf and tmux-continuum auto-restored the saved sessions (including claude panes) inside it; it was killed within minutes, and the resurrect `last` file was not rewritten (still the 10:44:22 save). Later runs used `-f /dev/null`. Restored claude panes in that server may have briefly run the resume script. Anyone reproducing: always pass `-f /dev/null`.
