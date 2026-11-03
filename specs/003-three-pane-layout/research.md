# Phase 0 Research: Three-Region Popup Layout

Some of what follows was supplied already-established when this slice began, per the task that
handed this planning pass its brief, and is recorded below with its rationale rather than
re-derived: that fzf offers exactly one preview region (its manual and `--help` output were
already checked for a second one and found not to have it); that setting the preview region to
70% of the popup's width leaves the list the remaining 30%; that the renderer exports the
preview region's own line and column counts to the preview command, which is how the internal
20%/80% split is computed rather than guessed; and that the pane process id tmux reports always
resolves to the pane's shell, not the agent, per `specs/001-agent-status-popup/research.md`'s own
direct measurement. Everything else below was checked directly against this repository's own
installed tools — tmux 3.7b and fzf 0.74.2, the same versions 001 and 002 measured against —
because the question this feature turns on most (R1) looked reasonable on paper and needed a
live answer, not an inference from the manual.

## R1. Measured: the preview command re-runs on every once-a-second reload tick, not only on selection change

**The question this plan was handed to resolve by measurement, not reasoning.** `popup.sh`
binds `every(1):reload-sync(list-agents.sh ...)` to refresh the list once a second (originally
paired with `transform-border-label` for a counts summary in the border, since removed due to
visual flickering). Whether fzf's `--preview` command is *also* re-invoked on that same tick, or
only when the tracked selection actually changes, was unknown and could not be answered from the
manual alone — the manual documents what a preview command receives, not when fzf schedules it
relative to an unrelated `every(N)` bind.

**Method.** A minimal fzf invocation was run inside a real, detached tmux session (not this
plugin — a throwaway three-row list in `/tmp`), combining the same shape of bind this plugin
already uses (`--bind 'every(1):reload-sync(./reload.sh)'`) with a `--preview './preview.sh {}'`
whose script appends a timestamped line to a log file every time it is invoked, alongside a
`reload.sh` that does the same for the reload action. The session was left completely idle — no
key pressed, no cursor moved — for several seconds, then the logs were compared.

**Result, verified twice with clean logs**:

```
reload.log                          preview.log
1790155319.906791785 reload-called  1790155319.922678361 preview-called arg=row-a
1790155320.905846761 reload-called  1790155320.922299828 preview-called arg=row-a
1790155321.905843338 reload-called  1790155321.922107799 preview-called arg=row-a
1790155322.905827470 reload-called  1790155322.922458115 preview-called arg=row-a
1790155323.906667643 reload-called  1790155323.922570976 preview-called arg=row-a
1790155324.906556813 reload-called  1790155324.922573189 preview-called arg=row-a
```

Six reload ticks over six idle seconds, six matching preview invocations, each landing roughly
16ms after its reload — well inside measurement noise for two binds firing off the same timer
tick — with the selection never touched. **The preview command is re-run on every `every(1)`
tick, unconditionally, not only when the user moves the cursor.** This is the fact the rest of
this feature's design has to be built around: FR-007's git fields cannot be computed by a naive
`git` call placed directly in the composed preview/information command, because that call would
then run once a second regardless of selection, exactly the cost FR-009 forbids and exactly what
the plugin's refresh cost was already criticised for once before (002's own `research.md` R10,
closing an analogous concern for the border-count read).

**One thing this finding buys for free, worth stating before moving on**: FR-008 requires the
information area's "how long it has held its current state" figure to keep advancing as the
popup refreshes, and FR-016 requires all three regions to refresh at least once a second. Because
the preview command already re-runs on every tick for reasons unrelated to this feature (it
always has, since 002 made the preview permanently visible), the elapsed-time field advances and
the whole information area stays live automatically, with no new bind of any kind — this
measurement is exactly what makes that requirement free, not merely what makes the git cost a
problem to solve.

## R2. Confirmed: `$FZF_PREVIEW_LINES`/`$FZF_PREVIEW_COLUMNS` are exported to the preview command, matching the given premise

