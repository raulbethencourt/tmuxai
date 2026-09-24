# Phase 0 Research: Popup Visual Redesign

Some of what follows was supplied already-verified when this slice began — fzf's row-layout
model, its colour-role override mechanism, the character-vs-cell measurement gap, and the
preview-always-visible reversal of FR-010 from `specs/001-agent-status-popup/spec.md`. Those
are recorded below with their rationale, not re-derived. Everything else was checked directly
against this repository's own installed tools — tmux 3.7b, fzf 0.74.2, both already the
versions 001 measured against — because two of the decisions below turn on behaviour that
looked reasonable on paper and was not what the live server actually does.

## R1. fzf draws no columns; the display field is fully pre-rendered

**Given.** fzf performs no column layout at all: every row it shows is a literal string.
Padding, truncation and inter-field spacing must all be finished before the row reaches fzf.
Per-row colour cannot come from fzf's own `--color` roles, because those are tied to cursor
position or match state, not to a row's own data — it must be ANSI escape codes embedded in
the row text, read back with `--ansi`.

**Decision**: collapse the row fzf is handed down to exactly two tab-separated fields —
`pane_ref` (hidden identity, unchanged from 001) and `display` (one fully finished string:
glyph, colour, elision, padding, everything) — rather than keep 001's eight loosely-delimited
fields and lean on `--with-nth` to select which of them show. `--with-nth 2` then shows only
the second field; `--delimiter '\t'` remains the same as 001.

**Rationale**: 001's eight-field row relied on fzf joining several tab-delimited fields for
display, which was tolerable when nothing needed per-field alignment. It is not tolerable now:
alignment, elision and colour all need the whole row considered together, in one place, once.
A single pre-rendered field also makes the new rendering stage everything after `order_rows`
in the existing pipeline, not a rewrite of what already works.

**Verified**: `--ansi` is present in the installed fzf (`fzf --help`), and a piped, non-`--ansi`
`fzf --filter` reproduces 001's own documented finding that a confirmed selection returns the
*raw* delimited line regardless of `--with-nth` — confirmed again here, not re-derived, because
it is exactly what lets `cut -f1` on the selection keep working unchanged.

## R2. fzf's own colour scheme does not satisfy FR-003; an explicit `--color` spec does

