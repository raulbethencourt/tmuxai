# Data Model: Popup Visual Redesign

This extends `specs/001-agent-status-popup/data-model.md` rather than replacing it. The Agent
Instance, Recognised Agent Set, Activity State and Sample Record entities from that document
are unchanged by this feature — only how an Agent Instance is presented changes. What follows
is new: the entities this feature's own requirements (data-model.md's Key Entities in
`spec.md`: Status Role, Session Group, Popup Chrome, Column Priority Order) actually need to be
concrete enough to implement and test.

## Status Role

One of exactly three named visual roles, defined once (`scripts/lib.sh`), reused everywhere an
Activity State is shown. FR-009 requires a small fixed set decided once; this is that set.

| State | Glyph (UTF-8 locale) | Glyph (ASCII fallback) | Colour role | Attribute |
|---|---|---|---|---|
| working | `▶` | `>` | `cyan` | none |
| waiting | `◆` | `?` | `yellow` | none |
| done | `○` | `.` | none (terminal default) | `dim` |

**Which glyph set is active** is decided once per invocation, not per row, by checking whether
the active locale reports a UTF-8 charmap (research.md R6) — never by a configuration option,
since none is introduced by this feature.

**Validation rules**

- Every value of Activity State (data-model.md, 001: `working`, `waiting`, `done`, and no
  fourth) has exactly one row in this table. There is no default/fallback role; a state value
  this table does not recognise is a defect in the classifier, not something `status_render`
  degrades around.
