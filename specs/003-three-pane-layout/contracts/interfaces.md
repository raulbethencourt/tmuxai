# Interface Contracts: Three-Region Popup Layout

This extends `specs/001-agent-status-popup/contracts/interfaces.md` and
`specs/002-popup-visual-redesign/contracts/interfaces.md`, both of which remain the contract for
everything they already cover. Nothing below removes or narrows a guarantee either document
makes, except where stated explicitly (`render_display`'s narrowed output content, `popup.sh`'s
preview-window ratio, `scripts/list-agents.sh`'s no-longer-"untouched" status, section 1 below).
No file is added to the source tree; this feature's whole footprint is inside `scripts/lib.sh`,
`scripts/popup.sh`, `scripts/preview.sh` and (per the amendment below) `scripts/list-agents.sh`,
plus one new cache file. `tmuxai.tmux`/`uninstall.tmux` are untouched, and their contracts stand
exactly as 001/002 recorded them.

## 1. The lister — `scripts/list-agents.sh`

**Not unchanged — an accepted departure from this section's original "unchanged" claim** (code
review, 2026-09-23), on the same precedent `waiting_matched`, `status_render`/
`_tmuxai_status_glyph_plain` and `write_cache` already established in section 3 below: a security
finding reachable after this feature's own scope was drawn required touching a file this document
had declared closed. Still re-run every tick via the existing `every(1)` bind, still writes
`pane_ref\tdisplay` — only what `render_display` puts in `display` changes (section 3, below).
**Amended further** (UI defect fix, owner direction, 2026-09-23, `tasks.md` T049): the pipeline is
now `order_rows | render_display "${1:-}"`, `group_rows` removed — see `group_rows`'s own entry in
section 3, below, for why. What is no longer true of this file:

- **`#{pane_current_path}` is no longer part of the single bulk `tmux list-panes -F` call this
  script issues every tick.** MEASURED (code review, 2026-09-23): a directory name may legally
  contain a literal newline — the filesystem does not reject one, unlike tmux's own session name,
  window name and pane title, which do reject an embedded control byte at the point they are set
  — and that byte, present in a field tmux joins into this script's shared, multi-pane, tab- and
  newline-framed listing, was enough to fragment one pane's line into two, the second built
  entirely from attacker-chosen text and admitted downstream as a wholly fabricated pane record
  carrying a pane_ref of the attacker's own choosing. A shape check added afterwards to
  `filter_valid_rows` (`scripts/lib.sh`, this document's section 3) stopped a naive fragment but
  not a deliberate one padded to the exact tab count that check requires — a purely local,
  stateless count performed after the fragmenting newline has already entered the shared stream
  cannot tell a genuine record from one an attacker solved for. The fix moves the boundary
  upstream of where the ambiguity is created rather than trying to resolve it after the fact:
  `pane_current_path` is dropped from the bulk `-F` format string entirely (replaced with a
  literal trailing tab, so the shape `filter_valid_rows`/`render_row` already require is
  unchanged — an always-empty eighth field), and is instead fetched with a second, per-pane
  `tmux display-message -p -t "$pane_ref" '#{pane_current_path}'` call, issued only for pane_ref
  values that have already survived `filter_valid_rows` — the same small set this script already
  issues a `tmux capture-pane` call for, so this adds one lightweight, read-only tmux call per
  matched agent pane, not per pane on the server. That call's entire output is captured through
  ordinary command substitution into one shell string (which does not split on an embedded
  newline the way a line-oriented `read` does), then passed through `_tmuxai_sanitize_field`
  (`scripts/lib.sh`, reused rather than reimplemented) before being woven into that pane's own
  row — so the one byte able to break this pipeline's line-and-tab framing can no longer enter
  the shared multi-pane stream at all, for any pane, regardless of what its working directory is
  named. `filter_valid_rows`'s shape check and `render_display`'s row-reconstruction loop
  (section 3, both in `scripts/lib.sh`) are downgraded by this fix from primary guard to defence
  in depth: both are still correct and still kept (see their own comments in `scripts/lib.sh` for
  the full reassessment and the recommendation to retain each), but neither is any longer what
  stands between a hostile directory name and a forged row in the production pipeline — this
  file's own per-pane fetch-and-sanitise step is.
- **Every field of a pane's row, not only `path`, is now swept through a field sanitiser before
  that row is assembled** (defence in depth, owner direction following a security audit's
  recommendation, 2026-09-23) — a second, independent amendment from the path-fetch fix above, not
  the same change. `pane_id`, `dead`, `agent`, `session`, `window`, `pane`, `title` and `path` (the
  last already sanitised once at its own per-pane fetch site immediately above, swept again here
  harmlessly) are all passed through `_tmuxai_sanitize_bulk_row` (`scripts/lib.sh`, section 3, new)
  before this script hands that pane's row to `render_row`. This exists because the protection every
  field but `path` relies on today — tmux itself rejecting a control byte when a session or window
  is named or a pane title is set, and tmux reporting `agent` as empty rather than raw when it would
  otherwise contain one — was MEASURED true against the installed tmux but is not a guarantee this
  plugin controls or that is specified anywhere. The sweep is enforced by this codebase instead of
  assumed from tmux's behaviour: no control or escape byte in these seven fields reaches the
  rendered stream, regardless of tmux version or behaviour. **CORRECTED CLAIM** (code review,
  2026-09-23): this entry used to add that the sweep therefore stops a future, more permissive tmux
  from reopening the pane_ref forgery channel section 1's own amendment above closed. MEASURED
  false: that forgery works by a hostile newline fragmenting one bulk-listed line into two inside
  `filter_valid_rows` (`scripts/lib.sh`), upstream of this sweep — stripping control bytes out of an
  already-fragmented row's fields cannot un-fabricate that row. A future tmux that stopped rejecting
  a control byte in a session/window name or pane title would still reopen that forgery channel;
  only tmux's own input validation, not this sweep, guards against it. See `_tmuxai_sanitize_bulk_row`'s
  own entry (section 3, below) for why this sweep is a standalone function called once here rather
  than folded into `filter_valid_rows` or `render_row` (`group_rows`, the third function this
  reasoning originally named, is since removed — see its own entry, below), and for the performance
  rewrite that keeps its cost small against a once-a-second refresh.
- Every other behaviour this section previously described as "unchanged" still holds exactly as
  stated: `filter_valid_rows`'s own field order and validation rules and the cache read/write shape
  are untouched by this fix — qualified only by the two amendments immediately above, both of which
  act on a field's *value* before it is woven into a row, never on the row's shape, order or
  validation rules. The pipeline order itself is untouched by this fix specifically, but not by the
  later, separate amendment recorded at the top of this section (`group_rows` removed).

## 2. The popup — `scripts/popup.sh`

Everything in 001's section 4 and 002's section 2 holds except the two items below:

- **`--preview-window right,75%`, added.** Previously fzf's own default (`right`, `50%`) was
  used deliberately (002's research.md R4), because nothing fixed a ratio. This feature's spec
  does (FR-001, "roughly 25%"/"roughly 75%" as amended 2026-11-06), so the condition that
  justified the default no longer holds; research.md R9 records the reversal. The split was
  itself originally fixed at 30%/70%; the owner's later, explicit request widened the preview by
  ten more points, to 20%/80% (research.md R12), and the owner's 2026-11-06 request narrowed it
  by five, to 25%/75%.
- **The pre-fzf first-frame width seed, recomputed and recalibrated, then rewritten again to call
  `list_column_width` directly** (superseding this bullet's own earlier `_tmuxai_initial_popup_cols
  * 20 / 100 - overhead` description, code review, 2026-09-24). `_tmuxai_initial_list_width` no
  longer has any independent percent-of-popup formula of its own: `popup.sh` first computes the
  popup's own column count, `_tmuxai_initial_popup_cols` (the invoking client's width times the
  popup's own width percentage, minus 2 columns for tmux's own native popup border, minus 2 columns
  per unit of the owner's `--margin` and per unit of `--padding`), then predicts what
  `$FZF_PREVIEW_COLUMNS` will report once fzf has actually started —
  `_tmuxai_predicted_preview_cols`, 75% of `_tmuxai_initial_popup_cols` rounded down, minus 4 for
  the preview window's own default border and padding, and hands both figures to
  `list_column_width` (`scripts/lib.sh`, section 3, below), the same pure function the `every(1)`
  reload already calls. The prediction was MEASURED to match fzf's real report at 80% at every popup
  width checked (research.md, a dozen widths from 77 through 266 columns). Re-verified at 75% on
  2026-11-06 with fzf 0.74.2 (margin 1, padding 0, borderless right preview at 75%, 224 pane widths
  from 77 through 300 columns): `$FZF_PREVIEW_COLUMNS` equalled `floor($FZF_COLUMNS * 75 / 100) - 4`
  in every case, including multiples of 4; the overhead of 4 is independent of the percentage.
  This replaces a separate, duplicate percent-of-popup calculation
  this bullet previously described: MEASURED, that duplicate formula's floored division and
  `list_column_width`'s own subtraction-based arithmetic disagreed by exactly one column whenever
  the popup's column count was a multiple of five, padding the very first frame one column too wide
  and letting fzf hard-truncate a long session name with its own marker instead of this plugin's
  ellipsis, until the first `every(1)` reload corrected it a moment later. The two-column
  tmux-border deduction this bullet previously recorded (recalibrated when the fzf-drawn border was
  removed, since tmux's own native border uses different margins than the fzf-drawn border did) is
  unchanged and still applies, now folded into computing `_tmuxai_initial_popup_cols` itself rather
  than standing as its own overhead term (research.md R9, R12, code review 2026-09-23 and
  2026-09-24).
- **`--preview "${script_dir_q}/preview.sh {1}"`, unchanged in form.** `preview.sh` still takes
  exactly one argument, the pane reference in field 1 — this feature changes what `preview.sh`
  does internally (section 4, below), not how `popup.sh` invokes it.
- **The 80×15 floor's numeric value is unchanged.** Its comment, which used to justify 80×15
  by naming the list's old five-column content, has been rewritten to match the list's glyph,
  project name and branch contract (FR-003 as amended 2026-11-06) and the information area's own needs — a documentation fix flagged in research.md R9, not
  a behavioural change.
- **No new bind, no new flag beyond `--preview-window`.** The git-lookup gate (section 3, below)
  is internal to `preview.sh`; `popup.sh` needs no awareness of it at all (research.md R3/R4).

Preconditions and invoking-client recording are otherwise exactly as 001/002 documented them.
`--color` and `--highlight-line` are unchanged. The confirmation/dismissal handling is otherwise
exactly as 001/002 documented.

- **`--border` is removed and replaced by tmux's own native popup border** (UI defect fix,
  2026-09-23). The fzf-drawn border from 002 produced a visible flash when the popup opened,
  with tmux's native border appearing first, then immediately replaced by fzf's own drawn border.
  Removing `--border` lets tmux's native border stand from the start. Accepted consequences:
  the popup is no longer modal to fzf's own window rendering (text underneath may appear), and
  the border's colour is determined by tmux's `popup-border-style` setting rather than the
  owner's theme or fzf's own `--color=border` role — it inherits the terminal's configured
  popup style.

- **The defensive three-step jump sequence is superseded by a one-hop switch** (security review,
  2026-09-23, `specs/001-agent-status-popup/contracts/interfaces.md` amended, tasks.md T029
  superseded). The original form — switch session, select window within that session, select
  pane within that window — could be made to target a different session when a session name
  contained a colon; the concatenation `${session}:${window}` would parse as a different
  session-and-window pair than intended. The one-hop form uses the pane reference itself as
  the switch target (`tmux switch-client -t "$pane_ref"`), which has no delimiter a free-text
  session name could inject: a pane reference is tmux's own `%N` form, never containing a
  colon or any other character that changes how tmux parses it.

- **A shape check on the confirmed selection's pane reference** (security, code review 2026-09-23).
  Before the jump or preview attempt, `popup.sh` verifies that the selected row's first field
  (the pane reference) has the shape of a tmux pane identifier — a literal `%` followed by one or
  more digits and nothing else, matching tmux's own `#{pane_id}` format; a bare `%` with no digits
  following it is explicitly rejected, not merely tolerated as an edge case. Non-matching values
  (which can only arise if `filter_valid_rows` or `render_display` is bypassed or corrupted) exit
  early with an error rather than being passed to `tmux switch-client` or `scripts/preview.sh`.

The `every(1)` reload bind is modified (regression fix, 2026-09-23): no longer passes a width
argument; instead, `scripts/list-agents.sh` resolves the list column width via `list_column_width`,
consulting both `$FZF_COLUMNS` and `$FZF_PREVIEW_COLUMNS`. The `every(1)`/`transform-border-label`
chain, `--border-label` option, and Spacer Row selection guard have been removed: the border-label
mechanism flickered in use and was authorised for removal by the owner; `group_rows` was deleted in
Phase 11 (T049) because its Spacer Rows were selectable and produced errors when selected, and with
no spacers to insert, the selection guard became unnecessary.

## 3. The pure functions — `scripts/lib.sh`

001's section 5 and 002's section 3 contracts — sourceable with no side effects, no tmux command
at load time, every function a text transformation — are unchanged and cover every function below.

- **`render_display WIDTH`** — contract narrowed, not restructured. Still reads eight-field rows
  on standard input and writes exactly two tab-separated fields per line, `pane_ref` then
  `display`; still tolerant of an absent, zero, negative or non-numeric `WIDTH`. No longer treats
  any row as a Spacer Row: `group_rows`, the only source of one, is removed (its own entry,
  below), so every row this function now receives is an Agent Instance row. What changes:
  `display` now contains only the status glyph, the (possibly `elide_end`-elided) project name,
  and, where width remains after it, the dimmed git branch (FR-003 as amended 2026-11-06: the
  project name is the git repository root's name, or the working directory's last component
  outside a repository; the branch is shown only inside a repository). The session name is never
  displayed. Title, pane index and window name are never read from the input row for display
  purposes at all; the working directory is read only as the source of the project name and
  branch. **Resolved 2026-11-03** (implementation in `scripts/lib.sh`, owner-confirmed
  visually the same day): the working directory is the row's eighth field (`path`), already
  sanitised per pane by `scripts/list-agents.sh` before the row is assembled. `render_display`
  resolves both itself, through the helper `_tmuxai_project_branch_into`, which makes one git call
  per path (`git rev-parse --show-toplevel HEAD --abbrev-ref HEAD`, returning the root, the HEAD
  commit and the abbreviated ref). That helper replaced `_tmuxai_project_label_into` on 2026-11-06,
  which is removed. The git call runs with the same hardening
  `scripts/preview.sh`'s repository-root lookup uses (`-c core.fsmonitor=`,
  `-c core.hooksPath=/dev/null`, and inherited `GIT_DIR`, `GIT_WORK_TREE` and `GIT_COMMON_DIR`
  cleared for that call). Outside a repository, or when git fails or refuses (for example, an
  ownership check), the directory's own last component is used as the project name and no branch is
  shown. The branch is empty outside a repository, on an unborn branch, and for a relative path; on
  a detached HEAD it is the seven-character commit hash. Time-limited (recorded 2026-11-03, after a security audit): the git call runs under `timeout -k 0.1 0.5` (0.5 s limit, SIGKILL 0.1 s later), and a timeout falls back to the directory's own last component exactly as a failure does. A named pipe planted as `.git/HEAD` or `.git/config` in the pane's directory or an ancestor used to block git indefinitely and freeze the popup list, which reloads every second. The separate directory-existence check was removed, since it could itself block on a dead network mount; `git -C` on a missing directory fails and falls back the same way. Without timeout(1), the git lookup is skipped and the directory name is used. A poisoned pane costs at most about 0.6 s per reload, and several add up. Regression test: `tests/cases/render-display-project-label-fifo-git.sh`. A relative path gets neither a project name
  nor a branch. The derived project name and branch are sanitised before they are rendered. Cost, measured 2026-11-03: one git call per
  distinct directory per render pass, cached within that pass only; about 3 ms of label overhead for
  20 rows sharing one repository directory (about 0.111 s against 0.108 s for the whole
  `render_display` call). Measured for 20 distinct repository directories, 2026-11-03, by the reviewer: about 29 ms extra per render pass over a baseline of about 103 ms (the security audit measured about 130 ms in total), so each distinct directory's git call adds roughly 1.5 ms. Under a non-UTF-8 locale the ellipsis is three cells wide; a branch is shown only
  when the room left after the project name and one separating space holds at least the ellipsis
  plus one character; otherwise the row is the project-only row. The
  four-candidate column-priority assembly 002
  built is removed from this function's body entirely (research.md R6). Implements FR-003
  through FR-005.
- **`format_duration SECONDS`** — new. Writes a short, human-readable duration for a
  non-negative integer count of seconds ("3s" under a minute, "1m 12s" under an hour, "2h 05m"
  beyond that — the exact thresholds and formatting are an implementation choice, not a spec
  requirement, and any reasonable, testable scheme satisfies FR-008). A negative, empty or
  non-numeric argument degrades to a fixed placeholder rather than erroring, the same tolerant
  convention `render_display`'s own `WIDTH` argument already established. Implements the
  formatting half of FR-007/FR-008; the gathering half (reading `state.tsv`'s `changed_at` and
  computing elapsed seconds) is `scripts/preview.sh`'s job (section 4, below).
- **`parse_git_status`** — new. Reads `git status --porcelain --branch`'s raw text on standard
  input and writes `branch\tdirty` to standard output: `dirty` is `1` when any line beyond the
  first `## ...` header line is present in the input, `0` otherwise. Empty or unparseable input —
  covering both "not a git repository" and "git is not installed," which produce indistinguishable
  empty output and do not need to be told apart — writes a fixed "not available" sentinel in
  place of `branch`, with `dirty` empty, rather than an error or a blank line. Never invokes
  `git` itself; the gathering half (running the command, resolving the working directory, the
  memo-file gate in R4) is `scripts/preview.sh`'s job. Implements the formatting half of FR-007's
  git fields and all of FR-010.
- **`render_info WIDTH LINES NAME SESSION WINDOW PANE PATH TITLE STATE DURATION_SECONDS
  GIT_BRANCH GIT_DIRTY PID COMMAND`** — new. Every argument is an already-resolved plain scalar;
  this function calls no tmux command and no git command. Its free-text fields (`NAME`, `SESSION`,
  `WINDOW`, `PANE`, `PATH`, `TITLE`, `GIT_BRANCH`, `PID`, `COMMAND` — every argument except `STATE`,
  a fixed-vocabulary enum, `DURATION_SECONDS`, validated by `format_duration` itself, and
  `GIT_DIRTY`, a fixed `0`/`1`/`unknown`/empty — `parse_git_status`'s own `0`/`1`/empty, plus the
  `unknown` sentinel `scripts/preview.sh`'s `_tmuxai_git_branch_only` writes instead whenever the
  repository assigns a content filter to a tracked path, or contains a submodule (security audit,
  2026-09-24; section 4's own filter-detection/submodule-detection entries, below, have the full
  account)) are sanitised — control and escape
  bytes stripped — before they are measured, shortened or fitted, which is what guarantees the
  fixed line count below and prevents terminal styling left open by a value originating outside
  this plugin. Writes the information
  area's multi-line text block to standard output: one line combining the status glyph
  (`status_render`/`_tmuxai_status_glyph_plain`, satisfying FR-018's "identifiable by glyph
  shape... in both the list and the information area") with `STATE` in words and
  `format_duration DURATION_SECONDS`; one line for `NAME`; one line combining `SESSION`,
  `WINDOW`, `PANE`; one line for `PATH`, elided with `elide_middle` when it exceeds `WIDTH`; one
  line for `TITLE`, elided with `elide_end` when it exceeds `WIDTH`; one line combining
  `GIT_BRANCH` (elided with `elide_end` when overlong) and `GIT_DIRTY` stated as a word — "clean" or
  "uncommitted" for `GIT_DIRTY`'s ordinary `0`/`1` — or, when `GIT_DIRTY` is the fixed sentinel
  `unknown` (security audit, 2026-09-24), the branch is still shown but followed by the word
  "unknown" in place of "clean"/"uncommitted," deliberately given no dirty-state colouring of its
  own so it cannot be mistaken for either verdict at a glance — this is the third, distinct outcome
  the git line can render, alongside "clean"/"uncommitted" and the "not available" sentinel case
  next; or the "not available" sentinel text as-is when `GIT_BRANCH` already carries it,
  in which case `GIT_DIRTY` gains no word of its own; one line combining `PID` and
  `COMMAND` (elided with `elide_end` when overlong), labelled as the pane's own per FR-011. Every
  labelled line's fixed label text — "name", "loc", "path", "title", "git" and "pane pid" — is
  rendered dimmed (`_tmuxai_dim`/`_tmuxai_label_line`, `scripts/lib.sh`), never the value beside
  it, so the label reads as scaffolding distinct from the data it introduces; `NO_COLOR` suppresses
  this the same way it suppresses every other colour this feature and 002 already draw with.
  Every
  line is padded/truncated to `WIDTH` the same way `render_display`'s own `_tmuxai_fit_width`
  already does (reused, not reimplemented). `LINES`, when present and a positive integer, is
  advisory only in this design (research.md R10's last bullet) — `render_info` always emits its
  full fixed set of lines regardless of `LINES`; trimming to fit an actual height shortfall is
  `scripts/preview.sh`'s job, by simply printing however many of `render_info`'s lines the
  remaining `$FZF_PREVIEW_LINES` budget allows before drawing the rule and the preview body below
  it. Implements FR-007, FR-008, FR-011, FR-012, and (jointly with `status_render`) FR-018's
  information-area half.
- **`strip_sgr STR`** — new (code review, 2026-09-23). Writes `STR` with every complete `ESC [
  ... <letter>` sequence removed, an incomplete or truncated sequence left alone. Extracted out of
  `scripts/preview.sh`, where this exact transform used to live inline as a `sed` call with its own
  correctness unreachable by `tests/run.sh` (that runner only sources and exercises
  `scripts/lib.sh`), into this one named, directly-tested function (`tests/cases/strip-sgr.sh`). It
  is the entire mechanism by which the list and the information area agree on a pane's Activity
  State: `scripts/preview.sh` runs `waiting_matched`'s exact-string match against a
  `strip_sgr`-stripped copy of the pane's captured content, the same plain basis
  `scripts/list-agents.sh`'s own (never-`-e`) capture already gives the lister, so a waiting marker
  an agent styles with colour no longer makes the two regions disagree about the same pane's state
  at the same moment. No change to what is computed, only to where it is defined and proven.
- **`_tmuxai_sanitize_bulk_row PANE_REF AGENT SESSION WINDOW PANE TITLE PATH`** (and its no-fork
  sibling `_tmuxai_sanitize_field_into`) — new (security hardening, owner direction following a
  security audit's recommendation, 2026-09-23). Writes the same seven values back, tab-separated in
  the same order, each individually passed through `_tmuxai_sanitize_field`'s byte-removal rule.
  `scripts/list-agents.sh` calls this once per pane, sweeping every field of that pane's row —
  `path` included, already sanitised once at its own per-pane fetch site (section 1, above), swept
  again here harmlessly — before handing the row to `render_row`, so no control byte reaches the
  rendered stream regardless of what tmux version is installed or how it behaves: today, session,
  window and title are protected only because this tmux version rejects a control byte when a
  session or window is named or a pane title is set, and agent only because this tmux version
  reports it empty rather than raw when it would otherwise carry one — both MEASURED true, neither
  specified anywhere, and nothing before this sweep enforced either from inside this codebase.
  **Deliberately not folded into `filter_valid_rows` or `render_row`** (the two pure functions this
  row already passes through — a third, `group_rows`, has since been removed; see its own entry,
  below): `_tmuxai_sanitize_field`'s own control-byte stripping
  is conditional on the active locale, and folding the sweep into either of those two would make
  their existing byte-for-byte tests (`tests/cases/filter-valid-rows-hostile-titles.sh` in
  particular) silently depend on the ambient locale, where nothing about their own documented
  contract does. Kept as its own function, called once by `scripts/list-agents.sh`, instead.
  **Rewritten for performance** (2026-09-23): the original form called `_tmuxai_sanitize_field`
  once per field — seven forked subshells per pane — measured costing roughly 226ms for twenty
  panes and 567ms for fifty, against a refresh tick that runs once a second. `_tmuxai_sanitize_field_into`
  performs the identical byte-class removal as pure bash parameter expansion, writing into the
  caller's own named variable instead of printing, so the sweep costs zero subshell forks per
  field; measured after the rewrite at roughly 27ms for twenty panes and 76ms for fifty. The
  guarantee (every C0/DEL byte removed unconditionally; the C1 range removed only under the
  non-UTF-8 fallback locale) and the output bytes are byte-for-byte identical before and after this
  rewrite. **CORRECTED CLAIM** (code review, 2026-09-23): this entry used to say
  `tests/cases/sanitize-bulk-row.sh` covers both halves of that guarantee. False: that file's own
  hostile- and clean-row cases exercise the C0/DEL removal only and never set a non-UTF-8 locale or
  feed a C1 byte — the no-fork C1-under-non-UTF-8 branch (`_tmuxai_sanitize_field_into`) went
  entirely unpinned until `tests/cases/sanitize-bulk-row-c1-non-utf8.sh` (new) was added to cover
  it directly.
- **`list_column_width FZF_COLUMNS FZF_PREVIEW_COLUMNS`** — new (regression fix, code review,
  2026-09-23). Pure arithmetic behind `scripts/list-agents.sh`'s `every(1)` reload: that reload
  bind used to pass fzf's own `$FZF_COLUMNS` straight through as the list column's width, but
  fzf's manual states `$FZF_COLUMNS` is the whole finder's width, preview window included — always
  too wide for the list column alone, so eliding never triggered and fzf silently hard-truncated
  the row instead. The fix subtracts `$FZF_PREVIEW_COLUMNS` (also exported to every child process
  fzf spawns, reporting the preview window's own column count when a preview is visible, empty
  when it is not) plus a small MEASURED overhead when the preview is showing, or a smaller MEASURED
  overhead alone when it is not, from `$FZF_COLUMNS`. Both overhead figures were read back from a
  running, borderless fzf instance at the exact `--preview-window`/`--margin`/`--padding` values
  `scripts/popup.sh` uses. Tolerant, the same convention `render_display`'s own `WIDTH` argument
  already established: an absent, empty or non-numeric `FZF_COLUMNS` writes the empty string, so
  the caller falls through to `render_display`'s own built-in default rather than this function
  guessing one; `FZF_PREVIEW_COLUMNS` absent, empty, non-numeric or not a positive integer is read
  as "the preview is not currently visible," never as an error. The result is floored at 0, never
  negative. `tests/cases/list-column-width.sh` covers it.
- **`preview_body_height TOTAL_LINES INFO_HEIGHT`** — new (UI defect fix, owner-reported,
  2026-09-23). The preview body was showing content from far earlier in a pane's history because
  `scripts/preview.sh` bounded its capture only from the top (a fixed distance above the visible
  screen) and printed all of it, so fzf's own bottom-up clipping cut away the live, current content
  and kept the oldest part instead. Part of the fix: size the body to exactly what remains below
  the information block and the one-line rule (FR-002), so `scripts/preview.sh` can bound its own
  `capture-pane` call to that many lines, anchored to the pane's current bottom, rather than
  guessing — this is the "height budget" section 4 (below) describes. Writes `TOTAL_LINES` minus
  `INFO_HEIGHT` minus 1 (the rule) to standard output, floored at 0 rather than ever going
  negative: a preview region too short to fit the information block and the rule leaves nothing for
  the body, which is a valid answer, not an error. Tolerant of an absent or non-numeric
  `TOTAL_LINES`/`INFO_HEIGHT`, the same convention `render_display`'s own `WIDTH` argument already
  established: either one degrades to 0. `tests/cases/preview-body-height.sh` covers it.

`summarize_counts`, `elide_middle`, `elide_end`, `cell_width`,
`_tmuxai_utf8_locale`, `_tmuxai_fit_width`, `_tmuxai_fit_width`'s tolerant-`WIDTH` convention,
`render_row`, `classify_state`, `read_cache`,
and `shell_quote` are all byte-for-byte unchanged (`filter_valid_rows`, previously listed here, is
now its own "not unchanged" entry below; `group_rows`, also previously listed here, is removed
entirely — see its own entry below). Every existing test
case in `tests/cases/` other than `render-display.sh` and `render-display-extensions.sh`
(research.md R8 — owner sign-off needed before either is touched) and the new test cases exercising
the departures and additions recorded in this section continues to exercise exactly the behaviour
it already exercises, since none of those remaining functions' inputs or outputs change.

- **`order_rows`** — not unchanged; its sort key changed on 2026-11-06 (owner decision, FR-003 as
  amended 2026-11-06). It still reads the eight-field rows and writes each back with every field
  byte-identical, so the only change is order. Rows are now sorted by project name, then branch,
  then window and pane, instead of by session, window and pane. Project name and branch are not
  input fields: they are derived from the path (field 8) by `_tmuxai_project_branch_into` (see
  `render_display WIDTH` above), looked up once per distinct path per run. Project and branch sort
  as bytes under `LC_ALL=C`; window and pane sort numerically on their leading integer, as before.
  Session (field 4) no longer takes part in ordering, and rows are no longer grouped by session.
  The test cases for this order are `tests/cases/stable-order.sh` and
  `tests/cases/lister-order-project-branch.sh`.
- **`waiting_matched`** — not unchanged; an accepted departure from the "unchanged" list above
  (Phase 7 convergence, `tasks.md` T033). The function's own comment already promises it tolerates
  an agent name absent from its table, but an empty name instead indexed its associative array
  with an empty subscript, which the shell reports as a diagnostic naming `lib.sh` and a line
  number rather than a value — a trace that reaches the user's screen whenever this happens inside
  `scripts/preview.sh`, since a preview command's standard error is displayed inside the preview
  window, which Constitution Principle III forbids. The fix is made in the function itself, so its
  documented tolerance is true for every caller, rather than patched again at whichever call site
  next exposes it. This cannot change the result for any input that previously produced a value:
  an empty name previously produced a shell diagnostic instead of a result, never a value a caller
  could have depended on. The owner ratified this departure from this section's "unchanged" list.
- **`status_render` and `_tmuxai_status_glyph_plain`** — not unchanged; an accepted departure from
  the "unchanged" list above (Phase 8 convergence, `tasks.md` T038), on the same precedent as
  `waiting_matched`'s own departure under T033. Their status-glyph and status-colour lookup tables
  raised a shell diagnostic naming `lib.sh` and a line number when indexed with an empty state — a
  trace that reaches the user's screen whenever it happens inside `scripts/preview.sh`, which
  Constitution Principle III forbids. The fix is made inside the two functions themselves, not at
  any call site, so every caller is protected rather than one. This cannot change what any
  recognised state renders as. The owner accepted this departure on the precedent T033 already
  established.
- **`write_cache`** — not unchanged; an accepted departure from the "unchanged" list above (Phase 7
  convergence, `tasks.md` T034). Its comment described only the per-pane fingerprint records
  `scripts/list-agents.sh` writes to `state.tsv`, the caller it was originally written for; this
  feature also made it the writer for `git-status.tsv`'s single-line `path`/`branch`/`dirty`
  record (section 5, below — `path`, not `pane_ref`, since a later defect fix, 2026-09-24,
  re-keyed the memo; see section 5's own amended entry), a second caller with a different record
  shape the comment gave no reader any way to learn about. The function's own behaviour is unchanged for both callers — read
  standard input, write it verbatim to the path given as `$1`, replacing the file's entire prior
  content — only the comment was incomplete. The fix updates the comment to describe both callers
  rather than only the first.

  **CORRECTED CLAIM** (spec review, 2026-09-24): the paragraph above overstates how complete that
  fix is. `scripts/lib.sh`'s own `write_cache` comment, checked directly, still names the second
  caller's record shape `pane_ref/branch/dirty` — the pre-2026-09-24 field name this same
  document's own section 5, below, and `data-model.md`'s "Memoized Git Lookup" entity both record
  as superseded by `path/branch/dirty` once the memo was re-keyed. The caller-count fix this
  paragraph describes did happen; the later field-name fix did not reach this particular comment,
  which is a defect in `scripts/lib.sh` itself — out of scope for a spec-only correction — not a
  further inaccuracy in what this document states about it, now that this paragraph no longer
  implies the comment is current in every respect.

  **Amended further** (code review, 2026-09-23): the mechanism behind "write it verbatim to the
  path given as `$1`, replacing the file's entire prior content" itself changed, though the
  function's interface did not. It used to truncate `$path` in place and stream standard input into
  the now-empty file, not atomically — a concurrent reader could observe `$path` between those two
  moments, truncated to zero bytes or holding only as much of the new content as had been flushed
  so far. This was already a latent race against `scripts/list-agents.sh`'s own once-a-second
  rewrite of `state.tsv` before this feature, but this feature newly makes
  `scripts/preview.sh` a once-a-second reader of that same file, on the same `every(1)` timer, not
  an occasional one — phase-correlating the writer and this new reader at the same one-second
  period rather than colliding only rarely. MEASURED under stress (writer and reader loops both
  firing once a second, sustained): a small but non-zero fraction of reads landed inside the
  truncate/write window and returned partial or entirely empty content, which `read_cache`'s own
  tolerant parsing does not treat as an error — it simply returns fewer or no records, which
  `scripts/preview.sh` renders as a momentarily wrong activity state and duration for a pane that is
  in reality unchanged: wrong output shown with no signal anything is wrong, the silent-wrong-output
  failure Constitution Principle III exists to prevent. Fixed by writing standard input to a
  temporary file in the same directory as `$path`, then renaming that temporary file onto `$path`:
  `mv` between two paths on the same filesystem is POSIX `rename()`, which never exposes a
  partially-written destination, so a reader opening `$path` at any moment gets either the complete
  previous version or the complete new one, never something in between. The function's own interface
  is unchanged by this fix — still reads all of standard input, still replaces `$path`'s entire prior
  content, still reports the same one readable line and non-zero status on failure — only the
  mechanism by which that replacement becomes visible to a concurrent reader is now atomic.
  `tests/cases/write-cache-atomic.sh` covers this.
- **`filter_valid_rows`** — not unchanged; an accepted departure from the "unchanged" list above, on
  the same precedent `waiting_matched`, `status_render`/`_tmuxai_status_glyph_plain` and
  `write_cache` already established above (code review, 2026-09-23). This function gained a shape
  check rejecting any raw line that does not carry exactly the expected number of tab separators for
  a well-formed eight-field record, both narrowing this section's earlier blanket "unchanged" claim
  and falsifying the nearby claim that none of these functions' inputs or outputs change — section 1
  above already describes this same check as added, which this entry corrects the resulting
  contradiction for. The check is defence in depth, not the primary guard: a forgery padded to
  exactly the required tab count defeats it, since a purely local, stateless count performed after a
  hostile newline has already fragmented the stream cannot tell a genuine record from one an
  attacker solved for. The real guard against that now lives in `scripts/list-agents.sh` itself
  (section 1, above), which no longer lets `#{pane_current_path}` — the one field able to carry an
  embedded newline — enter the shared, multi-pane bulk listing at all. This function's own check is
  kept regardless, as its own independent validation of its documented contract, binding on any
  future caller that is not `scripts/list-agents.sh` and so cannot be assumed to have already
  guarded against a fragmenting newline the same way. `tests/cases/filter-valid-rows-shape-check.sh`
  exercises the check directly.
- **`group_rows`** — **REMOVED** (UI defect fix, owner direction, 2026-09-23, `tasks.md` T049),
  superseding the "not unchanged" sanitisation entry this bullet previously recorded. Reported
  defect: the list showed blank, selectable rows between Session Groups; selecting one reached
  `scripts/preview.sh` with a `pane_ref` that was never a real pane, producing "tmuxai: that pane is
  gone". Root cause: `group_rows`'s Spacer Row gave field 1 a non-empty value
  (`#spacer:<session>`), so it survived `filter_valid_rows` and became a genuine, selectable list
  entry. Fixed by deleting the function and its call in `scripts/list-agents.sh`'s pipeline
  (`order_rows | render_display`, `group_rows` no longer between them) rather than patching around
  it: with no spacer to insert, the function had no remaining purpose, and its removal also retires
  the unsanitised-spacer-field finding this bullet used to record, since there is no longer a row
  for that guard to protect. `tests/cases/group-rows.sh` and
  `tests/cases/group-rows-spacer-field-sanitized.sh`, which pinned this function's own contract, are
  both deleted with it.

## 4. The preview/information composer — `scripts/preview.sh`

Substantially extended from 001/002's "print the selected pane's recent content" to "compose the
information area, a rule, and the pane's content, as one stream." Still takes exactly one
argument, the pane reference, exactly as before.

- **Reads, in order, on every invocation**:
  1. `tmux display-message -p -t "$pane_ref" '#{session_name}\x1f#{window_index}:#{window_name}\x1f#{pane_index}\x1f#{pane_current_path}\x1f#{pane_title}\x1f#{pane_current_command}\x1f#{pane_pid}'`
     — one call, seven fields, the metadata half of Agent Detail (data-model.md), joined with the
     Unit Separator byte (0x1F). **Amended from the literal-tab-joined format string this section
     previously documented** (security audit, 2026-09-23): MEASURED, a literal tab is whitespace to
     bash's `read`/`IFS` field splitting regardless of what `IFS` is set to, so two consecutive tabs
     collapsed into a single split point and shifted every field after the gap left by one — and
     because `#{pane_current_path}` is filesystem-supplied free text this plugin does not control,
     and a directory name may legally contain a literal tab, a hostile path could forge a field
     boundary outright, landing attacker-chosen text on the line meant to hold the pane's own pid
     and command. 0x1F is not tab, space or newline, so it never falls into that whitespace-collapsing
     behaviour, and it is not a byte any of these seven fields is expected to contain in ordinary use
     (research.md's own premise for treating "plausible" content, not "impossible" content, as the
     bar — see the next bullet for what happens when a field's content collides with 0x1F anyway).
     An empty `session_name` in the result is the same "pane is gone" signal `popup.sh`'s own T030
     already established (001/002) — checked here before anything else is attempted, exactly the
     guard `preview.sh` already had for its `capture-pane`-based check, now checked earlier and
     shared by both the information area and the preview body (research.md R10).
  2. `tmux capture-pane -p -e -t "$pane_ref"` — no `-S`/`-E`, one screenful only. **Amended from
     the scrollback-bounded form this section previously documented** (DEAD-WEIGHT FIX, code
     review, 2026-09-23): the capture used to reach `-N` lines into scrollback, on the premise that
     it might back a useful "peek." MEASURED, this capture has exactly two consumers, neither of
     which reads more than the visible screen — the existence check immediately below (`capture-pane`
     against a missing target fails, handled there), and, via a `strip_sgr`-stripped copy of its
     content, `waiting_matched`, which only ever inspects the last 5 lines — so the scrollback bound
     never changed either consumer's result and was removed rather than shrunk. Its content, passed
     through `waiting_matched` (with the agent name resolved from `#{pane_current_command}` above)
     and combined with `read_cache`'s `changed_at` for this `pane_ref`, still computes `state` and
     elapsed-seconds via `classify_state`, satisfying the gathering half of FR-007/FR-008 with no
     additional `tmux capture-pane` call for that purpose (research.md R5). It no longer backs the
     printed preview body directly — see items 4 and 5, below, and `preview_body_height`'s own entry
     (section 3, below).
  3. The memo file `git-status.tsv` (data-model.md): if its `path` field equals this invocation's
     resolved working directory (`$path`, from item 1's metadata call), its `branch`/`dirty`
     fields are reused as-is; otherwise the lookup described below runs once, and its
     result — together with `$path` — replaces the memo file's entire content (except when `$path`
     itself contains an embedded newline, in which case the live lookup still runs but the memo is
     left untouched — data-model.md's Memoized Git Lookup entity has the full account). This
     lookup is the only place in this feature `git` is invoked; it happens at most once per
     directory change, never once per tick (research.md R1/R4). The exact number of git
     invocations it makes varies with the branches taken below (whether any filter driver is
     configured at all, whether the repository has a submodule, whether HEAD is detached) rather
     than a single fixed count — this section previously stated a flat "up to five," which does
     not hold once the filter/submodule detection below is counted along every branch it can take.
     **Amended from the `pane_ref`-keyed form this section previously documented** (defect fix,
     owner-reported, 2026-09-24): a pane reference does not identify a directory, and the same pane
     can report a different working directory across invocations simply because the program
     running inside it changed directory; keying on `path` instead ties the memo, and its
     invalidation, to the thing this lookup is actually about.

     Every git invocation the lookup makes below carries the identical two command-line overrides
     — `-c core.fsmonitor=` and `-c core.hooksPath=/dev/null`, explained once, further down, and
     equally applicable to each of them — because a hostile repository's own repository-local
     config governs every one of these calls exactly as much as it governs `status`, not only the
     single call this section previously documented an override on.

     - **Filter detection, rewritten for performance and scope** (owner-reported regression and
       security audit, both 2026-09-24 — superseding the single-pass, whole-tracked-file-list
       design this section previously documented): `_tmuxai_git_has_clean_filter`
       (`scripts/preview.sh`) no longer lists every tracked file up front. It first resolves the
       repository's own top-level directory (`git -c core.fsmonitor= -c core.hooksPath=/dev/null
       -C "$path" rev-parse --show-toplevel`, falling back to `$path` itself if that lookup fails)
       — never the pane's own, possibly nested, subdirectory — because `ls-files -C <a
       subdirectory>` only ever lists paths reachable under that subtree, while the `status` call
       this whole check gates always compares the repository's WHOLE index regardless of which
       subdirectory it is run from; detection scoped only to the pane's subtree used to miss a
       filter assigned anywhere outside it (security audit, 2026-09-24,
       `tests/cases/preview-git-filter-detection-subtree-scope-bypass.sh`), a bypass this rescoping
       closes.

       From that root, `_tmuxai_git_configured_filter_driver_names` enumerates every filter driver
       NAME that actually has a `filter.<name>.clean` or `filter.<name>.process` command configured
       — one `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$root" config -z
       --get-regexp '^filter\..*\.(clean|process)$'`, a pure config read, no tracked file's content
       or attributes touched at all. **When this enumeration finds nothing configured — the
       ordinary case** — no content filter can possibly run for any path no matter what any
       `.gitattributes` assigns, so the per-file scan below is skipped entirely and
       `_tmuxai_git_has_clean_filter` reports "no filter" immediately. **When a driver is
       configured under the empty name**, its mere presence in the enumeration settles "filtered"
       outright, with no per-file match needed: git's own attribute syntax can never assign the
       empty string as a filter value to any tracked path, so an empty-named driver's presence
       alone is conclusive. **Otherwise, with one or more non-empty configured names in hand**,
       `_tmuxai_git_has_clean_filter` resolves the `filter` attribute for every tracked path from
       that same root (`git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$root" ls-files -z`
       piped into `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$root" check-attr --stdin
       -z filter` — the same two calls this section documented before this rewrite, unchanged in
       what they ask git) and matches the configured names against that output in a single
       exact-match pass performed by `grep -z -F -x -q -f <(names)` — a compiled tool run once,
       never a per-file bash loop. The match is `-x` (whole NUL-delimited record must equal a name
       exactly) and `-F` (names matched as literal strings, never as a glob or regex, since driver
       names are attacker-controlled), and is checked against every field of each
       path/attribute-name/value record `check-attr` writes, not the value field alone, so a
       tracked path that happens to share text with a configured driver name is also (harmlessly,
       conservatively) flagged as filtered.

       **Why this replaced the previous per-file design**: the previous version listed every
       tracked path and walked `check-attr`'s own output one record at a time in a bash `while
       read` loop, checking each distinct attribute VALUE found against git's configuration with
       its own separate round trip. MEASURED against a repository with roughly 160,000 tracked
       files, that walk alone added roughly ten seconds to a single preview render, even though the
       git calls feeding it took a fraction of a second — bash's own per-iteration loop overhead
       over hundreds of thousands of iterations, not git, and the information area rendered nothing
       until it finished, repeating on every highlighted-pane change between two different
       directories. It also trusted `check-attr`'s own attribute-VALUE text as ground truth for
       "is this driver real," which let a driver name that happened to collide with git's own
       sentinel wording for an unassigned attribute (`unspecified`/`unset`) be mistaken for a
       configured driver — closed by the current design checking configuration first, never
       attribute-value text (security audit, 2026-09-24,
       `tests/cases/preview-git-filter-name-collision-bypass.sh`).

       **Fail-closed, at every step**: enumeration's own exit status is checked (an ambiguous
       `git config` exit — neither its documented "matches found" nor "no matches" status —
       resolves to "filtered," never "no filter"), as is each of `ls-files` and `check-attr`'s exit
       status in the per-file pass, and `grep`'s own exit status (anything other than its
       documented "no match" resolves to "filtered"); an enumeration that reports success but
       somehow yields no captured names is treated the same way. Every one of these is
       `tests/cases/preview-git-detection-step-failure-fails-closed.sh` and
       `tests/cases/preview-git-detection-enumeration-output-lost-fails-closed.sh`'s own coverage.
       **No temporary file is created anywhere in this detection.** The enumeration's own
       NUL-delimited `git config` output, and the per-file pass's NUL-delimited `check-attr`
       output, are both streamed through anonymous pipes rather than captured to a `mktemp` file —
       superseding an earlier version of this same rewrite that did use `mktemp`, removing the file
       with `rm -f` at every return point, and was MEASURED to still leak files under fzf's own
       kill-and-restart-on-every-highlight-change cycle, since `SIGKILL` gives a script no chance to
       run its own cleanup code (security audit, 2026-09-24,
       `tests/cases/preview-git-detection-temp-files-not-leaked-on-kill.sh`). An anonymous pipe is
       torn down by the kernel the instant both ends close, including on `SIGKILL`, so there is
       nothing left for a kill to strand.
     - **When the repository is found to have a filter assigned** (by any of the three routes
       above: nothing configured is the only "no filter" outcome; an empty-named driver, a matched
       non-empty name, or any failed/ambiguous step all resolve to "has a filter") **or contains a
       submodule** (new, see below), the working-tree comparison is skipped entirely for that
       directory, and `_tmuxai_git_branch_only` (`scripts/preview.sh`) obtains only the branch:
       `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$path" symbolic-ref --quiet --short
       HEAD`, falling back, for a detached HEAD, to `git -c core.fsmonitor= -c
       core.hooksPath=/dev/null -C "$path" rev-parse --short HEAD` — both pure ref/object-database
       lookups that read no tracked file's content either, so neither can invoke a clean filter.
       The result is written as `branch\tunknown\n`, the same shape `parse_git_status` produces
       except `dirty` is always the fixed sentinel `unknown`, never a real `0`/`1`, since no
       working-tree comparison ever ran to produce one — rendered by `render_info` (section 3,
       above) as the branch followed by the word "unknown" rather than "clean"/"uncommitted". The
       accepted cost: a repository that assigns a content filter to any tracked path — git-lfs
       among them — or contains a submodule, shows its branch but never its dirty state.
     - **Submodule detection, new** (security audit, 2026-09-24): ordinary `status`, run at a
       superproject's own root or any of its subdirectories, also checks each of the
       superproject's submodules for their own dirty state — git running inside the submodule's own
       working tree, consulting the submodule's own attributes and own local configuration exactly
       as it would for any ordinary repository. A content filter assigned inside a submodule is
       invisible to the filter detection above no matter how widely its own scope is drawn:
       `ls-files` reports a submodule as one opaque gitlink entry, never the submodule's own tracked
       file contents. MEASURED: a filter inside a submodule fired during the `status` call below
       (`tests/cases/preview-git-submodule-filter-executed.sh`). Recursing into the submodule's own
       repository and repeating the entire filter-detection check there was rejected as the same
       recursive problem `status` itself has, just moved one layer up. The execution route is closed
       on the `status` call itself, below, with `--ignore-submodules=all`, MEASURED to stop it
       outright; but that flag alone leaves a rendering problem, since a `status` limited to the
       superproject's own tracked files can legitimately come back "clean" while an entire
       submodule's worth of state was never examined. So `_tmuxai_git_has_submodule`
       (`scripts/preview.sh`) asks one further, non-recursive, non-executing question — from the
       same repository-root resolution the filter check uses, does the repository contain ANY
       submodule at all — via `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$root"
       ls-files -z -s`, a pure index listing whose leading mode field is the fixed gitlink value
       `160000` for a submodule entry, matched with a single `grep -zqE '^160000 '` pass (a compiled
       tool, not a per-record shell loop, for the identical performance reason as the filter check
       above — this walk was measured as the other half of the same roughly-ten-second cost against
       a ~160,000-tracked-file repository). Finding one routes this call through
       `_tmuxai_git_branch_only` exactly like a detected content filter, regardless of whether that
       submodule itself assigns any filter, since this script cannot tell the difference without the
       recursion it was told not to build. `ls-files`'s own exit status is checked; a non-zero exit
       resolves to "has a submodule," fail closed, exactly like the filter check's own step-by-step
       guards.
     - **Otherwise** (no filter configured anywhere in the repository, and no submodule present),
       `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$path" status --porcelain --branch
       --ignore-submodules=all 2>/dev/null` is run, piped through `parse_git_status` (section 3).
       **`--ignore-submodules=all`, new** (security audit, 2026-09-24): this is what actually stops
       `status` from descending into a submodule's own working tree and running a filter it might
       assign there — the submodule-detection routing above closes the separate, honest-rendering
       problem that closing the execution route alone would leave (a "clean" verdict that never
       looked at a submodule's own state), not the execution route itself. On the command line for
       the identical reason the two overrides below must be command-line values rather than
       repository-local config — a submodule's own `.gitmodules` `ignore=` setting, or the
       superproject's own local `submodule.<name>.ignore`, cannot outrank a command-line flag. The
       accepted cost this flag itself introduces: a change made inside a submodule's own working
       tree no longer makes this `status` report the superproject as having uncommitted changes;
       only the superproject's own tracked paths are compared.

     **`-c core.fsmonitor=`** (security audit, 2026-09-24): a repository can set
     `core.fsmonitor` in its own repository-local config to an arbitrary external command, which
     git runs itself, as this script's user, during an ordinary `status` — MEASURED directly
     against an untrusted repository with `core.fsmonitor` pointed at a marker script. This flag
     must be on git's own command line, not in the environment, since command-line `-c` values are
     the one place repository-local config cannot override in turn. **`-c
     core.hooksPath=/dev/null`** (security audit, 2026-09-24 — this section previously
     documented only the `core.fsmonitor` override, leaving this second one undocumented): a
     second, independent route to running a repository-chosen command stayed open even with
     `core.fsmonitor` overridden — git's own `post-index-change` hook, run whenever this `status`
     call itself writes an updated index (MEASURED: fires on the very next status after a commit,
     and again once a tracked file's mtime changes and status performs its own stat-refresh index
     write). This is not gated by `core.fsmonitor` at all, and is reachable two ways with no
     command-line closure until this fix: git's default hook directory, `.git/hooks/`, lives
     inside the repository, so a hostile repository owner need not touch any config to place a
     hook there; separately, the repository's own local `core.hooksPath` can redirect git to any
     other repository-owned directory. Every hook git might run during this same call — including
     `post-index-change` — resolves through that one `core.hooksPath` root, so overriding it once
     on the command line (not the environment, for the identical reason `core.fsmonitor` above
     must be a `-c` value) closes every hook by name rather than naming them one at a time.
     Pointed at `/dev/null`, guaranteed to hold nothing executable; MEASURED output byte-identical
     to the unpatched call on ordinary repositories, clean and dirty, on a non-default branch.
  4. **REMOVED** (DEFECT FIX, UI, owner-reported, 2026-09-24 — see item 5's own amendment
     immediately below for why). This section previously documented a fourth read here, `tmux
     display-message -p -t "$pane_ref" '#{pane_height}'`, issued to learn the pane's own current
     height so the body capture below could be anchored to its bottom. `scripts/preview.sh` no
     longer issues this call at all: the anchor it fed is now computed locally from content the
     script has already captured (item 2, above), with no additional tmux round trip.
  5. `tmux capture-pane -p -e -t "$pane_ref" -S "$_tmuxai_body_start" -E
     "$_tmuxai_content_end_row"` — a second, independently bounded capture, new in this feature
     (DEFECT FIX, UI, owner-reported, 2026-09-23): the preview body used to come from item 2's own
     capture, bounded only from the top and anchored a fixed distance above the pane's visible
     screen, so fzf's bottom-up clipping of an oversized result kept the oldest part and dropped
     the pane's current, live content. **Amended from anchoring `-E` to `-`, the pane's own
     current bottom, and computing `_tmuxai_body_start` from `#{pane_height}` (item 4), as this
     section previously documented** (DEFECT FIX, UI, owner-reported, 2026-09-24): anchoring to
     the pane's live bottom assumes the pane's own content always reaches the bottom of its
     screen, which holds only for a busy pane — a pane that has produced only a few lines leaves
     everything below them blank, so that fixed offset landed inside the blank remainder instead
     of anywhere the real content sits, and the captured body came back empty even though the
     pane plainly had output. Fixed by anchoring to the content's own end row instead:
     `_tmuxai_content_end_row` is the 0-based row of the last non-blank line in
     `_tmuxai_content_plain` (item 2's already-captured, already `strip_sgr`-stripped content,
     above), found by counting the newlines command substitution left in it — no second tmux
     round trip, and no `#{pane_height}` read (item 4, now removed, above).
     `_tmuxai_body_start` is `_tmuxai_content_end_row` minus `preview_body_height`'s result plus
     one, clamped to never go negative, replacing this section's previous
     `#{pane_height}`-minus-`preview_body_height` arithmetic, per that function's own entry
     (section 3, below).
- **Writes**: `render_info`'s output (section 3), sized to `$FZF_PREVIEW_COLUMNS` and however many
  of its lines fit within the information area's height budget; a one-line rule spanning
  `$FZF_PREVIEW_COLUMNS`, satisfying FR-002; then the preview body — **amended from "001/002's
  existing captured pane content, unchanged in every respect" as this section previously described
  it** (DEFECT FIX, UI, owner-reported, 2026-09-23; see "Reads" items 2, 4 and 5, above, and
  `preview_body_height`'s own entry, section 3, below): the body printed here is now item 5's own
  second, independently bounded capture, sized to exactly `preview_body_height`'s result and
  anchored to the pane's current bottom, never the same capture item 2 uses for the existence check
  and `waiting_matched`. All three pieces are one composed standard-output stream, since fzf offers
  exactly one preview slot for both. **The height budget, amended from "roughly
  20% of `$FZF_PREVIEW_LINES`" as this section previously stated it** (Phase 7 convergence,
  `tasks.md` T030): it is whatever height `render_info`'s content needs, up to the seven lines it
  emits, reserving two lines for the rule above and a minimum of visible preview content beneath,
  clamped so the resulting budget is never negative. FR-007 requires every one of its seven listed
  fields to be shown, and the flat one-fifth this section previously described left room for only
  two of them at the popup's own 15-row floor, five at a thirty-row terminal, six at forty — a hard
  field requirement was judged to outrank a soft proportion. On terminals tall enough for roughly 35
  or more lines of preview height this converges back to the roughly-20% figure on its own, since
  seven lines is itself about a fifth of thirty-five; the departure is only visible on shorter
  terminals. Recorded also in `spec.md`'s amended FR-001, in `research.md`'s R10, and (since
  corrected — this document's list was the one left out) in `data-model.md`'s Layout Region
  entity.
- **Vanished pane, checked once, applied to both regions**: on the `session_name`-empty signal
  from the first `tmux display-message` call above, `preview.sh` writes the single line
  `tmuxai: that pane is gone` and exits, producing neither an information block nor a preview
  body — satisfying FR-014's "both... MUST state this plainly" as one message rather than two
  independently-derived ones that could, in principle, disagree.
- **Unreadable pane metadata, a third degrade path** — new, added by the same amendment recorded
  above (security audit, 2026-09-23). Before splitting the `tmux display-message` result into its
  seven named fields, `preview.sh` counts the 0x1F separator bytes actually returned and requires
  exactly six, the number seven fields must produce. Any other count means at least one field's own
  content still collided with the separator byte, so the split can no longer be trusted to attribute
  each value to the right name — a case the vanished-pane message above does not cover, since the
  pane is not gone, only its metadata is unattributable. Rather than render fields it cannot vouch
  for, `preview.sh` writes the single line `tmuxai: pane metadata could not be read` and exits,
  producing neither an information block nor a preview body, the same shape of response the
  vanished-pane message already established for a metadata problem this script cannot resolve.
  This is Constitution Principle III's "User-facing errors MUST be a single readable line... never
  a raw stack trace or shell trace dump" applied to the one input the 0x1F join cannot fully rule
  out: the separator byte is merely unlikely in these seven fields' ordinary content, not
  impossible, so the count check is what makes the guarantee hold even then.
- **No output yet**: unchanged from 001/002 — an empty (but successfully captured) pane content
  still yields `tmuxai: that pane has produced no output yet` for the preview body specifically,
  with the information area still rendered above it (the pane exists and has real metadata; it
  simply has not produced output), satisfying Story 4's third acceptance scenario.
- **Side effects**: reads pane metadata and content (read-only, unchanged in kind from 001/002);
  reads and, at most once per selection change, writes `git-status.tsv`; reads (never writes)
  `state.tsv` via `read_cache`. Sends nothing to any pane, resizes nothing, interrupts nothing —
  FR-015's "purely observational" guarantee, unchanged, now additionally covering the new git
  subprocess: `git status` is itself a read-only inspection of the working tree, never a mutating
  git operation.

## 5. `git-status.tsv`

New file, alongside 001's `state.tsv`, in the same cache directory.

- **Format**: **amended from a plain `path\tbranch\tdirty` tab-separated line** (security audit,
  2026-09-24 — superseding the description this section previously carried): `path` is no longer
  one of three tab-separated fields at all. A directory name may legally contain a tab or a
  newline, and a strict split on tab is sound only as long as `path` itself never contains one;
  MEASURED (`tests/cases/preview-git-memo-tab-embedded-path-no-false-branch.sh`), a directory
  literally named some OTHER real directory's own full path, plus a tab, plus a forged branch and
  dirty flag, wrote a memo whose read-back first field was byte-identical to that OTHER,
  unrelated directory's own real path — the extra tab(s) already inside `path` shifted where the
  split landed, so the next ordinary invocation for that other directory read the memo as already
  matching and displayed the attacker's forged branch text.

  The file's one line is now `pathlen\tbranch\tdirty\n` followed by `path`'s own raw bytes with no
  trailing newline of their own: `pathlen` is `path`'s byte length (measured with `wc -c`, not a
  character count, so a multibyte path's length is measured in the same unit it is read back with),
  a plain non-negative integer that cannot itself contain a tab or a newline; `branch` is the
  lookup's result (or the "not available" sentinel) and is one of git's own ref names (which
  `git-check-ref-format(1)` forbids from containing a control byte, tab or newline included) or a
  fixed literal sentinel, so it is still safely tab-delimited on its own header line; `dirty` is
  `1`/`0`, the fixed sentinel `unknown` (security audit, 2026-09-24 — written whenever the
  repository assigns a content filter to a tracked path, or contains a submodule, and the
  working-tree comparison was never run; see section 4's own filter-detection/submodule-detection
  entries, above), or empty (when `branch` is the "not available" sentinel). `path`'s own raw bytes
  are read back by exact byte count (`tail -c`/`head -c` against `pathlen`), never by splitting on
  any separator byte `path`'s own content could collide with, so a directory name containing a tab
  is read back correctly rather than merely failing to misattribute to a different directory.

  A `path` containing an embedded newline is never written to, or matched against, the memo at all:
  the live lookup still runs for it on every invocation (so the pane in front of the user is never
  wrong), but the round trip through the memo is skipped, since a byte-exact capture via command
  substitution unconditionally strips any trailing newline byte(s) from what it captures, which
  could otherwise shorten a stored value ending in a newline into something that spuriously matches
  a different, shorter, ordinary path — the same false-match failure mode this whole format change
  exists to close, just for a byte the length-prefix scheme cannot make safe to round-trip at all.

  **Previously amended from `pane_ref\tbranch\tdirty`** (defect fix, owner-reported, 2026-09-24):
  see section 4's own amended entry, above, for why. A memo written by that earlier, pane-ref-keyed
  format has a pane reference (e.g. `%2`) in its path-length position, which does not parse as a
  plain non-negative integer, so it is safely treated as "no memo yet" rather than misread.
- **Written only by `scripts/preview.sh`**, only when the requested working directory differs
  from the file's current `path` (or the file is absent), and — per the newline exclusion above —
  never for a `path` containing an embedded newline. Never written by `scripts/list-agents.sh`.
- **Read only by `scripts/preview.sh`**, on every invocation, to decide whether `git` needs to run
  at all this time.
- **Still safe to delete at any moment.** A missing file reads exactly the same as "no memo yet"
  — the next `preview.sh` invocation computes a fresh result and recreates it, at the cost of one
  extra `git` call, never an error.

## 6. tmux commands issued

001's section 7 and 002's section 5 lists gain two entries, not one as this section originally
read: `scripts/preview.sh` now also issues `tmux display-message`, read-only, once per invocation,
for the metadata fields listed in section 4 above. **Amended** (code review, 2026-09-23, alongside
section 1's departure above): `scripts/list-agents.sh` now also issues `tmux display-message`,
read-only, once per matched agent pane per tick (not once per pane on the server), to fetch that
pane's working directory outside the bulk `tmux list-panes` call — section 1 above records why.
No other tmux command is added by this feature. `git status` is not a tmux command and is listed
separately (section 4/5) as the dependency Complexity Tracking (plan.md) records.

## 7. Options

001's section 8 and 002's section 6 are unchanged. No option is added, renamed or removed by this
feature — the region proportions, the information-area field list, the elision rules, and the
git-refresh cadence are all fixed in `scripts/lib.sh`, `scripts/popup.sh` and
`scripts/preview.sh`, per Principle I and the spec's own Assumptions ("No new user-facing
configuration surface... is added").