**SINCE SUPERSEDED** (owner direction, 2026-09-24, `scripts/popup.sh`'s own "OWNER'S PERSONAL FZF
CONFIGURATION" comment): the sixteen-named-colours-or-`-1`-only constraint decided below no
longer holds as shipped. The owner supplied their own personal fzf colour configuration — the
same one already used everywhere else they run fzf — and directed that it be reproduced exactly,
so the popup matches that existing configuration; matching it exactly was the point of the later
direction, and it outranks the constraint this section originally argued for. Several roles
(`fg`, `hl`, `fg+`, `bg+`, `hl+`, `header`, `info`, `prompt`, `spinner`, `pointer`, `marker`) are
now set to the owner's own explicit colour values rather than the sixteen base ANSI colours or
`-1`. `gutter` and `border` are the two roles this plugin still controls for FR-003's own
reasoning (the owner's theme does not name either) and remain at `-1`, unaffected. The reasoning
below is left as originally written, since it was correct for the requirement as it stood when
this research was done.

**Decision**: pass an explicit `--color` spec to fzf naming only the sixteen base ANSI colours
and the default value (`-1`) for every role touched, rather than relying on fzf's built-in
scheme.

**Rationale**: fzf's own manual states its base colour scheme defaults to `dark` "on a
256-color terminal, otherwise base16." The `dark` scheme is a fixed set of 256-colour indices —
specific palette entries, not references to the user's sixteen configured slots. On any modern
256-colour terminal (the common case), fzf's own chrome would therefore not track the user's
theme at all, which is exactly what FR-003 forbids. This was not given; it followed directly
from reading fzf's own `--color` documentation, and it means the plugin cannot simply leave
`--color` unset and call FR-003 satisfied by inheritance — the redesign must name every role it
touches (`fg`, `bg`, `fg+`, `bg+`, `hl+`, `border`, `label`, `header`, `footer`, `gutter`)
explicitly against the sixteen named colours or `-1`, never a hex or 256-index value.

**Also decided here, per the given research on colour-role overriding**: `fg+` and `hl+` (the
current-line text colour and the current-line match-highlight colour) are set to `-1` so
fzf's own current-row styling does not overwrite the embedded per-row status colour when a row
is selected or matched; `gutter` is likewise set to `-1` so the blank single-line gutter strip
a spacer row would otherwise paint does not appear as a stray coloured bar. `bg+` is left at a
named colour (not `-1`) deliberately — it is what makes the selection highlight in FR-007
visible at all; forcing it to `-1` would remove the highlight bar entirely.

## R3. The border: fzf-drawn, not native, because FR-014's label depends on a global tmux setting this server has off

**SINCE SUPERSEDED** (UI defect fix, owner direction, 2026-09-23,
`specs/003-three-pane-layout/tasks.md` T058): the decision below produced a visible flash on
every popup open — tmux's own native border appeared first, then was immediately replaced by
fzf's drawn border once fzf finished starting. `--border` is removed and tmux's native popup
border is used instead; the border's colour is now whatever `popup-border-style` gives it, not
this feature's `--color=border` role. This also removed the very capability (a fzf-drawn border
with a guaranteed-visible label) this section argues for below; see R10's own superseded note for
what happened to the label itself. The reasoning below is left as originally written, since it
was accurate when made and is what actually drove the design this fix later reversed.

**Given**: fzf on tmux ≥3.7 uses the multiplexer's own popup border by default (`border-native`
is implied unless a `--border` style is explicitly given), which is the option that inherits
the user's own tmux border styling — the mechanism User Story 5 is asking for.

**Measured, and this is the finding that overrides the given default**: fzf's own manual states
that a border-label on a native tmux border "is displayed if `pane-border-status` is enabled in
tmux." Queried directly against this repository's own tmux server:

```
$ tmux show-options -g pane-border-status
pane-border-status off
```

`off` is tmux's own out-of-the-box default, and it is what this server — the one this plugin
targets under Principle V's single-user scope — is actually running. FR-014 says the border
MUST carry the live working/waiting count; on this server, a native border with a label would
render no label at all, silently failing FR-014 while looking correct in every other respect.

**Decision**: pass `--border` explicitly, so fzf draws its own border rather than the native
tmux one. This trades away automatic inheritance of the tmux popup's own border style
(`popup-border-style`, separately confirmed present and distinct from `pane-border-status` on
this server) for a border whose label is guaranteed visible regardless of the user's
`pane-border-status` setting. The border's own colour is still drawn from the terminal's named
16-colour palette via the `--color` spec in R2, so FR-003 still holds for the border's colour —
only the literal "shares tmux's own popup border pixels" ideal from User Story 5 is given up,
in favour of FR-014, which is phrased as a MUST with no such conditional.

**This is a real, unresolved tension between two parts of the spec, not a manufactured one**:
User Story 5 wants the native border; FR-014 needs a label that native border cannot be
guaranteed to show without a tmux setting this plugin does not control and has no mandate to
change. It is resolved above in favour of the harder requirement (a MUST beats a story's
framing device), and is called out explicitly in this document's own terms rather than folded
silently into the design, because the owner may weigh the trade differently.

## R4. Preview always on: reuse fzf's default split, and read its live width back rather than guess it

**Given**: FR-005 supersedes 001's FR-010; the preview must be visible on open, the toggle key
(`f2` / `ctrl-/`, unchanged) must still give the list full width on request, and the list and
preview share the popup's available width per FR-006.

