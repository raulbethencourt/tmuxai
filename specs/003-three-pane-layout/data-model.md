# Data Model: Three-Region Popup Layout

This extends `specs/001-agent-status-popup/data-model.md` and
`specs/002-popup-visual-redesign/data-model.md` rather than replacing either. The Agent Instance,
Recognised Agent Set, Activity State and Sample Record entities from 001 are unchanged. The
Status Role entity from 002 is unchanged. Session Group from 002 is superseded for list order
(2026-11-06, FR-003 as amended 2026-11-06): rows are ordered by project name and branch, not
grouped by session (`contracts/interfaces.md` section 3, `order_rows`). Its earlier statement
that grouping itself is not superseded (research.md R6) no longer holds for the list. **The Spacer Row entity from 002 is since removed** (UI defect
fix, owner direction, 2026-09-23, `tasks.md` T049): it was reachable as a selectable, no-pane-behind-
it row, so `group_rows`, its sole producer, is deleted rather than patched. The Column Priority
Order entity from 002 is
retired: FR-003 supersedes the requirements it existed to serve, and nothing in this feature
replaces it with an equivalent, since the list row it governed the layout of no longer has
columns to prioritise between. What follows is new: the entities this feature's own requirements
need to be concrete enough to implement and test.

## Layout Region

One of the three fixed areas the popup is divided into, per FR-001: the list (roughly 25% of the
popup's width, narrowed from the originally-specified 30% as the necessary consequence of the
owner's later, explicit request to widen the preview from 70% to 80% — research.md R12 — and
widened back to roughly 25% on 2026-11-06, when the owner narrowed the preview to 75%), the
information area, and the preview filling the rest of that same region's height. Not a persistent structure — a description of how `popup.sh`'s `--preview-window
right,75%` and `preview.sh`'s own internal `$FZF_PREVIEW_LINES`-derived split divide the screen.

**The information area's height is a clamped line count, not a flat percentage** (UI defect fix,
owner-reported, 2026-09-23, `tasks.md` T030 — this entity is corrected directly to match, since
`contracts/interfaces.md` section 4 and `spec.md`'s own amended FR-001 already record this change
and this document was the one left out of that update). The height was originally "roughly the
top 20% of the remaining region's height," a flat proportion; measured, that flat fifth left room
for only two of FR-007's seven information-area fields at the popup's own 15-row floor, five at a
thirty-row terminal, six at forty — silently dropping fields FR-007 requires. Fixed: the
information area now takes whatever height its content needs, up to the seven lines
`render_info` emits, reserving two lines for the boundary rule (FR-002) and a minimum of visible
preview content beneath, clamped so the resulting budget is never negative. On terminals tall
enough for roughly 35 or more lines of preview height this converges back to the roughly-20%
figure on its own, since seven lines is itself about a fifth of thirty-five; the departure is
only visible on shorter terminals.

**Validation rules**

