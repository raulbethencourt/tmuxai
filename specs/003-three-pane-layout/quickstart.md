# Quickstart: Three-Region Popup Layout

How to verify this feature once implemented. This extends
`specs/001-agent-status-popup/quickstart.md` and `specs/002-popup-visual-redesign/quickstart.md`,
which still govern install, the test runner, and everything about those two features' own user
stories that this feature does not supersede — none of that changes here. What follows is
specific to this feature: the interfaces are in
[contracts/interfaces.md](./contracts/interfaces.md); the reasoning, including the empirical
measurement this whole design turns on, is in [research.md](./research.md).

## Prerequisites

Unchanged from 001/002: tmux 3.3+ (3.7b verified), fzf 0.73.0+ (0.74.2 verified), bash 5. New for
this feature: `git`, invoked by `scripts/preview.sh` only, and only when the selected pane's
working directory needs a fresh branch/dirty lookup (research.md R4). Its absence must not break
anything else in the popup — verified explicitly below, not merely assumed.

**Before anything else, confirm the measurement this design depends on still holds on whatever
fzf version is actually running**: research.md R1 measured, directly and twice, that fzf's
`--preview` command re-runs on every `every(1)` reload tick, not only on selection change, on
this repository's own installed fzf 0.74.2. This is not fzf's own documented contract (the manual
does not say when a preview re-runs relative to an unrelated `every(N)` bind) — it is this
plugin's own measured fact about the fzf actually installed, and the whole memo-file design
(research.md R4) exists because of it. If a future fzf version changes this behaviour, the memo
file's cost-avoidance guarantee should be re-measured, not re-assumed.

## Run the tests

Same runner, same command, `tests/run.sh`, no arguments, no tmux, no fzf, and — new for this
feature — no `git` binary needs to be reachable either, since `parse_git_status` never invokes
`git` itself (research.md R7). It should gain one case per new pure function —
`format_duration`, `parse_git_status`, `render_info` — and every existing case other than
`render-display.sh`/`render-display-extensions.sh` should continue to pass unmodified.