**Decision**: keep fzf's own default preview-window layout (`right`, `50%`) rather than
specifying a custom split. No convention fixes the ratio (spec Assumptions say so explicitly),
and Simplicity First favours the option with fewer moving parts when both work — a bespoke
ratio is not justified by anything measured so far. The only change from 001 is removing
`--preview-window hidden`, so the preview starts open; the existing toggle bind is untouched.

**Decision, and this is the piece that makes width-aware layout possible without guessing**:
have `list-agents.sh` read `$FZF_COLUMNS` when it is set, and pass it through as the target
list width for row rendering. fzf's own manual documents `FZF_COLUMNS` as exported to every
child process fzf spawns — reload commands included, not only the preview command — giving
"the exact size" of fzf's own list section, which already accounts for whatever the preview
window is currently taking (`FZF_PREVIEW_COLUMNS` is a distinct, separately-documented
variable for the preview's own width). This means the row layout automatically adapts when the
user toggles the preview open or closed, with no code in this plugin that has to know the
toggle state exists — the same `$FZF_COLUMNS` read happens either way.

**SUPERSEDED — the claim above about what `$FZF_COLUMNS` reports is wrong** (regression fix,
code review, 2026-09-23; `contracts/interfaces.md` section 2 records the same correction): fzf's
manual actually states `$FZF_COLUMNS` is "the number of columns fzf takes up excluding padding
and margin" — the *whole* finder, preview window included, not the list section alone, and
MEASURED directly not to change at all when the preview is toggled off. Left uncorrected, the row
handed to fzf was always padded wider than the list column actually has, so this feature's own
eliding never triggered and fzf hard-truncated the row instead, defeating FR-012/FR-013's
shortening indicator. Fixed by no longer computing the width from `$FZF_COLUMNS` alone in
`popup.sh`'s reload bind at all: `list-agents.sh`, called with no width argument, now resolves the
real list-column width itself from both `$FZF_COLUMNS` and `$FZF_PREVIEW_COLUMNS` via
`list_column_width` (`scripts/lib.sh`, new) — this is what actually gives the automatic-adaptation
property this paragraph claims for the wrong mechanism.

**The one gap this leaves, and the chosen way to live with it**: the very first frame, printed
to fzf's standard input before fzf itself has started, cannot read `$FZF_COLUMNS` — it does not
exist yet. `popup.sh` already queries the invoking client's own width for its 80×15 floor
check (unchanged from 001); that same figure, halved and reduced for fzf's own chrome, seeds
the first paint's width. The `every(1)` reload — already required by FR-018 for state, now also
supplying a possibly-more-accurate width — corrects the layout within one second, exactly the
same self-correcting-within-a-tick pattern 001's R8 already established for a lost cache file.
An alternative was considered and rejected: binding `start:reload-sync` so fzf's own first
layout pass supplies the real `$FZF_COLUMNS` before anything is ever drawn with a guess. It
would remove the one-tick approximation entirely, at the cost of one more bind clause and one
more thing to reason about. Given the every(1) correction already exists for another reason and
already makes the imprecision self-correcting and brief, Simplicity First's "fewer moving
parts, both work" tie-breaker favours not adding it. This is a judgement call, not a certainty,
and revisiting it is a one-line change if a live session shows the first-frame flash to be more
noticeable than expected.

**Confirmed against fzf's own upstream changelog (T001, tasks.md)**: checked directly against
fzf's own release history rather than only the installed manual page. `$FZF_COLUMNS` exported to
child processes, reload commands included, was introduced in fzf 0.46.0; `transform-border-label`
(R7, R10) was introduced in fzf 0.37.0. Both therefore predate the plugin's documented 0.73.0
floor comfortably — that floor is set by a different feature this design already depends on, the
timer-driven `every(N)` bind event the once-per-second refresh uses, which is itself what
introduced the 0.73.0 requirement (`specs/001-agent-status-popup/quickstart.md`). The documented
minimum is correct as it stands and this feature does not raise it.

## R5. Column alignment: character count, honestly not cell width

**Given**: bash's `${#string}` counts characters, not bytes, under a UTF-8 locale — this
already fixes the realistic case, a title containing an accented or non-Latin character. It
does not know that some characters render in two terminal cells: three CJK characters report
`3` where six cells are actually drawn; an emoji reports `1` where two cells are used. No
dependency is added to chase real cell width — mature tools in other languages only
approximate this too, and Principle III forbids adding one for it.

**Decision**: a `cell_width` function wraps `${#string}` as the plugin's one and only text
measurement primitive, and every alignment and elision calculation in this feature uses it.

**The consequence for SC-005, stated plainly rather than glossed over**: SC-005 asks that "no
row's text overruns or misaligns its column, including for entries containing … wide-display
characters." Given the character-count measurement above, a row containing a wide character
will under-count its own true width by the number of wide characters it holds, so its own
padding will fall short by that many cells, and later columns in that specific row will sit
that many cells to the left of where an identical row without a wide character would place
them. The row remains internally coherent — its own fields still appear in the same relative
order — but it will not always align, cell for cell, against every other row, which is what
SC-005's literal text asks for. This is a genuine, spec-level tension between a Success
Criterion and Principle III's dependency ban, inherited from the given research rather than
introduced by this design, and it is flagged here rather than quietly satisfied by asserting
something not actually true. See "Notes for the owner" at the end of this document.

**One thing this measurement choice buys for free**: because both the Unicode glyph set and
its ASCII fallback (R6) are chosen to be single-cell characters, the status glyph's own column
never contributes to this imprecision — it is always exactly one cell, regardless of which
glyph set is active, so glyph selection and the width-budget arithmetic are fully independent
of each other.

## R6. Status roles: shape first, then colour, and no font dependency to get there

**Decision**: three status roles, one row-state each, defined once in `scripts/lib.sh`
alongside the existing Recognised Agent Set:

| State | Glyph | ASCII fallback | Colour role |
|---|---|---|---|
| working | `▶` | `>` | `cyan` |
| waiting | `◆` | `?` | `yellow` |
| done | `○` | `.` | none — dim attribute only, no explicit colour |

**Rationale for the shapes**: a filled/directional mark for the state producing output, a
distinct four-sided mark for the state blocked asking a question, and a hollow/outline mark for
the state at rest — three shapes that read as different silhouettes even with colour entirely
absent, satisfying FR-001 and the third acceptance scenario of Story 1 without relying on
colour to do any of the distinguishing work.

**Rationale for the colours, and for FR-002 specifically**: rather than reason case by case
about which pairs of roles would or would not end up relying on red versus green as their only
difference, this design does not use red or green for any status role at all. `cyan` and
`yellow` are both named ANSI colours, both drawn from the terminal's own sixteen configured
slots (FR-003), and visually distinct from each other and from the neutral, uncoloured `done`
role. `done` uses the `dim` SGR attribute with no colour override at all — `dim` is an
intensity attribute, not a colour, so it is trivially terminal-palette-relative by construction
and needs no colour name of its own.

**Rationale for sidestepping font detection rather than attempting it**: the spec's edge case
about decorative glyphs failing to render is really two different risks folded into one
sentence — a non-UTF-8 locale, where multi-byte glyph bytes render as mojibake, and a font that
lacks the specific glyphs used, where they render as a missing-character box. Detecting
installed font coverage from a shell script, without a new dependency, is not practically
possible, and Principle III forbids adding one to attempt it. The glyphs chosen above are not
avoided; they are chosen from it specifically because they are not: `▶` (U+25B6), `◆` (U+25C6)
and `○` (U+25CB) are in the Geometric Shapes block, part of Unicode since version 1.1 and
rendered by essentially every general-purpose monospace font — unlike the Private-Use-Area
icons a Nerd Font patch supplies, which are exactly the glyphs that go missing on a terminal
without that patch. Choosing ordinary Unicode symbols over Nerd Font icons removes the font
-coverage risk from the design rather than adding machinery to detect and route around it. What
remains, and is genuinely detectable without a new dependency, is the locale-encoding risk:
`status_render` checks whether the active locale reports a UTF-8 charmap and substitutes the
ASCII fallback column above when it does not. FR-010's "documented plain-symbol fallback" is
satisfied by that table; "the layout MUST NOT depend on a decorative glyph rendering correctly"
is satisfied by both glyph sets being single-cell, per R5.

**Spec's own assumption, restated as a boundary, not relaxed**: the spec's own Assumptions
section records that the owner runs a terminal with a Nerd Font installed and that "other users
… may not." This design does not depend on that font at all, for either owner or any other
user, which is a stronger guarantee than the spec asked for and was reached by choosing
different glyphs rather than by adding detection logic.

## R7. Session grouping: rows the plugin emits itself, not fzf's `--gap`

**SINCE SUPERSEDED** (UI defect fix, owner direction, 2026-09-23,
`specs/003-three-pane-layout/tasks.md` T049): the `group_rows` decision below was reachable as a
defect — its Spacer Row's `pane_ref` field (`#spacer:<session>`) was non-empty, so it survived
`filter_valid_rows` and became a genuine, selectable list entry with no real pane behind it,
producing "tmuxai: that pane is gone" when selected. `group_rows` is deleted entirely rather than
patched; nothing in this codebase produces a Spacer Row any more, and the list no longer shows
any visible separator between sessions. The reasoning below (why `--gap` does not fit, and the
spacer-row design it led to) is left as originally written, since it was accurate when made.

**Given, verified against the installed fzf**: `--gap[=N]` and `--highlight-line` both exist in
0.74.2 (`fzf --help`), comfortably inside the established 0.73.0 floor.

**Checked directly, and this is what actually decided the design below**: `--gap` renders a
blank display line after every Nth item, unconditionally, with no awareness of the input's own
content — it is a fixed-interval rendering option, not a group boundary detector. Confirmed by
piping alternating real and blank input lines through `fzf --gap --filter=""`: fzf treated the
blank line as an ordinary matching item, not as a recognised separator. Session groups in this
plugin vary in size, so a single fixed `N` cannot mark a group boundary; `--gap` is not usable
for FR-008 as given, only as a flat, content-blind spacing rule that would not track sessions at
all.

**Decision**: the lister emits its own spacer rows. A new pure function, `group_rows`, reads
the already-`order_rows`-sorted eight-field rows and inserts one synthetic row immediately
before the first row of every session group after the first, so that FR-008's spacing is a
property of the row stream itself rather than of fzf's rendering. A spacer row's `pane_ref`
field is `#spacer:<session>` — never a real pane reference, since tmux's own `#{pane_id}`
format always begins with `%` — so it is visually and programmatically indistinguishable from
nothing to select, and uniquely identifies which boundary it marks, which keeps `--track`'s
cursor-identity behaviour well defined if the cursor happens to be resting on a spacer at
reload time, rather than colliding every spacer onto one shared empty identity.

**`--highlight-line` is used as given** — it genuinely does what FR-007 needs, confirmed
directly in fzf's own `--help` text ("Highlight the whole current line"), with no caveat
attached the way `--gap` had. It is the one piece of the given research that needed no further
checking here.

**Consequence worth stating plainly**: grouping (Story 4) costs one vertical line per session
boundary, not any horizontal width, and remains fully intact even when the session-name text
column is the first one dropped under width pressure (R8) — the two mechanisms both concern
"session" but serve different requirements, and dropping one does not defeat the other.

## R8. Column priority order

**SUPERSEDED outright, not merely adjusted** (`specs/003-three-pane-layout/spec.md` FR-003,
`specs/003-three-pane-layout/research.md` R6): a list row now shows exactly the status glyph and
the (possibly elided) session name, never title, path, or the window:pane locator, regardless of
width. The drop order and worked example below describe a ranking `render_display` no longer
applies at all — title, path and window:pane are never assembled into the list's `display` field
in the first place any more, so there is nothing left for a priority order to rank between for
those two. Left as originally written, since it was accurate when made; see
`specs/003-three-pane-layout/data-model.md`'s "Column Priority Order (002, retired)" for the
current state.

**Decision, drop order from first-dropped to last-dropped**: session name, then the
window:pane locator. The status glyph, the title and the working directory are never dropped —
only the title and the path are ever elided, per FR-012/FR-013.

**Rationale, and why this is not an arbitrary ranking**: the spec defines an elision rule —
shorten, keep the identifying part — for exactly two fields: the working directory (FR-012)
and the title (FR-013). No elision rule is defined for the session name or the window:pane
locator, which is the textual signal that these two are the ones meant to be dropped outright
rather than shortened when space runs out; if they were meant to degrade gracefully like title
and path, the spec would have said how. Session name is dropped before window:pane specifically
because R7's spacer rows already convey session membership spatially — losing the text column
loses a convenience, not the information Story 4 asks for, whereas window:pane is the only
remaining way to tell two panes in the same session apart once title and path are already
truncated to their limits.

**Worked example, at the enforced floor**: the 80×15 minimum from 001 is kept unchanged (see
`contracts/interfaces.md`). At 80 columns, a popup at the default 90% width is ~72 columns; at
fzf's default 50/50 preview split, the list section is roughly 36 columns before fzf's own
border, gutter and pointer overhead (~4-5 cells), leaving on the order of 30 usable columns for
glyph, title, path and whatever else still fits. That is enough for the glyph and both of
title and path, each elided, but rarely enough for session name or window:pane as well — which
is precisely the situation the drop order above exists for, and confirms the spec's own framing
that the reduced budget "is what makes the column priority and elision rules matter."

## R9. Elision: middle for paths, end for titles, and why colour never has to survive a sort

**Their application to the list row is since superseded, though the two functions themselves are
not** (`specs/003-three-pane-layout/spec.md` FR-003, `specs/003-three-pane-layout/research.md`
R6): `render_display` no longer elides a title or a path at all — per R8's own supersession note,
above, neither field is ever read into the list's `display` field any more, so this section's
own reasoning about *the list row's* elision no longer describes what `render_display` does.
`elide_middle`/`elide_end` themselves are not retired — `specs/003-three-pane-layout` reuses both,
unchanged, inside `render_info`'s information-area fields instead (that document's own R7), which
is why this section is left as originally written rather than deleted outright.