- Exactly three regions, always. The list/preview-region split is enforced by fzf's own
  `--preview-window` flag; the information-area/preview split within the preview region is
  enforced by `scripts/preview.sh` composing both into the one stream fzf's single preview slot
  displays (research.md's given premise: fzf offers no second preview region).
- The list/preview-region width split (roughly 25%/75%, per FR-001's 2026-11-06 amendment) is an approximate target, not exact
  arithmetic, per the spec's own Assumptions — small terminals and integer rounding make an exact
  split impossible in general, and no requirement asks for one. The information-area/preview
  height split is not a proportion at all any more (see above): it is a clamped line count, with
  field-completeness (FR-007) outranking the proportion whenever the two would otherwise
  conflict.
- A visible rule (FR-002) separates the information area from the preview beneath it, drawn by
  `scripts/preview.sh` itself as part of its composed output — not an fzf border option, since no
  fzf mechanism draws a boundary *inside* a single preview window (research.md, given premise).

## List Row

Unchanged in name and in its position in the pipeline (still produced by `render_display` after
`order_rows` — `group_rows` no longer runs between them, removed per T049 above), changed in what
it carries: per FR-003 as amended 2026-11-06 (owner decision, superseding the 2026-11-03 amendment) — the
Agent Instance's activity state, rendered as a status glyph; its project name; and its git
branch, where one applies. The session name is no longer shown in a row. Title, pane index and window locator, all of which a List Row carried under 002, move to
Agent Detail (below) and are never assembled into a List Row again. The working directory is never
shown in a List Row either; it is read only to derive the project name and branch.

| Field | Meaning | Source |
|---|---|---|
| Status glyph | Same Status Role glyph 002 already defines (`status_render`/`_tmuxai_status_glyph_plain`), unchanged. Never dropped for width, per FR-005. | `state` (Agent Instance) |
| Project name | The name of the git repository root containing the pane's working directory; the last component of the working directory when it is not inside a git repository, or when git fails, refuses (e.g. an ownership check) or times out (0.5 s, SIGKILL 0.1 s later; recorded 2026-11-03, after a security audit); absent (the row is the glyph alone) when no working directory is known or the path is relative. Rendered plain, elided from its end (`elide_end`) to whatever width remains after the glyph. | Working directory (`#{pane_current_path}`, tmux; the row's eighth field, sanitised per pane by `scripts/list-agents.sh`), resolved by `_tmuxai_project_branch_into` (`scripts/lib.sh`) through one `git rev-parse --show-toplevel HEAD --abbrev-ref HEAD` call, run with the same hardening as `scripts/preview.sh`'s root lookup. |
| Git branch | The branch name at the working directory's HEAD, or its seven-character commit hash on a detached HEAD. Absent outside a git repository and on an unborn branch. Rendered dimmed, elided from its end (`elide_end`), and shown only when the room left after the project name and one separating space holds at least the locale's ellipsis plus one character; otherwise dropped. | The same git call as the project name (`_tmuxai_project_branch_into`). Cost: one git call per distinct path per render pass, cached within that pass; measured 2026-11-03 for 20 distinct repository directories, about 29 ms extra per render pass over a baseline of about 103 ms. |

**Validation rules**

- A List Row never contains a title, a pane index, or a window locator, regardless of width.
  The working directory appears in a List Row only through the project name and branch.
- The glyph is reserved first; the project name receives whatever width remains after the glyph
  and one separating space, per FR-005. The git branch receives whatever width remains after the
  project name and one separating space, and is dropped when none remains. Under a non-UTF-8
  locale the ellipsis is three cells wide, so a branch is shown only when at least the ellipsis
  plus one character fit (recorded 2026-11-03 for the label; carried over to the branch on
  2026-11-06 with the implementation).
- Rows are ordered by project name, then branch, then window and pane numerically (`order_rows`,
  `contracts/interfaces.md` section 3). Two Agent Instances in the same repository and on the same
  branch still produce two List Rows, showing the same project name and branch, distinguished by
  being separate rows and ordered by window and pane.

## Agent Detail

New entity: everything the information area shows for the selected Agent Instance, per FR-007.
Built fresh on every `scripts/preview.sh` invocation (research.md R5) — never cached as a whole,
though one of its fields (Git Status, below) is memoized independently.

| Field | Meaning | Source |
|---|---|---|
| name | The recognised agent (`claude`, `pi`, or `opencode`) | `#{pane_current_command}` (tmux, same field `waiting_matched`'s agent-name lookup already needs) |
| session, window, pane | The pane's location, identical in meaning to the Agent Instance fields 001 already defines | `tmux display-message` |
| working directory | The pane's current working directory, elided from its middle (`elide_middle`) when too long | `#{pane_current_path}` (tmux) |
| pane title | The pane's own title text, elided from its end (`elide_end`) when too long | `#{pane_title}` (tmux) |
| state, duration | The same three-value Activity State 001 defines, plus how long it has held that value | `waiting_matched` + `read_cache`'s `changed_at` + `classify_state`, all unchanged (lib.sh); duration formatted by the new `format_duration` |
| Git Status | See below | Memoized git lookup (research.md R4) |
| process id | The pane's own process id, explicitly labelled as the pane's, not the agent's, per FR-011 and 001's own settled finding that this always resolves to the pane's shell | `#{pane_pid}` (tmux) |
| reported command | The command tmux reports the pane running in its foreground | `#{pane_current_command}` (tmux, same field as `name` above — one tmux call, two uses) |

**Validation rules**

- Every field is present for a live, resolved pane. There is no partial Agent Detail — a pane
  that no longer exists produces no Agent Detail at all (see Vanished Selection, below), not one
  with some fields populated and others blank.
- Working directory, pane title, reported command, and Git Status's branch name are all subject
  to elision when they exceed their budget; every other field is short and fixed-vocabulary
  enough (a state word, small integers, a process id) that no elision rule is defined or needed
  for it, mirroring 002's own reasoning for why only two of its five columns needed one
  (research.md, 002, R9).
- Gathering every field above costs exactly one `tmux display-message` call (the metadata fields)
  plus the `tmux capture-pane` call the preview body already made regardless (reused for state)
  plus, at most once per selection change, one `git` invocation — never a `tmux capture-pane` per
  field and never a `git` invocation per tick (research.md R1/R4/R5).

## Git Status

New entity, per 003's spec: the selected entry's working directory's git branch name and whether
that tree has uncommitted changes, read fresh at most once per selection change (FR-009), absent
— with an explicit "not available" statement rather than a blank field (FR-010) — when the
directory is not a git repository or git could not be consulted.

| Field | Meaning |
|---|---|
| branch | The current branch name, or an explicit "not available" sentinel when git status could not be determined at all (data-model.md's `parse_git_status` contract, contracts/interfaces.md). |
| dirty | Whether the working tree has uncommitted changes: `1`/`0`, or the fixed sentinel `unknown` (security audit, 2026-09-24 — see the validation rules below) when the repository assigns a content filter to a tracked path, or contains a submodule, and the comparison was never run; meaningful (as one of these three) only when `branch` is not the "not available" sentinel, in which case `dirty` is empty. |

**Validation rules**

- Computed by `parse_git_status` (a pure function, `scripts/lib.sh`) from `git status
  --porcelain --branch`'s raw text, gathered by `scripts/preview.sh` (never gathered inside
  `lib.sh` itself, per research.md R5's gathering/formatting split).
- Read no more than once per directory change (FR-009): memoized in `git-status.tsv`
  (research.md R4), keyed by the selected pane's resolved working directory, compared against
  the currently requested path on every `scripts/preview.sh` invocation before deciding whether
  to invoke `git` at all. **Since corrected** (defect fix, owner-reported, 2026-09-24): this used
  to be keyed by `pane_ref`; a pane reference does not identify a directory, and the same pane
  can report a different working directory across invocations simply because the program running
  inside it changed directory, so a directory change under an unchanged pane served a stale
  reading. `scripts/preview.sh`'s own comment at the memo-file gate has the full account.
  Invoked, in the common case, once per selection change, but this is now a consequence of a
  selection change usually implying a directory change, not the memo's own comparison key.
- "Not a git repository" and "git is not installed" are not distinguished from each other in the
  information area — both produce the same empty `git status` output, and `parse_git_status`
  treats both the same way, satisfying FR-010 without `scripts/preview.sh` needing a separate
  existence check for the `git` binary.
- **Since corrected** (security audit, 2026-09-24): a repository can assign a content filter to a
  tracked path — a committed `.gitattributes` names the filter, its actual `clean` command lives
  only in the repository's own local config — that git would run itself while comparing
  working-tree content; no command-line override can close this route, since the filter's name is
  the attacker's own choice. `scripts/preview.sh` detects the assignment first
  (`_tmuxai_git_has_clean_filter`, `contracts/interfaces.md` section 4) and, when found, skips the
  working-tree comparison entirely: only `branch` is obtained (`_tmuxai_git_branch_only`), and
  `dirty` is written as the fixed sentinel `unknown` rather than a real `0`/`1`. The information
  area (`render_info`, `contracts/interfaces.md` section 3) renders this as the branch followed by
  the word "unknown," deliberately distinct from "clean"/"uncommitted". Cost accepted by the
  owner: a repository using a content filter on any tracked path — git-lfs among them — shows its
  branch but never its dirty state.
- **Detection mechanism, since substantially rewritten** (performance fix, owner-reported
  regression, and further security audit, both 2026-09-24 — the bullet above still correctly
  describes the outcome; this one corrects how it is reached, superseding what this document
  previously described as a single pass listing every tracked file). Detection no longer lists
  every tracked file first: it enumerates the filter driver NAMEs that actually have a
  `filter.<name>.clean`/`.process` command configured, a single, pure `git config --get-regexp`
  read with no per-file cost, and — the ordinary case — stops there when nothing is configured,
  since no filter can then run for any path regardless of what any `.gitattributes` assigns. Only
  when a driver is configured does it resolve the `filter` attribute across every tracked path,
  scoped from the repository's own top level regardless of the selected pane's own subdirectory,
  and match the results against the configured names in one exact pass by `grep` (a compiled
  tool). A driver configured under the empty name settles the repository as filtered outright,
  with no per-file match needed. Every step's exit status is checked, and any failure or
  inconsistency resolves to treating the repository as filtered — fail closed, never open. This
  replaced a per-file bash loop MEASURED to add roughly ten seconds to a single preview render
  against a repository with on the order of 160,000 tracked files, and closed two further bypasses
  a security audit found in that interim per-file design: a driver name that happened to collide
  with git's own sentinel wording for an unassigned attribute (`unspecified`/`unset`) used to be
  trusted as a real configured driver, and detection scoped only to the selected pane's own
  subdirectory missed a filter assigned elsewhere in the repository even though the `status` call
  this whole check gates always compares the repository's whole index. No temporary file is used
  anywhere in this detection any more, closing a narrower finding of its own — the finder driving
  this preview command (fzf) kills and restarts it on every highlight change, and a `mktemp` file
  this detection previously used was MEASURED to be strandable under that kill. Full step-by-step
  account: `contracts/interfaces.md` section 4's filter-detection entry.
- **A further route, closed the same day** (security audit, 2026-09-24): ordinary `status` also
  checks each of a superproject's submodules for their own dirty state, running inside the
  submodule's own working tree and consulting its own attributes and local configuration — a
  content filter assigned inside a submodule is invisible to the filter detection above no matter
  how widely its own scope is drawn, since a submodule is reported as one opaque gitlink entry in
  the superproject's own index, never its own tracked file contents. MEASURED: a filter inside a
  submodule fired during the `status` call. Closed on the command line, with
  `--ignore-submodules=all`, which stops `status` from descending into any submodule's working tree
  at all. That flag alone would let a `status` limited to the superproject's own tracked files
  legitimately come back "clean" while an entire submodule's worth of state was never examined — a
  true claim about the files compared, but a misleading one about the directory as a whole. So
  `scripts/preview.sh` additionally detects whether the repository contains any submodule at all (a
  pure index listing, matched the same single-compiled-tool-pass way as the filter check, for the
  same performance reason) and routes that case through `_tmuxai_git_branch_only` exactly like a
  detected content filter, regardless of whether that particular submodule assigns a filter of its
  own — this script cannot tell the difference without recursing into the submodule's own
  repository, which was rejected as the same problem `status` itself has, just moved one layer up.
  Cost accepted by the owner, combined with the content-filter cost above: a repository with a
  configured content filter, git-lfs among them, or with any submodule at all, shows its branch but
  an unknown dirty state. Full account: `contracts/interfaces.md` section 4's submodule-detection
  entry.

## Memoized Git Lookup (`git-status.tsv`)

New persistent state, alongside 001/002's existing `state.tsv`. One line, the last working
directory a git lookup was computed for and its result. **Since corrected** (defect fix,
owner-reported, 2026-09-24): the first field used to be `pane_ref`, not the working directory —
see the Git Status entity's own validation rules, above, for why. A memo written by the pre-fix
format has a pane reference (e.g. `%2`) in this field, which cannot equal a real filesystem path,
so it is safely treated as "no memo yet" rather than misread.

**Since corrected again** (security audit, 2026-09-24 — superseding the plain `path\tbranch\tdirty`
tab-separated shape this document previously described): a directory name may legally contain a
tab or a newline, and a strict tab split is sound only as long as the path itself never contains
one; MEASURED, a directory named after another real directory's own full path plus an embedded tab
plus a forged branch/dirty pair made that other, unrelated directory read back the attacker's
forged branch on its very next invocation. The memo is now stored as a header line,
`pathlen\tbranch\tdirty\n`, followed by the path's own raw bytes with no separator of their own:
`pathlen` is the path's byte length (measured in bytes, not characters, so it stays aligned with a
multibyte path), a plain integer that cannot itself contain a tab or newline; `branch` and `dirty`
are unchanged in meaning from before (dirty now also carrying the `unknown` sentinel for the
submodule case, per the Git Status entity above). The path is read back by exact byte count rather
than by splitting on a separator its own bytes could collide with, so a directory name containing a
tab is read back correctly, not merely prevented from being misattributed to a different directory.
A path containing an embedded newline is never written to, or matched against, this memo at all —
the live lookup still runs for it on every invocation, so the currently selected pane is never
shown wrong information, only never cached for it — since command substitution's own
trailing-newline stripping could otherwise make a stored value spuriously match a different,
shorter path. Full shape: `contracts/interfaces.md` section 5.

**Lifecycle**

- Written only by `scripts/preview.sh`, only when the requested path differs from the
  line's current path (or the file is absent, which is exactly what "no memo yet" looks
  like on the very first invocation), and never for a path containing an embedded newline (above).
- Read by `scripts/preview.sh` on every invocation, to decide whether a `git` call is needed at
  all this time.
- Never written by `scripts/list-agents.sh`, and never sharing a file with `state.tsv` — a
  deliberate second file, argued in research.md R4 as the case where merging into one file would
  introduce a real race between two independently-timed, differently-owned writers, not the case
  002's own "one file" precedent (the `#counts` line) already covered.
- Safe to delete at any moment: the very next selection change (or the very next `preview.sh`
  invocation after deletion, since an absent file reads the same as "no memo yet") regenerates
  it.

## Relationship to existing entities

- **Agent Instance**, **Recognised Agent Set**, **Activity State** (001, unchanged): Agent Detail
  is built from the same Agent Instance concept, gathered independently by `preview.sh` rather
  than reusing `list-agents.sh`'s own already-built row, since the selected pane and the tick
  that redraws the list are not the same event (research.md R1).
- **Status Role** (002, unchanged): the List Row's glyph is the same Status Role table.
  **Session Group** (002, superseded for list order 2026-11-06): rows are no longer grouped by
  session (FR-003 as amended 2026-11-06). **Spacer Row** (002,
  removed): its sole producer, `group_rows`, is deleted — see the entry at the top of this document
  and `tasks.md` T049.
- **Column Priority Order** (002, retired): no replacement entity exists for it. The List Row no
  longer has columns to prioritise; the information area's own approach to width/height pressure
  is described directly in the Layout Region and Agent Detail validation rules above, not through
  a ranked-list entity.
- **Display Row** (002, unchanged in shape, changed in content): still exactly two tab-separated
  fields, `pane_ref` then `display` — the shape is unchanged, but `display` can now only ever
  contain a glyph, an elided project name and, where room remains, a dimmed elided git branch,
  never the session name or the five-column content 002 allowed (2026-11-06).
- **Sample Record** / `state.tsv` (001, extended by 002's `#counts` line, unchanged by this
  feature): still read by `preview.sh` (via `read_cache`) for the selected pane's `changed_at`,
  never written by it — `preview.sh` gains a reader relationship to this file it did not have
  before, but no writer relationship.
- **Overview Selection** (001, unchanged): still held by fzf, still identified by `pane_ref`,
  still what drives which pane's working directory `scripts/preview.sh` resolves and looks up.
  The Memoized Git Lookup's own comparison key is that resolved working directory, not `pane_ref`
  itself (since corrected, defect fix, 2026-09-24 — see this document's own Git Status and
  Memoized Git Lookup entries, above).