- A glyph is always exactly one terminal cell wide in both its UTF-8 and ASCII forms
  (research.md R5's consequence), so choosing between them never changes any column's width
  budget.
- No two roles share a colour, and neither `working` nor `waiting` uses red or green
  (research.md R6), which is how FR-002 is satisfied without needing to reason about specific
  pairs.

## Session Group

A contiguous run of Agent Instance rows sharing one `session` field, as already ordered by
`order_rows` (001, unchanged). Not a new persistent structure — a property of adjacency in the
already-sorted row stream. **No longer made visible by a blank separator line** (UI defect fix,
owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md` T049): this entity was
originally made visible by inserting a Spacer Row (below) before the first row of every group
after the first; that mechanism is removed (see the Spacer Row entry below). A session's rows
are still adjacent in the ordered stream, but nothing in the rendered list marks where one
session's rows end and the next one's begin.

**Validation rules**

- Grouping is recomputed from the row stream's current session boundaries on every tick; it
  never depends on entries staying in the same relative order across reloads, matching
  `order_rows`'s own existing guarantee that a given set of rows always sorts to the same output
  regardless of input order.

## Spacer Row — REMOVED

**Removed** (UI defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md`
T049). This entity used to be a synthetic row inserted by `group_rows`, carrying no Agent
Instance data, whose sole purpose was the one blank display line FR-008 asked for between
Session Groups; its `pane_ref` field was `#spacer:<session>`. Reported defect: that field was a
non-empty value, so a Spacer Row survived `filter_valid_rows` and became a genuine, selectable
list entry with no real pane behind it — selecting one reached `scripts/preview.sh` with a
`pane_ref` that was never a real pane, producing "tmuxai: that pane is gone." `group_rows`, its
sole producer, was deleted rather than patched (`scripts/lib.sh`'s own `group_rows — REMOVED`
comment); nothing in this codebase produces a Spacer Row any more, and `popup.sh`'s selection
guard against one (rejecting a `#`-prefixed selection) was removed along with it, since nothing
is left for it to catch. **Since replaced by a different, general-purpose guard, not left
unguarded** (security finding, code review 2026-09-23, `specs/003-three-pane-layout/contracts/
interfaces.md` section 2): removing the Spacer-Row-specific check left the confirmed selection's
first field genuinely unvalidated for the first time — nothing upstream any longer constrains its
shape at all, whereas before this removal the Spacer-Row check was redundant defence on top of
every producer only ever emitting a real pane reference. `popup.sh` now checks, before a
confirmed selection's pane reference is used as a switch target, that it has the shape of a tmux
pane identifier — a literal `%` followed by one or more digits and nothing else — independent of
any Spacer Row concern, and rejects it with the same "that pane is gone" message otherwise.

## Display Row

The two-field shape fzf actually receives, replacing the eight loosely-delimited fields 001's
`render_row` produced for direct display. This is the row `render_display` emits, once per
Agent Instance row. **No longer also once per Spacer Row** (UI defect fix, owner direction,
2026-09-23, `specs/003-three-pane-layout/tasks.md` T049): `group_rows`, which used to run
before `render_display` and produce the occasional Spacer Row, is deleted — see this document's
own Spacer Row entry, above.

| Field | Meaning | Source |
|---|---|---|
| pane_ref | Identity column, unchanged in purpose from 001: drives `--track`/`--id-nth 1`, the preview command's `{1}`, and the switch target read from the confirmed selection. | Passed through unchanged from the Agent Instance row. |
| display | The single string fzf shows: status glyph, elided title, elided path, and whichever of window:pane and session name still fit, padded to the target list width. Carries embedded ANSI codes for the status glyph's colour only — everything else in the string is plain text in the chrome's own inherited colour. | `render_display`, consulting Status Role, Column Priority Order and the target width. |

**Validation rules**

- Exactly two tab-separated fields, always — never more, never fewer, regardless of how many
  source columns were dropped for width (Column Priority Order changes what appears inside the
  `display` field's text, never how many fields the row has).
- The `display` field never contains a literal tab or a literal 0x1F Unit Separator: both are
  disallowed in every source field already (title and path are pane-supplied text, which cannot
  itself contain a tab without breaking 001's own field-splitting, and the punctuation this
  feature adds — the ellipsis, the status glyphs, ANSI SGR sequences — is verified against
  neither byte, per research.md R9).
- `order_rows` runs before `render_display` (`group_rows` no longer exists in the pipeline, see
  this document's own Spacer Row entry, above), so no function in this pipeline ever needs to
  sort or split a field containing embedded colour codes.

## Column Priority Order

The ranked list FR-016 requires, deciding what is dropped first when the popup is too narrow to
show every column of the `display` field.

| Rank (dropped first → last) | Column | Behaviour when width does not allow it |
|---|---|---|
| 1 | Session name | Dropped entirely. Session membership remains visible via Spacer Rows regardless. |
| 2 | Window:pane locator | Dropped entirely. |
| — never dropped, only elided — | Title | Shortened from its end (`elide_end`, FR-013). |
| — never dropped, only elided — | Working directory | Shortened from its middle (`elide_middle`, FR-012). |
| — never dropped — | Status glyph | Always exactly one cell; not a candidate for dropping. |

**Validation rules**

- This order is a judgement call, recorded as such (research.md R8): the spec defines an
  elision rule for exactly title and working directory and none for session name or
  window:pane, which is the textual basis for treating the first two as "never dropped, only
  shortened" and the latter two as "dropped before either of those is touched."
- At the popup's enforced 80×15 floor with the preview visible by default, session name and
  window:pane are expected to be dropped in the common case (research.md R8's worked example);
  this is the situation the ranking exists for, not a failure of it.
- **Rank 1's "Session membership remains visible via Spacer Rows regardless" is stale** (UI defect
  fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md` T049 — the same removal
  this document's own Spacer Row and Session Group entries, above, already record): Spacer Rows no
  longer exist, so dropping the session-name column at rank 1 no longer leaves any visible trace of
  session membership in the list at all. This whole entity is later retired outright by
  `specs/003-three-pane-layout`'s FR-003 (`specs/003-three-pane-layout/data-model.md`, "Column
  Priority Order (002, retired)"); the table above is left showing the ranking as it read when
  written, not corrected in place, matching how this document's own Spacer Row entry treats
  superseded text elsewhere.

## Relationship to existing entities

- **Agent Instance** (001, unchanged): still built fresh each tick by `list-agents.sh`, still
  carries `state` as classified by `classify_state`. This feature only changes what happens to
  an Agent Instance row after `order_rows`, never before it.
- **Recognised Agent Set** and **Activity State** (001, unchanged): the three-value enumeration
  Status Role's table above is keyed on is exactly the one 001 already defines; this feature
  adds no fourth state and no new agent.
- **Sample Record** / cache file (001, extended, not replaced): gains one metadata line,
  `#counts\t<n_working>\t<n_waiting>`, always written first by `list-agents.sh` before the
  per-pane records that follow it. `read_cache` skips any line whose first field begins with
  `#`; no existing Sample Record can begin with `#`, since every real `pane_ref` is tmux's own
  `#{pane_id}` beginning with `%`, so this is additive and does not change 001's own cache
  contract for any real record.
- **Overview Selection** (001, unchanged): still held by fzf, still identified by `pane_ref`,
  still the argument to preview and jump. The Spacer-Row selection guard this bullet used to
  describe is removed along with Spacer Row itself (this document's own Spacer Row entry,
  above), and replaced there by a general pane-reference shape check that exists independently of
  Spacer Row — see that entry for what it checks and why.