**Decision**: `elide_middle` (FR-012) keeps the path's leading portion and its final path
segment, replacing whatever sits between them with a single ellipsis character once the two
together plus the ellipsis exceed the column's budget; if the final segment alone cannot fit
even with no leading portion kept, the final segment itself is shortened from its own start,
since a working directory's basename is what a user recognises, per FR-012's "preserving …
its final segment." `elide_end` (FR-013) keeps a title's leading run of characters and replaces
the remainder with an ellipsis, per FR-013's "preserving its beginning." Both use `…` (a single
cell) when the UTF-8 locale check from R6 passes, and three literal dots when it does not — the
same fallback mechanism, applied to one more glyph.

**No convention fixes the exact split of a path's budget between its leading portion and its
final segment**; this is recorded as a judgement call, not a discovered standard, matching the
spec's own framing of column priority as a judgement call.

**How embedded colour survives the pipeline's existing sort, and this answers directly**: it
does not have to. `order_rows` (unchanged from 001) runs on the plain eight-field rows straight
out of `render_row`, before any status colour exists at all. Colour is added only in the final
rendering stage — `render_display`, described below — which runs strictly after sorting and
after `group_rows`. Sequencing it this way means the sort never has to reason about ANSI
escape sequences at all, rather than reasoning carefully about whether embedded escapes would
corrupt a lexical or numeric sort key. `render_display` is the one function in this feature
that touches ANSI codes, and it runs last.

