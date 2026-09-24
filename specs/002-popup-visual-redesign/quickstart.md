# Quickstart: Popup Visual Redesign

How to verify this feature once implemented. This extends
`specs/001-agent-status-popup/quickstart.md`, which still governs install, the test runner, and
Stories 1-4 of that feature exactly as written — none of that changes here. What follows is
specific to this feature: the interfaces are in
[contracts/interfaces.md](./contracts/interfaces.md); the reasoning is in
[research.md](./research.md).

## Prerequisites

Unchanged from 001: tmux 3.3+ (3.7b verified), fzf 0.73.0+ (0.74.2 verified), bash 5. Two fzf
behaviours this feature relies on — `$FZF_COLUMNS` exported to reload commands (introduced in fzf
0.46.0), and `transform-border-label` (introduced in fzf 0.37.0) — were confirmed present in the
installed 0.74.2 and, per T001 (tasks.md), checked against fzf's own upstream changelog: both
predate the plugin's documented 0.73.0 floor comfortably, so that floor stands unchanged
(research.md R4/R10). If either behaves unexpectedly during the live-session checks below, that
is still the first thing to re-verify against whatever fzf version is actually running.

## Run the tests

Same runner, same command, `tests/run.sh`, no arguments, no tmux, no fzf. It should gain one
case per new pure function once implemented — `cell_width`, `elide_middle`, `elide_end`,
`status_render`, `group_rows`, `render_display`, `summarize_counts` — and every existing case
should continue to pass unmodified, since none of the functions those cases exercise change
behaviour (contracts/interfaces.md section 3).

**`group_rows` and its test cases are since removed** (UI defect fix, owner direction,
2026-09-23, `specs/003-three-pane-layout/tasks.md` T049): `tests/cases/group-rows.sh` and
`tests/cases/group-rows-spacer-field-sanitized.sh` are deleted along with the function itself,
since its Spacer Row proved selectable with no real pane behind it. `tests/run.sh` no longer
gains or runs a `group_rows` case.

Expected additions worth writing deliberately: `elide_middle`/`elide_end` against a path and a
title both longer and shorter than their budget; `status_render` under `NO_COLOR=1` and under a
non-UTF-8 locale (`LC_ALL=C`), each independently of the other; `render_display`
at a width too narrow for every column, confirming session name and window:pane drop before
title or path are touched.

## Verify each user story by hand

The constitution requires a live-session check for what talks to tmux or fzf. These map to
this feature's five user stories.

### Story 1 — state at a glance

Start one agent in each of the three states (a working one, one deliberately left blocked on a
prompt, one left idle). Open the popup. Cover the text portion of each row with a hand or a
sticky note and confirm each row's state is still identifiable from glyph and colour alone.
Then set `NO_COLOR=1` before opening the popup again and confirm the same three rows are still
distinguishable from glyph shape and the surrounding text alone, with no colour anywhere.

### Story 2 — preview on open

Select an agent that has produced output, open the popup, and confirm its preview is already
visible with no key pressed — not appearing after a delay, not requiring `f2`. Move the
selection to a different agent and confirm the preview updates without a request. Press `f2`
(or `ctrl-/`) and confirm the list takes the full popup width with the preview hidden; press it
again and confirm the preview returns, still showing the currently selected pane.

### Story 3 — alignment and elision under real content

Create panes with a short title, a title well past what a narrow list column can hold, a deep
working directory, and — if available — a title or path containing a non-Latin or wide-display
character. Open the popup and confirm every row's columns still line up. Confirm the long title
is shortened at its end with the beginning still legible, and the long working directory is
shortened in its middle with both its root and its final segment still legible. If a
wide-display character (CJK, an emoji) is present, expect that specific row's later columns to
be off by a cell or two relative to rows without one — this is the accepted, documented
limitation from research.md R5, not a defect to chase.

Then narrow the terminal toward the 80-column floor and confirm session name disappears first,
then window:pane, while title and path remain visible, elided, until the floor itself is
reached.

### Story 4 — sessions read as blocks