**`render-display.sh` and `render-display-extensions.sh` are expected to fail once
`render_display` is rewritten, until the owner has explicitly agreed to their being rewritten and
that rewrite has happened** (research.md R6/R8, plan.md's Constitution Check). This is not a
regression to chase silently — it is the direct, foreseeable consequence of FR-003 superseding
the five-column contract those two files assert, and this project's own rule that existing test
files are immutable without the owner's explicit confirmation means implementation must stop and
get that confirmation before touching either file, not route around it.

Expected new-case additions worth writing deliberately: `format_duration` at zero seconds, a
sub-minute value, an exact minute boundary, an hour-plus value, and a garbage/non-numeric input;
`parse_git_status` against a recorded clean-repo `git status --porcelain --branch` sample, a
recorded dirty-repo sample, and empty input (covering both "not a repository" and "git absent"
uniformly); `render_info` at a generous width/lines budget with every field populated, and at a
narrow width forcing `elide_middle`/`elide_end` to actually shorten the working directory, title,
command and branch fields.

## Verify each user story by hand

The constitution requires a live-session check for what talks to tmux, fzf or git. These map to
this feature's four user stories.

### Story 1 — three regions, holding their shape

Open the popup with at least one agent running. Confirm a narrower list sits on the left and a
wider area sits on the right; confirm that wider area is itself split, a shorter strip above a
taller one, with a visible line between them (the rule `scripts/preview.sh` draws, FR-002).
Leave the popup open through several `every(1)` reloads (a few seconds, untouched) and confirm
all three regions and both boundaries are still exactly where they were — nothing collapses,
resizes, or disappears on its own.

### Story 2 — the list shows only glyph, project name and branch

With several agents running, some in the same repository, confirm every row shows the activity
state glyph, the project name (the repository root's name, or the directory's own name outside a
repository), and the dimmed git branch where the working directory is inside a repository (a
commit hash on a detached HEAD; nothing outside a repository), and nothing else. No session name,
title, path, or window:pane locator appears, regardless of how the terminal is sized. Confirm rows
are ordered by project name, then branch, then window and pane. Narrow the terminal toward the
popup's own floor and confirm the glyph is always still legible, with the project name shortening
(never wrapping, never overflowing into the information area) and the branch dropping away before
the project name does.

### Story 3 — the information area, and the two things research.md asked to be measured directly

Select entries whose working directories differ in git status — one clean, one with uncommitted
changes, one not a git repository at all. For each, confirm the information area shows: name;
session/window/pane; full working directory; pane title; state in words plus how long it has held
it; git branch and dirty status (or the plain "not available" statement for the non-repository
case); process id and reported command (confirm, per FR-011, this is visibly the pane's own PID —
compare it against `tmux display-message -p -t <pane> '#{pane_pid}'` run by hand, and confirm it
is *not* the same PID as whatever `ps` shows for the actual `claude`/`pi`/`opencode` process
running inside that pane, matching 001's own settled finding that these are never the same
process). Move the selection between entries and confirm every field updates to the newly
selected entry, not the previous one, and that the elapsed-time field keeps advancing on its own
as the popup refreshes rather than freezing at the moment of selection (FR-008).

**The two things that specifically need a live check because research.md could only measure them
against a throwaway fzf session, not this plugin's own real popup**:

- **The memo actually suppresses repeated `git` calls.** With `git` available, select an entry
  whose working directory is a repository and leave it selected, untouched, for several seconds
  (several `every(1)` ticks). Using a wrapper or `strace`/`ltrace` (or simplest: temporarily
  replace `git` on `PATH` with a shim that appends a timestamp to a log file before exec'ing the
  real `git`), confirm `git` is invoked once, at selection time, not once per tick. Then move the
  selection to a different repository and confirm exactly one more invocation happens, at the
  moment of that move.
- **A missing `git` binary degrades cleanly.** Temporarily make `git` unreachable (e.g.
  `PATH=/usr/bin:/bin fzf`-style invocation with `git` moved aside, or a directory without it on
  `PATH`) and open the popup again: confirm the information area shows "not available" for the
  git fields on every entry, with everything else in the popup — the list, the other information
  fields, the preview body, the once-a-second refresh — completely unaffected. This is FR-010 and
  Principle III's "degrade to one clear message rather than an error trace" exercised together.

### Story 4 — the preview keeps its place beneath the information area

Open the popup with an entry selected that has produced pane output: confirm the preview is
already visible beneath the information area with no key pressed. Move the selection to a
different entry and confirm the preview updates to match, at the same time the information area
above it does. Select an entry that has produced no output at all and confirm the preview body
specifically says so, while the information area above it still shows that entry's real metadata
(name, location, state) rather than also going blank — the pane exists; only its content is
empty, and those are different facts (FR-007's fields versus FR-013's "nothing to show" case).

## Verify the vanished-pane case (Edge Cases, spec.md)

Select an entry, then close that exact pane (from a different client, or by killing it directly)
before the next refresh lands. Confirm both the information area and the preview body report the
pane is gone, as one message, not two that could disagree (contracts/interfaces.md section 4).

**RETIRED** (UI defect fix, owner direction, 2026-09-23, `tasks.md` T049): this step used to
continue by moving the cursor onto a blank Spacer Row and confirming the same "gone" message
appeared there too. That Spacer Row was itself the defect the owner reported — a blank, selectable
row with no real pane behind it — and `group_rows`, its sole producer, is now deleted; the list can
no longer produce one to land the cursor on, so this sub-step no longer applies. Confirm instead,
for a multi-session inventory, that no blank or `#`-prefixed row appears in the list at all.

## Verify the non-negotiables

Unchanged in kind from 001/002, re-run against this feature's changes specifically:

**Nothing is disturbed.** Record an agent pane's content before and after a session with the
redesigned popup open for a minute — selecting across entries with differing git status, leaving
one selected and idle through several reloads, narrowing the terminal, dismissing without
selecting. The content and the agent's state must be identical throughout (FR-015).

**Refresh speed is unchanged, with the new per-tick cost accounted for, not merely asserted.**
With a realistic number of agent panes open and at least one repository-backed working directory
selected and left idle, confirm the popup still refreshes at least once a second and does not
feel slower than before this feature (FR-016). This feature's own case for why it should not: one
new `tmux display-message` call per tick in `scripts/preview.sh` (metadata fields, batched into a
single call, research.md R5) and a `git` call gated to at most once per selection change
(research.md R1/R4) — verify this is what is actually happening, per the memo-suppression check
in Story 3 above, rather than trusting the design on paper.

**It fails readably.** Make fzf temporarily unavailable and press the key: expect the same one
readable line 001 already established, unchanged by this feature. Separately, with fzf and tmux
both present but `git` absent, confirm the popup itself never reports an error at all — only the
git fields inside the information area degrade, per Story 3's second live check above.

**A third case needs a shim rather than a missing binary, and currently has no check at all —
neither automated nor manual.** `scripts/preview.sh` joins the seven `tmux display-message` fields
it reads with the Unit Separator byte (0x1F) rather than a literal tab (contracts/interfaces.md
section 4), specifically because a tab could collide with a field's own content; 0x1F is far less
likely to, but the script still guards the case where it does. To exercise that guard: put a
`tmux` shim earlier on `PATH` than the real binary, one that intercepts only the `display-message`
subcommand this feature's `preview.sh` issues and returns a canned metadata line in which one
field's own text already contains a literal 0x1F byte (for example, a fake `pane_current_path`
built with `printf 'before\x1fafter'`), passing every other subcommand straight through to the
real `tmux` unchanged. Reopen the popup with an entry selected and confirm both the information
area and the preview body report the single line `tmuxai: pane metadata could not be read`, with
no information block, no preview body, and no raw shell trace — the third degrade path
contracts/interfaces.md section 4 documents alongside the vanished-pane and no-output-yet
messages. Remove the shim afterward so ordinary use goes back through the real `tmux` unchanged.

## What is deliberately not here

A user-facing way to change the region proportions, the information-area field list, or the
git-refresh cadence. The spec's own Assumptions rule this out explicitly, and Principle I forbids
adding a configuration surface for a second use case that does not yet exist. Any of these values
are a one-line change in `scripts/popup.sh` or `scripts/lib.sh`/`scripts/preview.sh` if the owner
wants a different default — that is the intended way to change them, not a new option.