**How a coloured row still survives the existing field-splitting workaround**: the `_tmuxai_split_tab_line`
substitution (0x1F for a literal tab, documented in `scripts/lib.sh`) is what the recent defect
in 001 was traced to and fixed by. Every new function this feature adds that re-parses a row
uses the same substitution when it needs to split one. ANSI SGR sequences are composed only of
the escape byte (0x1B), digits, semicolons and brackets — none of which is a tab (0x09) or a
Unit Separator (0x1F) — so an embedded colour code can never itself be mistaken for a field
delimiter or corrupt the existing splitting logic; this was checked against the byte values an
SGR sequence can contain, not assumed.

**How the final visible row is assembled without breaking the hidden identity field**:
`render_display` reads the eight-field grouped rows (plain rows and `#spacer:` rows alike) and
writes exactly two fields per line: `pane_ref` unchanged in column 1 (empty behaviour
unaffected — `--track`/`--id-nth 1`/`{1}` in the preview bind/`cut -f1` at confirmation all
keep working exactly as in 001, since field 1 is never touched by this feature), and the fully
finished, padded, elided, coloured `display` string in column 2. A spacer row's `display` is a
blank line at the target width, carrying no glyph and no colour.

## R10. The live border-label count, without a second refresh or a second cache file

**SINCE SUPERSEDED** (owner direction, following an owner-reported flicker,
`specs/003-three-pane-layout/tasks.md` T054): both `--border-label` and the
`transform-border-label` bind decided below are removed entirely in
`specs/003-three-pane-layout` rather than fixed — the label flickered visibly in use and the
owner authorised removing it outright. `summarize_counts` itself is retained (its cache-file
`#counts` line is still computed and written every tick), but nothing in `scripts/popup.sh` reads
it any more; the border carries no live count. The reasoning below (why a memo-cost concern this
narrow does not justify a second cache file or a second `list-agents.sh` invocation) is left as
originally written, since it was accurate when made and the cost analysis itself is unaffected by
the later removal of the label that consumed its result.