**RETIRED** (UI defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md`
T049): the visible-spacing mechanism this story tested (`group_rows`'s Spacer Row) is deleted —
it was reachable as a selectable, no-pane-behind-it row, producing "tmuxai: that pane is gone"
when chosen. The checks below can no longer pass: there is no blank spacer line to land the
cursor on, and the list no longer shows any visible separator between sessions — entries from
the same session are still adjacent (`order_rows` still sorts that way) but nothing marks the
boundary. Confirm instead, for a multi-session inventory, that no blank or `#`-prefixed row
appears in the list at all.

Original checks, preserved for reference: Start agents across at least three sessions, with more
than one agent in at least one of them. Open the popup and confirm a viewer can count the
sessions and tell which entries belong together by the blank spacing alone, without reading the
session name column. Confirm a session with exactly one entry still reads as its own group. Move
the cursor onto a blank spacer line (the up/down arrow keys can land there) and press Enter:
confirm nothing happens — no pane switch, no error message, the popup stays open exactly as if
Escape had been pressed instead.

### Story 5 — the terminal's own palette

With the popup open, note the border, header, footer, selection highlight and status colours.
Change the terminal's colour theme and reopen the popup: confirm every one of those has changed
to match, with no configuration change made to the plugin. Select a row and confirm the highlight
spans the row's full width, not only its text.

**Since narrowed to two roles** (owner direction, `scripts/popup.sh`'s own "OWNER'S PERSONAL FZF
CONFIGURATION" comment, `specs/003-three-pane-layout/tasks.md` T058): the check above no longer
holds for "every one of those." The `--color` spec this story originally exercised is replaced by
the owner's own personal fzf colour configuration — `fg`, `hl`, `fg+`, `bg+`, `info`, `prompt`,
`spinner`, `pointer`, `marker` and `header` are now fixed hex values from that theme, not derived
from the terminal's own palette at all, so changing the terminal's colour theme will not move
them. Only `gutter` and `border` remain at `-1` (terminal default) and so are still expected to
track a terminal theme change; border also depends on which border is currently drawn (see the
next paragraph). Select a row and confirm the highlight still spans the row's full width, not
only its text — that part of the story is unaffected by the colour-source change.

**The live border count is since removed** (owner direction, following an owner-reported
flicker, `specs/003-three-pane-layout/tasks.md` T054): this story used to continue by confirming
the border shows a live count of working and waiting agents that updates within about a second
of an agent starting or stopping. The border-label mechanism is deleted outright rather than
fixed — the label flickered visibly in use — so the border carries no count at all now; there is
nothing left to check here.

## Verify the fzf-specific mechanics research.md flagged as glue

These are not covered by any user story directly, but are exactly the category Principle IV
reserves for a declared manual check, and each corresponds to a specific decision in
research.md that could only be confirmed in a live session:

- **The approximate first frame (R4).** Open the popup and watch closely for a moment: the very
  first frame's column widths are computed from an approximation, not fzf's own reported
  `$FZF_COLUMNS`, and should visibly settle (if it was ever visibly off at all) within about one
  second as the first `every(1)` reload lands.
- **The fzf-drawn border versus the native one (R3) — SUPERSEDED** (UI defect fix, owner
  direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md` T058). This check used to confirm
  the popup's border shows the live count regardless of this session's own `pane-border-status`
  setting. `--border` is removed and tmux's own native popup border is used instead, carrying no
  label at all (the label mechanism is separately removed, per Story 5, above) — there is no
  longer a fzf-drawn border to compare against the native one; the popup's border is simply
  whichever one `tmux show-options -g popup-border-style` configures.
- **Colour survives selection and search (R2/R9).** Type a filter character that matches part of
  a row's title, and move the cursor onto that row: confirm the status glyph's colour is still
  the role colour, not overwritten by fzf's own match-highlight or current-line colouring, and
  confirm the row's background highlight (from `--highlight-line`) is still visible underneath
  it.

## Verify the non-negotiables

Unchanged in kind from 001, re-run against this feature's changes specifically:

**Nothing is disturbed.** Record an agent pane's content before and after a session with the
redesigned popup open for a minute, filtering, moving the cursor across the list, toggling
the preview, and dismissing without selecting. The content and the agent's state must be
identical (FR-017, unchanged from 001's FR-015). (This check used to say "moving the cursor
across spacer rows" — the Spacer Row mechanism is since removed, see Story 4, above.)

**Refresh speed is unchanged.** With a realistic number of agent panes open, confirm the popup
still refreshes at least once per second and that opening it does not feel slower than before
this feature (FR-018). The design's own case for this was that `transform-border-label`'s command
was a plain local file read added to an existing tick, not a second round of `tmux capture-pane`
calls (research.md R10) — that mechanism is since removed (Story 5, above), so this cost no
longer applies at all; the design's remaining per-tick cost is unchanged from 001/002's own
`tmux capture-pane`-per-pane classification work.

**It fails readably.** Make fzf temporarily unavailable and press the key: expect the same one
readable line 001 already established, unchanged by this feature.

## What is deliberately not here

A user-facing way to change the glyphs, the colours, the column order, or the preview split
ratio. The spec's own Assumptions rule this out explicitly, and Principle I forbids adding a
configuration surface for a second use case that does not yet exist. Any of these values are a
one-line change in `scripts/lib.sh` or `scripts/popup.sh` if the owner wants a different
default — that is the intended way to change them, not a new option.