Checked directly against the installed fzf's own manual page rather than only trusted from the
brief: `fzf` "exports `$FZF_PREVIEW_LINES` and `$FZF_PREVIEW_COLUMNS` so that they represent the
exact size of the preview window," alongside `$FZF_PREVIEW_TOP`/`$FZF_PREVIEW_LEFT` for the
window's position. This is the mechanism `scripts/preview.sh` uses to size the 20%/80% internal
split (data-model.md's Layout Region) without guessing at it, the same pattern 002's R4 already
established for `$FZF_COLUMNS` on the list side of the popup. `--preview-window`'s own syntax
(`[POSITION][,SIZE[%]][,...]`) was also checked directly in the manual: `right,70%` is the
correct, documented form for "70% of the popup's width, on the right," used in R9 below.

## R3. Why the git lookup cannot be gated by binding it to `focus` instead of memoizing inside `preview.sh`

**Considered and rejected**: fzf documents a `focus` bind event, "triggered when the focus
changes due to a vertical cursor movement or a search result update," which sounds like exactly
the "no more than once per selection change" gate FR-009 asks for. A `focus`-bound
`execute-silent` action was measured against the same idle, unattended session as R1: over the
same multi-second idle window with six `every(1)` reload ticks firing, a `focus`-bound logger
fired exactly once — at fzf's own startup — never again, confirming that a reload tick producing
the same focused item does *not* by itself re-trigger `focus`. That much is a genuinely useful,
confirmed data point (it is what makes the self-memoization design in R4 safe to reason about:
the every-tick preview re-run identified in R1 is not itself a proxy for "the selection changed"
for internal fzf bookkeeping purposes either, which is consistent with, not contradicted by, what
`preview.sh` also independently observes).

**Rejected anyway, as the actual mechanism**, for a reason unrelated to whether it fires
correctly: a `focus`-bound action would need its own write target — some file `preview.sh` could
later read back — and that file would need exactly the same "who is allowed to touch it and when"
reasoning R4 works through for the memo file, except split across *two* processes (the
`focus`-triggered writer and the `every(1)`-triggered `preview.sh` reader) instead of one. A
design in which `preview.sh` compares its own argument against its own memo of its own last
computation needs no second process, no new bind, and no cross-process ordering guarantee at
all — R1 and this section together rule out relying on a second fzf event type; R4 below is the
simpler mechanism that does not need one.

## R4. The memo file: one small, single-writer state file, and why this is not 002's R10 repeated

**SINCE SUPERSEDED** (defect fix, owner-reported, 2026-09-24): the decision below keys the memo
on `pane_ref`. MEASURED wrong: a pane reference does not identify a directory, and the same pane
can report a different `#{pane_current_path}` across invocations simply because the program
running inside it changed directory. Keyed on `pane_ref`, a directory change under an unchanged
pane — or a memo left over from an earlier popup session — matched on the unchanged `pane_ref`
and served a stale branch/dirty reading in place of the current directory's real one. The memo is
now keyed on the resolved working directory instead, which ties the memo, and its invalidation,
to the thing this lookup is actually about. This also corrects the claim later in this section
that the only trigger for a `git` invocation is a real selection change: the actual trigger is a
directory change, which a selection change usually but not always causes (two panes sharing one
working directory now suppress a redundant lookup; a directory change under an unchanged pane now
correctly triggers one). See `scripts/preview.sh`'s own comment at the memo-file gate for the
full account. The reasoning below (why a memo file at all, and why a second cache file rather
than folding into `state.tsv`) is left as originally written, since it is unaffected by which
field the memo is keyed on.

**Given**: FR-009 requires the git lookup to happen no more than once per selection change and
never to block or measurably delay any other part of the refresh. `scripts/preview.sh` is
invoked as a fresh subprocess every time fzf calls it (R1: at least once a second), with no
memory of its own between invocations — any "has the selection changed since last time"
comparison needs something written to disk on one invocation and read back on the next.

**Decision**: a new file, `git-status.tsv`, in the same cache directory `list-agents.sh` already
uses, holding exactly one line: `pane_ref\tbranch\tdirty`. `scripts/preview.sh`, on every
invocation, compares its own `$1` (the pane reference fzf always passes it) against the memo's
`pane_ref` field. Equal: reuse `branch`/`dirty` from the file, no subprocess started. Different
(including the file being absent, which is exactly what "no memo yet" looks like on the very
first invocation): resolve the working directory, run `git` once, write the new
`pane_ref\tbranch\tdirty` line back, replacing the file's entire prior content. This satisfies
FR-009 exactly — the only trigger for a `git` invocation is the memoized pane_ref no longer
matching the one just requested, which by construction happens only right after a real selection
change, at most once per change, never on a same-selection reload tick.

**Why this is a second cache file, deliberately, rather than a second line in `state.tsv`
(revisiting 002's R10, not repeating its conclusion)**: 002 considered and rejected a second
cache file for the border-count line, on the grounds that the constitution's own wording is "one
file" and a second file was avoidable there at no real cost. The situation here is materially
different, not merely superficially similar, and the difference is load-bearing:

- 002's `#counts` line is written by the *same* process, on the *same* cadence, as the per-pane
  records already sharing that file — `list-agents.sh`, once a tick, replacing the whole file in
  one `write_cache` call that already has every value it needs in hand. Prepending one more line
  to that one call cost nothing and introduced no new actor.
- Here, the two pieces of information have *different owners on different cadences*:
  `list-agents.sh` rewrites `state.tsv` whole, once a tick, with no knowledge that a git memo
  line might exist; `preview.sh` would want to update a git memo line only on the (much rarer)
  tick a selection actually changes, triggered by an entirely separate fzf mechanism (the
  `--preview` binding, not `every(1)`'s `reload-sync`). If the memo lived inside `state.tsv`,
  the very next `list-agents.sh` tick after `preview.sh` wrote a fresh git result would silently
  discard it — `write_cache`'s own contract is "replace the file's entire prior content," and
  `list-agents.sh` has no way to know to re-include a line it did not itself produce. That is a
  real race with an observable, wrong outcome (the information area's git fields flickering back
  to stale or absent roughly once a second), not a style preference between two designs that
  both work.

Simplicity First's own tie-breaker — "when two designs both work, choose the one with fewer
files" — is conditioned on both designs actually working. Merging into `state.tsv` here does
not; a second small, single-writer, full-replace file is the simpler design that is also correct,
and is recorded here as a deliberate exception rather than an oversight, per this plan's brief to
argue rather than assume. `git-status.tsv` inherits every other property `state.tsv` already has:
rewritten in full on each write, safe to delete at any moment (the next selection change
regenerates it), no database, no daemon, still "in one file under the user's cache directory" —
now two such files, each independently satisfying that same clause on its own terms.

## R5. Gathering lives in `preview.sh`; formatting lives in `lib.sh` — and why the split falls exactly there

**Given, restated as the design constraint it is**: `lib.sh`'s whole contract (001, unchanged
through 002) is "sourceable with no side effects, issues no tmux command at load time" — the
property that lets `tests/run.sh` exercise it with neither tmux, fzf, nor now git reachable. Any
function that calls `tmux`, calls `git`, or reads the wall clock to compute "now" cannot live
there without breaking that contract and silently losing test coverage the moment it is added.

**Decision**: `scripts/preview.sh` is the one place in this feature that gathers live data, all
of it, in one pass:

- **The seven metadata fields FR-007 needs beyond state/duration/git** — session, window, pane,
  working directory, pane title, the pane's reported command, and its process id — are read with
  one `tmux display-message -p -t "$pane_ref" '#{...}\t#{...}\t...'` call, the same
  single-format-string-per-call discipline `list-agents.sh` and `popup.sh` already use elsewhere
  in this plugin, so this feature adds exactly one new tmux call per tick, not one per field.
  `#{pane_current_command}` is requested here as both the "reported command" FR-007 asks for and
  the agent-name lookup `waiting_matched` needs (below) — one field, two uses, no duplicate call.
  `#{pane_pid}` is the field FR-011 asks to be labelled the pane's own, per the settled finding
  this document's header restates from 001's `research.md`.
- **State and its duration** reuse work this script already half-does. The preview body already
  calls `tmux capture-pane` for the pane's visible content (unchanged from 001/002); that same
  captured content is now also passed through `waiting_matched` (lib.sh, unchanged) with the
  agent name just resolved above, and `read_cache` (lib.sh, unchanged) is called against the
  existing `state.tsv` to find this pane's `changed_at`. `classify_state` (lib.sh, unchanged)
  turns those two into the same `working`/`waiting`/`done` value `list-agents.sh` would have
  computed, and `now - changed_at` is the duration. No new tmux call for either — capture-pane
  was already happening, and `read_cache` is a plain file read.
- **Git branch and dirty status** go through the R4 memo, invoking `git` at most once per
  selection change.
- Everything gathered above is passed to `render_info` (lib.sh, new, below) as plain, already-
  resolved scalar arguments — `render_info` itself never calls tmux or git; it only formats.

**What this buys**: every requirement that is really about *how something is displayed* —
alignment, elision, which glyph a state gets, how a duration is worded, how git's raw output is
turned into a branch name and a yes/no dirty flag — is a pure function, fixture-tested, with no
tmux/git/fzf reachability needed to prove it correct. Everything that is really about *fetching*
stays in `preview.sh`, verified by hand, exactly the split Principle IV draws and exactly what
this plan's brief asked to be decided rather than assumed.

**Measured, post-hoc, by a security audit — what the composed preview stream actually carries,
where this document's own reasoning above had left the answer an open assumption.** On this
machine, against fzf 0.74.2 and tmux 3.7b, through a real pseudo-terminal: fzf does not pass a
preview command's output to the enclosing terminal unmodified. It re-renders that output through
its own parser into its own preview window buffer. Of nineteen control-sequence classes tested,
only ordinary colour codes and hyperlinks reach the enclosing terminal; cursor movement, screen
erasure, scroll-region changes, alternate-screen switches, status and cursor queries,
operating-system-command strings including window-title and clipboard setters, device-control
strings, eight-bit control introducers, and bare carriage return, backspace and bell are all
consumed by fzf's own parser rather than reaching the terminal. Colour codes arrive re-generated
rather than passed through, which is the direct evidence that parsing, not pass-through, is what
is happening.

Separately, and correcting an assumption worth correcting explicitly rather than leaving implicit:
capturing a pane with escape sequences preserved (the `-e` flag already in use above, and unchanged
from 001/002) does **not** pass a pane's own program's raw output through either. It reconstructs
colour and attributes from tmux's own cell grid, so operating-system-command strings and cursor
motion a program inside the pane emitted never appear in the capture at all — tmux's own emulator
already consumed them before `preview.sh` ever reads the captured text. The preview stream
therefore carried only colour codes and hyperlinks before this feature, and this feature newly
admits raw non-colour sequences from exactly one field: the pane's working directory, gathered
above via `tmux display-message`, the one value among this feature's added fields that can carry
control bytes at all. The others cannot: this tmux version validates and rejects control bytes in
a pane title, a window name and a session name, and git rejects them in a branch name.

This result is pinned to fzf 0.74.2 and tmux 3.7b, as measured on this machine, and is untested
against other versions.

**Decision, closing the gap this measurement opened**: since the working directory is the one
field able to carry a raw control byte or escape sequence into this feature's own added output,
`render_info` (R7, below) sanitises every free-text field it is given — `PATH` included — via
`_tmuxai_sanitize_field` (`scripts/lib.sh`), stripping C0/C1 control bytes and the ESC byte that
opens every ANSI sequence before any of them are measured, elided, or written. This mirrors the
same byte-class removal `render_display` already applies to its own one free-text field (002's
R9), applied here to every free-text field `render_info` assembles. This is a requirement, not an
incidental implementation detail: recorded as `spec.md`'s FR-019, added for exactly this finding.

## R6. `render_display`: rewritten to a two-field contract, and what specifically becomes dead code

**Given**: FR-003 supersedes 002's FR-012, FR-013, FR-016 and its Column Priority Order entity
outright — a list row now shows the status glyph, the (possibly elided) session name, and a
project label, never title, path, or the window:pane locator, regardless of width.
*Amended 2026-11-03 (owner decision, FR-003 as amended in `spec.md`)*: the project label was added
to the row, so the "exactly the status glyph and the session name" wording this paragraph
originally carried no longer holds. The label takes only the width left after the session name and
a separator, and is dropped first; the R6 decision below is otherwise unchanged.

**Decision**: `render_display`'s *body* is rewritten; its *name*, its *output shape* (two
tab-separated fields, `pane_ref` then `display`, unchanged from 002), its Spacer Row handling
(unchanged — a spacer still renders as a blank line padded to `WIDTH`, since grouping itself is
not superseded, see below), and its tolerant-`WIDTH` contract (absent/zero/negative/non-numeric
all still fall back to a built-in default) are all unchanged. What is deleted from inside it: the
four-candidate assembly (every column; session dropped; session and window:pane dropped; the
same with title/path elided) and the reserved-budget arithmetic that split remaining space
between title and path. None of that logic has anywhere left to apply — title, path and
window:pane are never assembled into the list's display field at all any more. What replaces it:
reserve `cell_width(glyph) + 1` for the glyph and one separating space, and call `elide_end` on
the session name with whatever budget remains — reusing `elide_end` exactly as it already exists
(FR-004/FR-005's "shortened rather than overflowing," "glyph takes priority over the full session
name"), not a new elision function. At the narrowest accepted width, the same invariant 002
already proved (`render_display`'s output at width 1 equals `status_render`'s own output, nothing
else survives) continues to hold, now trivially, since there is nothing left to drop before the
glyph.

**What is unnecessary now and what is retained — stated plainly, per this plan's brief**:

| Function | Fate |
|---|---|
| `elide_middle` | Retained. No longer called from `render_display` (no path in the list row) — its one remaining call site becomes `render_info` (data-model.md), formatting the information area's working-directory field, exactly the "still needed for the information area" case this plan's brief anticipated. |
| `elide_end` | Retained, and gains a second call site. Still called from `render_display` (now eliding the session name, not the title); newly called from `render_info` (eliding title, reported command, and git branch text). |
| `cell_width`, `status_render`, `_tmuxai_status_glyph_plain`, `_tmuxai_utf8_locale`, `_tmuxai_fit_width` | Retained, unchanged, still called from the rewritten `render_display` exactly as before (glyph measurement/styling, plain-text budgeting, final pad/truncate safety net) — none of this machinery was specific to the five-column row; it was always column-agnostic. |
| `group_rows` and the Spacer Row mechanism | Accurate when this research was written; **since superseded** (UI defect fix, owner direction, 2026-09-23, `tasks.md` T049). `group_rows`'s Spacer Row was reachable as a selectable, no-pane-behind-it row — a defect distinct from anything FR-003/FR-008 concern — so `group_rows` is deleted and its call removed from `scripts/list-agents.sh`'s pipeline. Grouping itself (the reordering `order_rows` performs) remains live; only the spacer-insertion stage is gone. |
| `summarize_counts` | Retained, fully unchanged — FR-014 (002) is not superseded and nothing about the counts computation touches the columns this feature removes. |
| The border-label mechanism | Removed — the `transform-border-label` bind and the `--border-label` option are gone (Phase 11, T049's implementation as part of the larger UI defect fix authorising `group_rows` deletion, though the border-label removal was separately authorised). |
| The four-candidate assembly / title-path budget split inside `render_display` | **Deleted.** Not a named, separately-tested function — inline logic inside `render_display`'s body — so nothing here is a "function whose test must be removed" in the sense this plan's brief flags; it is simply rewritten. |

**No lib.sh function is deleted by this feature** — true of this feature's own original scope.
**Since superseded**: `group_rows` is later deleted by this same feature's Phase 11 convergence
(`tasks.md` T049), an owner-authorised UI defect fix outside R6's own reasoning above. The only
function whose *tested contract* changes for the reasons R6 itself describes is `render_display`,
and that remains a behaviour change to an existing function, not a removal — covered in R8 below,
which is where this plan's brief's "removing a function means removing its test, which needs the
owner's agreement" concern actually applies, once translated from "function" to the more precise
"tested contract." T049 separately secured that same owner agreement for `group_rows`'s own two
test files.

## R7. New pure functions, and how each is tested with no tmux, fzf, or git reachable

Three additions to `lib.sh`, all pure, all following the file's existing contract:

- **`format_duration SECONDS`** — writes a short human-readable duration ("3s", "1m 12s", "2h
  05m") for FR-008's "how long it has held its current state." Pure arithmetic and string
  formatting on its one integer argument; testable with plain fixture integers (zero, a
  sub-minute value, an exact minute boundary, an hour-plus value, a garbage/non-numeric input
  degrading the same tolerant way `render_display`'s own `WIDTH` argument already does).
- **`parse_git_status`** — reads `git status --porcelain --branch`'s raw text on standard input
  (the one git subcommand `preview.sh` runs, chosen specifically because it reports both the
  branch and every changed path in a single invocation, keeping the rare-but-real git call in R4
  to exactly one subprocess rather than two) and writes `branch\tdirty` to standard output:
  `dirty` is `1` when any line beyond the first `## ...` header is present, `0` otherwise; empty
  or unparseable input (covering both "git is not installed" and "this directory is not a
  repository," which `preview.sh` cannot always tell apart cheaply and does not need to, since
  both produce empty `git status` output) writes an explicit "not available" sentinel rather than
  a blank field, satisfying FR-010 at the formatting layer with no special-casing needed at any
  call site downstream. Testable entirely from recorded fixture text — a clean-repo sample, a
  dirty-repo sample, and empty input — with no real git repository or git binary required to run
  the test.
- **`render_info WIDTH LINES ...`** — the information-area composer, structurally the same shape
  as `render_display`: already-resolved scalar arguments in, one padded/elided/coloured multi-line
  block out, no tmux or git call of its own. Takes every field FR-007 lists (name, session,
  window, pane, working directory, pane title, state, duration, git branch, git dirty flag,
  process id, reported command) as plain arguments, calls `elide_middle` for the working
  directory, `elide_end` for the title/command/branch, `status_render`/`_tmuxai_status_glyph_plain`
  for the state glyph (satisfying FR-018's "identifiable by glyph shape... in both the list and
  the information area"), and `format_duration` for the elapsed-time field. Testable with fixed
  scalar fixtures at both a generous and a narrow `WIDTH`/`LINES`, the same style
  `render-display-extensions.sh` already used for `render_display`'s own narrow-width behaviour.

All three are sourceable and callable with no tmux server, no fzf, and no `git` binary reachable
— `parse_git_status` in particular never invokes `git` itself, only parses text that could have
come from anywhere, which is exactly what keeps it testable without git installed on whatever
machine eventually runs `tests/run.sh`.

## R8. The two existing test files this feature breaks, and why this plan does not touch them

`tests/cases/render-display.sh` and `tests/cases/render-display-extensions.sh` both assert
`render_display`'s *previous* five-column contract, and both would fail, unmodified, the moment
R6's rewrite lands:

- `render-display.sh` asserts `row_a_display_has_title`/`row_b_display_has_title` are `'yes'` —
  that a row's `display` field contains its title text. Under the new contract a list row never
  contains a title at all; this assertion becomes false for every input, not just an edge case.
- `render-display-extensions.sh`'s entire Part A is the column-priority-drop mechanism itself
  (session drops before window:pane, both drop before title/path are ever touched) — the
  mechanism R6 deletes. Its Part B (Spacer Row rendering) is not itself obsolete — a spacer still
  renders as a blank padded line under the new contract, unchanged — but it reuses width values
  (`_pri_width_generous`, `_pri_width_narrowest`) derived from Part A's own binary search over
  `_pri_has_title`/`_pri_has_path`, predicates that would now be false at every width, breaking
  the search's own stated precondition ("PRED is false at LO and true at HI") and so corrupting
  the widths Part B depends on as well. The whole file needs rewriting, not only Part A.

**This plan does not rewrite either file, and does not delete either file.** This project's own
rule is explicit: existing test files are immutable, and any edit to one requires the owner's
explicit confirmation first, obtained separately from this planning pass. This plan's own brief
independently asks for exactly this judgement to be flagged rather than assumed. Recorded here as
a blocking item for whoever implements this feature: before `render_display`'s body is rewritten,
get the owner's agreement on what happens to these two files — most likely, in-place rewrites
asserting the new two-field contract (session-elision priority order, glyph-never-dropped, Spacer
Row behaviour retained) in place of the old five-column assertions, but that is the owner's call
to make, not this plan's to presume.

## R9. `--preview-window right,70%`: an explicit split, reversing 002's own "use fzf's default" call on purpose

002's R4 deliberately left the preview-window split at fzf's own default (`right`, `50%`),
because nothing in that feature's spec fixed a ratio and Simplicity First favoured not adding a
flag no requirement demanded. This feature's own spec does fix a ratio — FR-001's "roughly 30%"
for the list, leaving "roughly 70%" for the region split between the information area and the
preview — so the condition that justified 002's choice no longer holds, and the flag is added:
`--preview-window right,70%`, confirmed valid syntax against the installed fzf's own manual
(R2). This also means `popup.sh`'s pre-fzf first-frame width seed (002's own R4, `research.md`)
must be recomputed for the new ratio: the list's approximate initial width becomes
`popup_width_cols * 30 / 100` (minus the same fzf chrome-overhead deduction already subtracted
before), replacing the previous `/2` halving that assumed a 50/50 split. The same self-correction
002 already relied on — the first `every(1)` reload replaces the guess with fzf's own reported
`$FZF_COLUMNS` within about a second — applies unchanged; only the constant being approximated
changes.

**The 80×15 floor itself is not changed.** Nothing in this feature's measurements or requirements
demands a larger minimum terminal than 001 already established and 002 already reused unmodified
— the list now needs *less* width than before (a glyph, a session name and a short label, instead of up to five fields), and the
information area's own fields are short, single-line values that fit comfortably in the same
floor that already worked when the preview side showed a full combined row of text. What does
need correcting is the floor's *comment* in `popup.sh`, which currently justifies 80×15 by naming
"agent, session, window, pane, title, and path" as the list's own columns — language this feature
makes stale, since none of those are list columns any more. The numeric floor stays; its
rationale text needs rewriting to match, flagged here so an implementer does not skip it as
"just a comment."

## R10. Degenerate cases, and which existing precedent each one reuses rather than invents

Per this plan's brief, each edge case below is resolved by pointing at an existing, already-
measured mechanism in this codebase wherever one applies, not by inventing a new one:

- **Not a git repository, or git unavailable.** `git status --porcelain --branch` produces no
  usable output in either case (a non-repository directory: non-zero exit, no stdout; `git`
  absent from `PATH`: the invocation itself fails). `parse_git_status` (R7) treats empty/
  unparseable input as one case, writing the same "not available" sentinel regardless of which
  underlying reason produced it — satisfying FR-010 without `preview.sh` needing to distinguish
  the two reasons at all.
- **An overlong field.** Working directory: `elide_middle` (root-plus-final-segment, the same
  convention 002 established for paths). Title, reported command, git branch name: `elide_end`
  (keep-the-beginning, the same convention 002 established for titles). No new elision strategy
  is introduced; `render_info` (R7) is where both existing functions gain a second life.
- **The selected pane vanishes between the list being drawn and the preview being rendered.**
  `preview.sh` already has a settled, measured answer for this from 001/002: `tmux
  display-message` against a missing target exits zero with every field expanded empty (so an
  empty `session_name` is the "gone" signal, not exit status), while `tmux capture-pane` against
  a missing target exits non-zero with nothing on stdout. This feature adds a `tmux
  display-message` call to `preview.sh` for the first time (R5); it reuses the exact same
  empty-field signal `popup.sh`'s own jump-time check already established (T030) rather than
  measuring it again, and on that signal both the information area and the preview body are
  replaced by the single "that pane is gone" line, satisfying FR-014's "both... MUST state this
  plainly" in one place rather than two independent checks that could disagree. **NOTE** (Phase 11,
  T049): Spacer Rows (`#spacer:<session>` format) are no longer produced by the pipeline —
  `group_rows` was deleted.
- **A very narrow terminal.** The list side (FR-005, "glyph takes priority over the full session
  name") is R6's rewritten `render_display`: the glyph is reserved first, `elide_end` gets
  whatever is left, down to zero. The information area's own width is bounded the same tolerant
  way `render_display`'s `WIDTH` always has been (R7's `render_info` falls back to a built-in
  default on an absent/non-numeric width, exactly `render_display`'s existing convention) — no
  new fallback mechanism, the same one reused. The information area's *height* budget (roughly
  20% of `$FZF_PREVIEW_LINES`) is not separately floored or truncated by field priority in this
  design: the spec's own Assumptions section already describes the given proportions as
  "approximate targets... not exact arithmetic," which is read here as license to let
  `render_info` simply emit its fixed set of lines and let the preview body underneath receive
  whatever height remains (clamped to zero, never negative) rather than inventing a new,
  spec-undefined priority order for dropping *entire fields* under height pressure the way 002's
  Column Priority Order once did for width. This is a judgement call, recorded as one, not a
  discovered requirement — noted for the owner in "Notes for the owner" below.

**Decided**, per the owner's explicit ruling now recorded in `specs/003-three-pane-layout/spec.md`'s
FR-001 and `tasks.md`'s T030 (Phase 7 convergence): the information area is given whatever height
its content needs, up to the seven lines `render_info` emits, in preference to holding the flat
one-fifth proportion FR-001 originally stated. The evidence the ruling rests on is the measured
field-count shortfall a flat fifth produced: at the popup's own 15-row floor, only two of FR-007's
seven fields fit; five fit at a thirty-row terminal, six at forty. FR-007's requirement that every
listed field be shown was judged to outrank FR-001's proportion, and the departure converges back
to roughly a fifth on its own once the terminal is tall enough (around 35 lines of preview height)
for seven lines to already be about a fifth of the total.

## R11. Testing approach, restated for this feature specifically

Unchanged split from 001/002: pure functions in `lib.sh` are tested by `tests/run.sh` with
neither tmux, fzf, nor (new for this feature) `git` reachable — `parse_git_status` in particular
is designed so that property holds, by never invoking `git` itself. What is not testable this
way, and is enumerated as a live-session-only check in `quickstart.md`: that the memo file (R4)
actually suppresses a repeated `git` call across same-selection reload ticks in a real popup;
that `--preview-window right,80%` actually renders the intended proportions in a real terminal;
that the rule `preview.sh` draws between the information area and the preview body is actually
visible against a real terminal's colours; that a genuinely vanished pane produces the one
combined message in a live session, not just in the isolated `tmux display-message`/
`capture-pane` behaviour already measured; and that the whole popup still refreshes at least once
a second with a realistic pane count once this feature's one new per-tick tmux call and its
memo-gated git call are both in the loop.

## R12. `--preview-window right,80%`: the owner's follow-up widening of the preview by ten points, superseding R9's 70%

R9 fixed the split this feature's spec originally gave — list 30%, region beside it 70% — as an
explicit `--preview-window right,70%`. After that landed, the owner asked directly, outside any
gap review, for the preview to be ten percentage points wider still: list 20%, region beside it
80%. This is recorded here as the owner's own request, not a measurement or a discovered
requirement, per this project's own convention of adding a new decision entry rather than
silently rewriting R9's numbers out from under it.

The change touches exactly the two places R9 already identified as encoding the ratio, and no
others: `scripts/popup.sh`'s `--preview-window` flag itself (`right,70%` → `right,80%`), and the
pre-fzf first-frame width seed, `_tmuxai_initial_list_width`, whose `* 30 / 100` becomes
`* 20 / 100` — the same self-correcting-within-one-tick approximation R9 already established,
now approximating a different ratio again. Nothing else needs to change: the internal
information-area/preview height split within the right-hand region (roughly 20%/80%, R1/R7) is a
different proportion of a different dimension entirely and is untouched by this request, despite
the coincidence that the list's new width share and that unrelated height share are now both
"roughly 20%." `scripts/preview.sh` derives its own dimensions at runtime from
`$FZF_PREVIEW_LINES`/`$FZF_PREVIEW_COLUMNS` (R2) rather than encoding either split itself, so it
needs no change either.

`spec.md`'s FR-001 and Assumptions, `data-model.md`'s Layout Region entity, and
`contracts/interfaces.md` section 2 are updated in place to describe 20/80 as the current split,
since each of those documents states the ratio as a present-tense fact about what the popup does
— unlike this decision log, where R9 is left exactly as it was written, a true record of what was
decided at that point, with this entry recording the later change instead of overwriting it.

## Notes for the owner

Three things above are recorded as decisions this document made or judgement calls it took,
rather than facts it discovered, worth the owner's attention specifically because each resolves a
tension rather than reports a measurement:

1. **R4**: a second small cache file (`git-status.tsv`) is added, where 002 previously avoided
   a second file for a similar-looking need. The two situations are argued above to be materially
   different (single-writer-per-file here versus a genuine cross-process race if merged), but the
   owner may weigh the "one file" reading of the constitution more strictly than this plan does;
   reversing this is a small, contained change if so. **Decided**: allowed, for the reason argued
   above — `state.tsv` and `git-status.tsv` have different writers on different schedules, so
   folding the memo into `state.tsv` would create a genuine race, not merely be untidy, which is
   why this case is decided differently from 002's own deliberate single-file choice. (This
   single-file-versus-two-file reasoning is unaffected by what field the memo is keyed on; see
   R4's own since-superseded note, above, for the later correction to that separate detail.)
2. **R8**: `render_display`'s existing two test files will fail, unmodified, once this feature's
   rewrite lands, and this plan deliberately does not touch either file — that decision needs the
   owner's explicit sign-off before an implementation pass proceeds, per this project's own rule
   that existing tests are immutable without it. **Decided**: authorised. Both files are rewritten
   in place, re-pointing their assertions at the contract that now holds rather than being
   discarded wholesale — the Spacer Row case, the no-severed-escape checks and the styling-closed
   checks all carry over unchanged. This authorisation is scoped to exactly these two files and to
   this rewrite.
3. **R10**'s last bullet: the information area's height is allowed to simply take however many
   lines its fixed field set needs, with the preview body receiving whatever remains (possibly
   very little, on an extremely short terminal at the 15-row floor), rather than this design
   inventing a new field-priority-drop order the spec itself does not define. If the owner would
   rather the information area degrade by dropping specific fields under height pressure the way
   the old list once dropped columns under width pressure, that is a small addition to
   `render_info`'s own contract, not a redesign of anything else in this plan. **Decided**: the
   flat one-fifth proportion is abandoned in favour of showing every FR-007 field, per the
   measured field-count shortfall recorded above and in `spec.md`'s FR-001 — field completeness
   outranks the proportion, not the other way around.