**Given**: FR-014 requires the border to carry a live count of working and waiting agents. The
constitution permits persistent state "in one file under the user's cache directory" — read
literally as one file, not one file per concern, since 001's own plan and data model describe
the whole of this plugin's persistent state as a single named cache file with a single
documented schema.

**Rejected**: calling `list-agents.sh` a second time per tick purely to compute counts. It
already performs one `tmux capture-pane` per detected agent pane to classify state; a second
invocation for the count alone would double that cost every tick, which FR-018 forbids
("MUST NOT make any refresh … costlier than it was before"), and the tick count referenced
there is column-count-and-glyph-work, cheap by comparison to the pane captures — the expense
that must not double is the captures, not the formatting.

**Rejected**: a second cache file. It would be a small, disposable, tick-rewritten file exactly
like the existing one in every respect except its schema, and the case for adding it is real —
but the constitution's own wording is "one file," and a second one is avoidable here at
negligible cost, so it is avoided rather than argued around.

**Decision**: `list-agents.sh` computes the same working/waiting counts it already needs for
nothing else, via a new pure function `summarize_counts`, and prepends the result as the first
line of the same cache file it already rewrites every tick: `#counts\t<n_working>\t<n_waiting>`.
`#` can never collide with a real record, because every real `pane_ref` is tmux's own
`#{pane_id}`, which always begins with `%`. `read_cache` gains one guard clause — a line whose
first tab-separated field begins with `#` is metadata, not a pane record, and is skipped
exactly the way an unparseable line already is — which does not change behaviour for any
existing fixture, since no realistic `pane_ref` could ever begin with `#` to begin with.

