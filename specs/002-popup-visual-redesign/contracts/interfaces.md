# Interface Contracts: Popup Visual Redesign

This extends `specs/001-agent-status-popup/contracts/interfaces.md`, which remains the contract
for everything it already covers. Nothing below removes or narrows a guarantee that document
makes; it adds what this feature changes. No file is added and no file is removed — this
feature's whole footprint is inside `scripts/lib.sh`, `scripts/list-agents.sh` and
`scripts/popup.sh`. `scripts/preview.sh` and `tmuxai.tmux`/`uninstall.tmux` are untouched, and
their contracts stand exactly as 001 recorded them.

## 1. The lister — `scripts/list-agents.sh`

Everything in 001's section 2 still holds: still re-run every tick, still fast, still never
blocks, still exit-zero on an empty inventory, still reads no process table and sends nothing
to any pane. What changes:

- **Input**: one optional argument, a target list width in terminal cells. When present and a
  positive integer, it bounds `render_display`'s column budget for this run. When absent, or
  not a positive integer, a built-in fallback width is used — this is deliberately tolerant
  rather than an error, since the very first pre-fzf invocation and every subsequent
  `every(1)` reload both call this same script with different sourcing of that number
  (`popup.sh`'s own approximation for the first call; `$FZF_COLUMNS` for every reload after
  fzf has started, per research.md R4).
- **Output**: the same tab-separated stream as before, reshaped. Each Agent Instance still
  produces one row and each Session Group boundary after the first now also produces one
  Spacer Row (data-model.md), but every row this script emits is now exactly two tab-separated
  fields — `pane_ref`, `display` — not eight. The eight-field shape `render_row` produces is
  still used internally, between `order_rows` and `render_display`; it never reaches this
  script's own standard output any more.
- **Side effects, one addition**: the cache file it already rewrote every tick (001, unchanged
  in every other respect) now gains one prepended metadata line,
  `#counts\t<n_working>\t<n_waiting>`, computed from the same classification this script
  already performed for the rows themselves — no additional `tmux capture-pane` call, per
  research.md R10.
- **Row order**: unchanged — grouped by session, ordered by window and pane within a session —
  except that a Spacer Row now sits immediately before the first row of every session after the
  first, which is where FR-008's grouping actually lives in the output.
  **SUPERSEDED** (owner decision, 2026-11-06, `specs/003-three-pane-layout/spec.md` FR-003 as amended 2026-11-06): the Spacer Row is gone (see 003's section 3, `group_rows`), and rows are no longer grouped by session. They are ordered by project name, then git branch, then window and pane numerically, and the session name is no longer shown in any row.

## 2. The popup — `scripts/popup.sh`

Everything in 001's section 4 holds for the precondition checks, invoking-client recording,
confirmation/dismissal handling, and jump sequence — none of that changes. What changes is the
fzf invocation itself and what happens right before a confirmed selection is acted on:

- **Width**: before the first `list-agents.sh` call, computes an approximate list-section width
  from the invoking client's already-queried dimensions (the same query 001 already performs
  for the 80×15 floor check), the popup's own width percentage, and an assumed 50/50 preview
  split, then passes it as `list-agents.sh`'s argument. This seeds the first frame only; see
  research.md R4 for why this is knowingly approximate and self-correcting within one tick.
- **`--ansi`**: added. Required for fzf to interpret the status glyph's embedded SGR codes
  rather than display them as literal bytes (research.md R1, R9).
- **`--highlight-line`**: added. Satisfies FR-007 — the confirmed-current row is highlighted
  across its full width, not only its text — using the option fzf itself provides for exactly
  this, with no caveat attached (research.md R7).