**How the border label is actually refreshed**: fzf's `transform-border-label(CMD)` — verified
present in the installed fzf's own manual and, per T001 (tasks.md), confirmed against fzf's own
upstream changelog to have been introduced in fzf 0.37.0, comfortably predating the plugin's
0.73.0 floor (R4 records the same finding for `$FZF_COLUMNS`) — chainable with `+` after
`reload-sync` on the same
`every(1)` bind — runs a command whose output becomes the new label text. Because `reload-sync`
already runs first in that chain and blocks until it finishes (`-sync`), the cache file's
`#counts` line is guaranteed already rewritten by the time the chained
`transform-border-label` command reads it. That read is a plain local file read — no tmux call,
negligible cost, no risk to FR-018 — so the cost this design set out to avoid never appears at
all. The same read seeds the border label's initial value before fzf ever starts, from the same
pre-fetch call `popup.sh` already makes for the "no agents running" check in 001.

## R11. Testing approach: unchanged split, seven new pure functions to add to it

**Decision**: `cell_width`, `elide_middle`, `elide_end`, `status_render`, `group_rows`,
`render_display` and `summarize_counts` are all pure text transforms — no tmux call, no side
effect, sourceable exactly as `scripts/lib.sh`'s existing contract already requires — so all
seven are fixture-testable by the existing dependency-free runner with no new mechanism.
`status_render`'s locale check and `NO_COLOR` check are the one place this feature reads
environment state rather than only its arguments; that stays testable, because the existing
runner already runs as an ordinary shell process whose environment a test case can set before
sourcing (`NO_COLOR=1`, `LC_ALL=C`, etc.), so it does not require tmux or fzf either. What is
not testable this way, and is called out as a live-session-only check in `quickstart.md`: that
fzf actually interprets the embedded ANSI codes as intended once `--ansi` is set, that the
selection highlight remains visible with `bg+` left unforced, that a coloured row remains
readable once the terminal is switched between colour themes, and that the `$FZF_COLUMNS`-seeded
reflow actually corrects the approximate first frame within the claimed one tick. All of that
is glue between this plugin's own logic and fzf's own runtime, exactly the category Principle
IV reserves for a declared manual check rather than an automated one. **SUPERSEDED bullet
removed** (UI defect fix, 2026-09-23, `specs/003-three-pane-layout/tasks.md` T058/T054): this
list used to also name checking that the fzf-drawn border shows its label reliably where the
native one would not, and that the `every(1)` reload plus `transform-border-label` chain does
not visibly stutter — neither the fzf-drawn border nor the border-label mechanism exists any
more (R3/R10, above), so there is nothing left for either check to verify.

## Notes for the owner

Two things above are recorded as decisions this document made rather than facts it discovered,
and are worth the owner's attention specifically because they resolve a tension rather than
report a measurement:

1. **R3**: the border is drawn by fzf itself, not inherited from tmux's native popup border,
   because this server's own `pane-border-status` is off and FR-014's label needs to be
   visible regardless. If the owner would rather keep the native border and accept that the
   count may not show unless `pane-border-status` is turned on, that is a one-flag reversal.
   **Since decided** (UI defect fix, owner direction, 2026-09-23,
   `specs/003-three-pane-layout/tasks.md` T058): the fzf-drawn border produced a visible flash on
   open, and was reversed — tmux's native border is used instead, and (per R10's own superseded
   note) the border-label mechanism this trade-off existed to serve was separately removed
   outright rather than kept working without it.
2. **R5**: SC-005's literal wording ("no row's … misaligns its column, including for entries
   containing … wide-display characters") is not fully achievable without a dependency
   Principle III forbids adding. The design delivers exact alignment for every character that
   occupies one terminal cell, including all multi-byte ones, and internally-coherent but not
   always cross-row-aligned rows for the minority of entries containing a double-width
   character. This gap already existed in the given research handed to this planning pass; it
   is surfaced here as a spec-versus-constitution tension for the owner to accept or reject,
   not quietly resolved either way.