- **`--color=…`**: added, naming every touched role against the sixteen base ANSI colours or
  the default value (`-1`) only, never a fixed value — `fg+:-1`, `hl+:-1` and `gutter:-1` so
  the embedded per-row status colour and blank-Spacer-Row gutter are not overwritten by fzf's
  own current-line styling; `bg+` left at a named colour so the selection highlight from
  `--highlight-line` stays visible (research.md R2). **SUPERSEDED** (owner direction,
  `specs/003-three-pane-layout/tasks.md` T058, `scripts/popup.sh`'s own "OWNER'S PERSONAL FZF
  CONFIGURATION" comment): this `--color` spec is since replaced wholesale by the owner's own
  personal fzf colour configuration, reproduced verbatim rather than restricted to the sixteen
  base ANSI colours and `-1` — `fg`, `hl`, `fg+`, `bg+`, `info`, `prompt`, `spinner`, `pointer`,
  `marker` and `header` are now fixed hex values from the owner's own theme, not derived from the
  terminal's palette at all. Only `gutter` and `border` remain at `-1` (terminal default), kept
  because fzf's own built-in fallback for an unset role does not track the terminal's theme
  either (`scripts/popup.sh`'s own comment has the full role-by-role account). "Never a fixed
  value" no longer holds for most of the roles this bullet lists; `plan.md`'s own Constitution
  Check records this same reversal.
- **`--border`**: added, so fzf draws its own border rather than deferring to tmux's native
  popup border. This is the one place this feature deliberately diverges from what the given
  research called out as available (`border-native`) — recorded and justified in research.md
  R3, not silently substituted. **SUPERSEDED** (UI defect fix, owner direction, 2026-09-23):
  the `--border` flag is removed in `specs/003-three-pane-layout`, replaced by tmux's own
  native border, after the fzf-drawn border produced a visible flash when the popup opened.
  The border now inherits the user's `popup-border-style` setting rather than being drawn
  by fzf.
- **`--border-label` / `transform-border-label`**: `--border-label` is given an initial value
  computed from the same pre-fetch `list-agents.sh` call 001 already makes for the "no agents
  running" check, read back from the cache file's new `#counts` line. The `every(1)` bind is
  extended from a single `reload-sync` action to `reload-sync(…)+transform-border-label(…)`,
  the second reading the same cache file's first line after the first action has finished
  rewriting it (chained actions run in sequence; `reload-sync`'s own synchronous nature is what
  guarantees the ordering, per research.md R10). Satisfies FR-014. **SUPERSEDED** (owner direction,
  following an owner-reported flicker, `specs/003-three-pane-layout/tasks.md` T054): both
  `--border-label` and the `transform-border-label` bind are removed entirely in
  `specs/003-three-pane-layout` rather than fixed — the label flickered visibly in use and the
  owner authorised removing it outright. `summarize_counts` itself is retained (its result is
  simply unused now), but nothing in `scripts/popup.sh` reads it any more.
- **`--preview-window hidden` removed**: the preview is now visible from the moment the popup
  opens, satisfying FR-005/FR-006. The existing `f2`/`ctrl-/` toggle bind is unchanged and still
  gives the list full width on request — removing only the initial `hidden` state.
- **The every(1) reload command**: extended to pass `$FZF_COLUMNS` (unquoted so the shell fzf
  runs the reload through expands it at that shell's own runtime, not at `popup.sh`'s own
  construction time — an escaping detail worth stating explicitly, since `${script_dir_q}` in
  the same bind string is deliberately expanded early, by `popup.sh` itself, while
  `$FZF_COLUMNS` deliberately is not) as `list-agents.sh`'s width argument on every tick.
  **SUPERSEDED** (regression fix, code review 2026-09-23): fzf's `$FZF_COLUMNS` reports the
  whole finder width including the preview panel, not the list column width alone, making
  the width argument incorrect. The reload no longer passes a width argument at all;
  `scripts/list-agents.sh` now resolves the list column width itself via `list_column_width`,
  consulting both `$FZF_COLUMNS` and `$FZF_PREVIEW_COLUMNS` to compute the correct width.
- **Selection guard, one addition before the existing pane-lookup**: if the confirmed
  selection's first field begins with `#` (a Spacer Row), `popup.sh` exits zero having changed
  nothing, exactly as an ordinary dismissal does — before the existing `tmux display-message`
  lookup ever runs, so a spacer never produces the "that pane is gone" message a real vanished
  pane would. **SUPERSEDED** (UI defect fix, owner direction,
  `specs/003-three-pane-layout/tasks.md` T049): `group_rows`, the only source of a Spacer Row, is
  deleted in `specs/003-three-pane-layout`, and with no Spacer Row ever produced there is nothing
  left for this guard to catch — it is removed from `scripts/popup.sh` along with `group_rows`
  itself.

Preconditions, the 80×15 minimum, and FR-011/FR-012's dismissal and vanished-pane handling are
all otherwise exactly as 001 documented them. The defensive switch sequence is **SUPERSEDED**
(security review, 2026-09-23) in `specs/003-three-pane-layout`: the original three-step sequence
(switch session, select window, select pane) is replaced by a one-hop switch using the pane
reference as the target, eliminating a parsing ambiguity when a session name contains a colon.

## 3. The pure functions — `scripts/lib.sh`

001's section 5 contract — sourceable with no side effects, no tmux command at load time, every
function a text transformation — is unchanged and covers every new function below as well as
the Recognised Agent Set and every function 001 already added. New in this feature:

- **`cell_width STR`** — writes the character count of `STR` to standard output. A thin, named
  wrapper around `${#STR}`, given its own name specifically so every alignment and elision
  calculation in this feature goes through one place, and so its documented limitation (single
  terminal cell assumed per character; not true for CJK or emoji, research.md R5) lives in one
  place too rather than being re-stated at every call site.
- **`elide_middle STR MAXLEN`** — writes `STR` to standard output unchanged if
  `cell_width STR` is at most `MAXLEN`; otherwise writes a shortened form that keeps `STR`'s
  leading portion and its final path segment (the text after its last `/`), joined by a single
  ellipsis character, fitted to `MAXLEN`. If the final segment alone, plus the ellipsis, still
  exceeds `MAXLEN`, the final segment itself is shortened from its own start rather than
  dropped. Implements FR-012.
- **`elide_end STR MAXLEN`** — writes `STR` unchanged if it already fits `MAXLEN`; otherwise
  writes `STR`'s leading `MAXLEN`-minus-ellipsis characters followed by a single ellipsis
  character. Implements FR-013.
- **`status_render STATE`** — writes the ANSI-wrapped (or, under a non-UTF-8 locale, unwrapped
  ASCII) glyph for `STATE`, consulting the Status Role table (data-model.md) and resetting SGR
  state at the end of what it writes so colour never bleeds into text written after it. Reads
  `NO_COLOR` and the active locale's charmap as its only inputs beyond its argument — an
  intentional, documented exception to "text in through standard input or arguments" (contract
  section 5, 001), kept testable because both are ordinary environment state a test case can
  set before sourcing `lib.sh`, with no tmux or fzf involved either way (research.md R11).
- **`group_rows`** — reads zero or more already-`order_rows`-ordered eight-field rows on
  standard input and writes them back out, unchanged, with one Spacer Row (data-model.md)
  inserted immediately before the first row of every Session Group after the first. Implements
  FR-008. **SUPERSEDED** (UI defect fix, owner direction, 2026-09-23,
  `specs/003-three-pane-layout/tasks.md` T049): deleted entirely, along with its call in
  `scripts/list-agents.sh`'s pipeline. Its Spacer Row's `pane_ref` field
  (`#spacer:<session>`) was non-empty, so it survived `filter_valid_rows` and became a genuine,
  selectable list entry with no real pane behind it — selecting one produced "tmuxai: that pane
  is gone." With no spacer to insert, this function had no remaining purpose.
- **`render_display WIDTH`** — reads eight-field rows (both ordinary Agent Instance rows and
  Spacer Rows) on standard input, one per line, and writes exactly two tab-separated fields per
  line — `pane_ref`, `display` — applying Column Priority Order, `elide_middle`, `elide_end`
  and `status_render` to fit the row within `WIDTH` cells. A Spacer Row's `display` is a blank
  line padded to `WIDTH`. This is the only function in this feature that emits ANSI codes into
  a row, and it is the last stage of the pipeline before fzf ever sees the output — nothing
  downstream of it re-splits or re-sorts what it produces (research.md R9). Implements
  FR-006, FR-009 through FR-013, and FR-016.
- **`summarize_counts`** — reads eight-field rows (Agent Instance rows only; a caller passes
  rows before `group_rows` has inserted any Spacer Row, since a spacer carries no state to
  count) on standard input and writes one line,
  `#counts\t<n_working>\t<n_waiting>`, ready to be prepended to the cache file unchanged.
  Implements the data half of FR-014; the display half is `popup.sh`'s
  `transform-border-label` bind (section 2, above). **SUPERSEDED** (owner direction,
  `specs/003-three-pane-layout/tasks.md` T049/T054): `group_rows` is deleted, so no caller needs
  to pass rows "before" a Spacer Row is inserted any more — every row this function sees is
  already a plain Agent Instance row, unconditionally. Separately, `popup.sh`'s
  `transform-border-label` bind, named above as the display half of FR-014, is also removed
  (section 2, above); `summarize_counts` itself is unchanged and its result is still written to
  the cache file every tick, but nothing reads it for display any more.

`read_cache` (001, unchanged in every other respect) gains one guard clause: a line whose first
tab-separated field begins with `#` is treated as metadata, not a pane record, and is skipped —
exactly like an already-tolerated unparseable line, never an error. `write_cache`,
`filter_valid_rows`, `render_row`, `order_rows`, `waiting_matched` and `classify_state` are
byte-for-byte unchanged; every existing test case in `tests/cases/` continues to exercise
exactly the behaviour it already exercised, since none of those functions' inputs or outputs
change and no realistic fixture could contain a `pane_ref` beginning with `#` to begin with.

## 4. Cache file

001's section 6 contract holds for every per-pane record it already describes. Extended:

- **Format, one addition**: the first line of the file, when the file is non-empty, is
  `#counts\t<n_working>\t<n_waiting>` — two non-negative integers, the count of Agent Instance
  rows currently classified `working` and `waiting` respectively. Written by `list-agents.sh`,
  produced by `summarize_counts`, consumed only by `popup.sh`'s `transform-border-label` bind
  command, a plain local read with no tmux call.
- **Still written in full on each tick; never appended to.** The `#counts` line is rewritten
  every tick along with every per-pane record, by the same `write_cache` call, unchanged.
- **Still safe to delete at any moment.** A missing `#counts` line degrades exactly like a
  missing per-pane record already does: the border label falls back to its built-in "no data
  yet" text for at most one tick before the next `every(1)` reload supplies a fresh one.

**SUPERSEDED** (owner direction, following an owner-reported flicker, `specs/003-three-pane-
layout/tasks.md` T054): the `transform-border-label` bind this section's first bullet names as
the `#counts` line's only reader is removed entirely in `specs/003-three-pane-layout`, along with
`--border-label` itself — see section 2's own `--border-label`/`transform-border-label` entry,
above, for the full account. `summarize_counts` still runs and the `#counts` line is still
written every tick exactly as described above; nothing in `scripts/popup.sh` reads it any more,
so the "falls back to its built-in 'no data yet' text" bullet above no longer describes anything
the user can observe.

## 5. tmux commands issued

001's section 7 list is unchanged — this feature issues no tmux command 001 did not already
issue, and issues none of its own. Every new behaviour above is either a pure text
transformation (`scripts/lib.sh`) or an fzf invocation flag/bind (`scripts/popup.sh`); nothing
new is added to the set of tmux commands a reviewer should expect to find in this plugin.

## 6. Options

001's section 8 is unchanged. No option is added, renamed or removed by this feature — the
status glyphs, colours, column priority order, elision behaviour, grouping, and border-label
text are all fixed in `scripts/lib.sh` and `scripts/popup.sh`, per Principle I and the spec's
own Assumptions ("No user-facing configuration surface for colours, glyphs, or layout is
introduced by this feature").
