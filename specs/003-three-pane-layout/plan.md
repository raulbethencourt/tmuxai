# Implementation Plan: Three-Region Popup Layout

**Branch**: none — spec directory `specs/003-three-pane-layout` | **Date**: 2026-09-23 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-three-pane-layout/spec.md`

## Summary

The popup currently divides its width between a list and a preview, fifty-fifty by fzf's own
default. This feature redivides it into three regions: a list at roughly 20% of the width
(originally fixed at 30%, then narrowed at the owner's later, explicit request — research.md
R12), and to its right, sharing fzf's single preview slot, an information area at roughly the top 20% of
that region's height and the live pane preview filling the rest, with a rule drawn between them.
The list row itself shrinks to a status glyph, the session name, and a project label (the git
repository the pane works in, FR-003 as amended 2026-11-03) — so everything else it used to carry
(title, working directory, window:pane locator) moves into the
information area, which grows to show all of it plus fields the list never carried at all: the
agent's own name, its full working directory, its pane title, how long it has held its current
state, the working directory's git branch and dirty status, and the pane's process id and
reported command.

The central engineering fact this plan is built around, established by direct measurement rather
than assumed (research.md R1): fzf re-invokes the preview command on every `every(1)` reload
tick, not only when the selection changes, because the list and the information area/preview
share `popup.sh`'s existing once-a-second refresh timer by construction. A git subprocess placed
naively in that command would therefore run once a second regardless of whether the user has
moved the cursor, which is exactly the cost FR-009 forbids and exactly what the plugin's own
refresh cost was already criticised for. The design in this plan solves that with no new fzf
bind and no new persistent-state race: `scripts/preview.sh`, which already receives the selected
pane's reference on every invocation for free, compares it against a one-line memo of the last
pane it computed git status for, and only shells out to git when that memo shows the selection
has actually changed. **Since corrected** (defect fix, owner-reported, 2026-09-24): the memo is
keyed on the resolved working directory, not the pane reference — a pane reference does not
identify a directory, and the same pane can report a different working directory across
invocations simply because the program running inside it changed directory. Keyed on the pane
reference, a directory change under an unchanged pane (or a memo left over from an earlier popup
session) matched on the unchanged pane reference and served a stale branch/dirty reading. See
`scripts/preview.sh`'s own comment at the memo-file gate for the full account.

No new external dependency is introduced. This feature's footprint is `scripts/lib.sh` (one
existing function rewritten to a simpler contract, several new pure functions added — `format_duration`,
`parse_git_status` and `render_info` for this feature's own scope, research.md R7; `strip_sgr` and
`_tmuxai_sanitize_bulk_row`/`_tmuxai_sanitize_field_into` added later, by convergence work recorded
in `contracts/interfaces.md` and `tasks.md`'s Phase 10 — the exact count is deliberately not
restated here, since a fixed number in this summary is what has gone stale each time a function was
added since this paragraph was first written), `scripts/list-agents.sh` (changed: the per-pane
working-directory fetch and field-sanitising sweep recorded in `contracts/interfaces.md` section 1,
not the "unchanged" this paragraph once claimed), `scripts/popup.sh` (the preview-window split and
the initial-width seed change to match the current 20/80 ratio) and `scripts/preview.sh` (extended from
"print the pane's content" to "compose the information area, a rule, and the pane's content," the
one place in this feature that talks to git). One new tiny state file is added, alongside the
existing cache file, for the git-status memo — a deliberate, narrow exception to 002's own
"one file" reading of the constitution, argued in research.md R4 rather than asserted.

## Technical Context

**Language/Version**: bash, unchanged — bash 5, POSIX constructs preferred, bash-only features
used where they earn their keep, same target as 001 and 002.

**Primary Dependencies**: tmux 3.7b and fzf 0.74.2, the same two 001 verified and 002 used more
fully. This feature adds no new dependency to the plugin's own runtime — every new behaviour is
either a pure bash text transform, an existing fzf invocation flag given a different value
(`--preview-window`), or a call to `git`, which this plan treats explicitly as a dependency
decision rather than a silent addition (see below). `$FZF_PREVIEW_LINES`/`$FZF_PREVIEW_COLUMNS`,
confirmed present in the installed fzf's own manual page (research.md R2) and relied on to size
the information-area/preview split without guessing it, are long-standing fzf features
(documented, unversioned in the manual, no changelog entry found suggesting they postdate the
plugin's 0.73.0 floor) — nothing here raises that floor.

**New dependency, recorded per Principle III**: `git`, invoked only from `scripts/preview.sh`,
only when the selection has changed since the memo file's last entry (research.md R3/R4). This is
not a silent addition — the spec itself requires the working directory's git branch and dirty
status (FR-007), which cannot be produced any other way, and the constitution's own bar for
adding a dependency ("record in this repository what it buys and why tmux alone is
insufficient") is met plainly: tmux has no concept of a working directory's version-control
state, only of the directory path itself, so git is the only tool that can answer FR-007's git
fields at all. `git`'s absence degrades to the same "no git information available" plain-text
state a non-repository directory produces (FR-010) — never a hard failure — so a machine without
git installed still runs the rest of the popup unaffected.

**Security consideration, not identified during this plan's own writing** (security audit,
2026-09-24): a repository can set `core.fsmonitor` in its own repository-local config to an
arbitrary external command, which `git` runs itself, as this script's user, during an ordinary
`git status` — MEASURED directly, an untrusted repository with `core.fsmonitor` pointed at a
marker script had that script run by the exact `git -C <path> status --porcelain --branch`
invocation this feature's own design calls for. Asking git about a directory this plugin does not
control can therefore cause git to run a command that directory's own repository chose, not one
this plugin chose. Fixed by adding `-c core.fsmonitor=` to the invocation, which must be on git's
own command line rather than in the environment, since command-line `-c` values are the one place
repository-local config cannot override in turn. See `scripts/preview.sh`'s own comment at the git
invocation for the full measurement and the two approaches that were tried and MEASURED not to
work (`--no-optional-locks`, redirecting global/system config).

**A second security consideration, found the same day and initially left out of this section**
(security audit, 2026-09-24): overriding `core.fsmonitor` alone does not close every route to a
repository-chosen command. Git's own `post-index-change` hook runs whenever this same `status`
call writes an updated index — MEASURED: on the very next status after a commit, and again once a
tracked file's mtime changes and status performs its own stat-refresh index write — and is not
gated by `core.fsmonitor` at all. It is reachable with no configuration whatsoever, via git's
default `.git/hooks/` directory inside the repository, and separately via the repository's own
local `core.hooksPath` redirecting to another repository-owned directory; every hook git might run
during this call, `post-index-change` included, resolves through that one `core.hooksPath` root.
Fixed by also adding `-c core.hooksPath=/dev/null` to the same invocation, on the command line for
the identical reason `core.fsmonitor` above must be, which closes every hook by name at once
rather than naming them individually; MEASURED output byte-identical to the invocation without
this override on ordinary repositories. `scripts/preview.sh`'s own comment at the git invocation
carries the full measurement for this override as well, alongside the first.

**A third security consideration, found the same day, that neither override above closes**
(security audit, 2026-09-24): a repository can assign a content filter to a tracked path through a
COMMITTED `.gitattributes` file, then name that filter's actual `clean` command only in its own
repository-LOCAL config (`filter.<name>.clean`). Git runs that command itself, as this script's
user, while deciding whether a filtered path is modified — during the same `status` call the two
overrides above already guard. This is a THIRD, independent execution route through that call, and
unlike `core.fsmonitor` and `core.hooksPath`, no command-line override can close it: the filter's
NAME is the attacker's own choice, so there is no fixed config key to blank out in advance the way
`-c core.fsmonitor=` or `-c core.hooksPath=/dev/null` blank out a route with a fixed name. Closed
instead by detection, never by comparing any file's content — but the detection mechanism itself
has since changed substantially from the per-file design this paragraph originally described, and
the account below reflects `scripts/preview.sh` as it stands today rather than that earlier design
(see `contracts/interfaces.md` section 4 for the full step-by-step account, and
`tasks.md`'s Phase 16 for what this correction traces to).

**Since corrected** (performance fix, owner-reported regression, and a further security audit, both
2026-09-24): the original detection walked every one of the repository's tracked paths in a bash
loop over `check-attr`'s own output, MEASURED to add roughly ten seconds to a single preview render
against a repository with on the order of 160,000 tracked files, leaving the information area blank
for that long on every highlighted-pane change — bash's own per-iteration loop overhead, not git,
which produced the same output in a fraction of a second. Detection is now two-staged, cheap in the
ordinary case, and scoped correctly:
1. `scripts/preview.sh` first enumerates every filter driver NAME that actually has a
   `filter.<name>.clean` or `filter.<name>.process` command configured — a single, pure
   `git config --get-regexp` read, no tracked file ever inspected. When nothing is configured, which
   is the ordinary case, no content filter can possibly run for any path no matter what any
   `.gitattributes` assigns, so the whole per-file scan is skipped outright.
2. Only when at least one driver is configured does it resolve the `filter` attribute for every
   tracked path (`ls-files -z` piped into `check-attr --stdin -z filter`, both still carrying the
   two overrides above), scoped from the repository's own top-level directory rather than the
   selected pane's own subdirectory, and match the results against the configured driver names in a
   single exact-match pass performed by `grep` (a compiled tool), never a per-file shell loop. A
   driver configured under the empty name settles the repository as filtered outright, with no
   per-file match needed to confirm it, since git's own attribute syntax can never actually assign
   the empty string as a filter value to any tracked path.

This redesign also closed two bypasses a further audit found in the interim per-file version: a
driver name that happened to collide with git's own sentinel wording for an unassigned attribute
("unspecified"/"unset") used to be trusted as if it were a real, configured driver — ground truth is
now git's own configuration, checked first, never attribute-value text. And detection scoped only to
the pane's own subdirectory (`ls-files -C <pane's own path>`) missed a filter assigned elsewhere in
the repository, while the `status` call this whole check gates always compares the repository's
whole index regardless of which subdirectory it is run from; detection is now scoped to the
repository's own top level for the identical reason `status` itself is. Every step's exit status is
checked, and any failure or inconsistency — an ambiguous `git config` exit, a failed `ls-files` or
`check-attr`, an enumeration that reports success but yields no names — resolves to treating the
repository as filtered, fail closed rather than fail open, exactly as before. Nothing is written to a
temporary file anywhere in this detection any more, closing a narrower finding of its own: the finder
driving this preview command (fzf) kills and restarts it on every highlight change, so a `mktemp` file
this detection used to create could be, and was measured to be, stranded under `kill` with no chance
to run its own cleanup code; an anonymous pipe carries the same NUL-delimited data with nothing left
behind for a kill to strand.

The accepted cost, unchanged by this redesign: a repository that assigns a content filter to any
tracked path — git-lfs among them — shows its branch but never its dirty state.

**A fourth security consideration, found the same day** (security audit, 2026-09-24): ordinary
`status`, at a superproject's own root or any of its subdirectories, also checks each of the
superproject's submodules for their own dirty state — git running inside the submodule's own working
tree, consulting the submodule's own attributes and own local configuration exactly as it would for
any ordinary repository. A content filter assigned inside a submodule is invisible to the
filter-detection above, however widely that detection's own scope is drawn: `ls-files` reports a
submodule as one opaque gitlink entry, never the submodule's own tracked file contents. MEASURED: a
filter inside a submodule fired during the ordinary `status` call this feature already runs.
Recursing into the submodule's own repository and repeating the entire filter-detection check there
was considered and rejected — the same recursive problem `status` itself has, just moved one layer
up. Closed instead by stopping `status` from descending into any submodule at all,
`--ignore-submodules=all` on the command line, MEASURED to stop the route outright. That flag alone
leaves a rendering problem: a `status` limited to the superproject's own tracked files can
legitimately come back "clean" while an entire submodule's worth of state was never examined — true
of the files actually compared, misleading about the directory as a whole. So a repository containing
any submodule at all (detected the same non-executing way as a gitlink entry in the index, via
`ls-files -z -s`, regardless of whether that particular submodule assigns a filter) is routed through
the same branch-only path the content-filter route already uses — `contracts/interfaces.md` section 4
has the full account. **The combined accepted cost**: a repository with a configured content filter,
git-lfs among them, or with any submodule at all, shows its branch but an unknown dirty state.

**Storage**: the existing cache file (001, extended by 002's `#counts` line) is unchanged by this
feature. One new file is added, `git-status.tsv`, in the same cache directory, holding the last
working directory a git lookup was computed for and that lookup's result. Written and read by
`scripts/preview.sh` only — no other script touches it — rewritten in full on each git lookup, safe
to delete at any time (research.md R4 for why this is a second file rather than a line prepended to
the existing one, and why that is not 002's R10 repeated). **Since corrected** (defect fix,
owner-reported, 2026-09-24): the memo's first field was originally the pane reference, not the
working directory; see this document's own Summary, above, for why that was wrong and how it was
fixed. **Since corrected again** (security audit, 2026-09-24): the memo's on-disk shape is no longer
a plain tab-separated `path/branch/dirty` line either — a directory name may legally contain a tab or
even a newline, which broke a strict tab split and, for an embedded tab, was MEASURED to make one
ordinary directory read back another, unrelated directory's forged branch. The memo's header line now
holds `path`'s own byte length (a plain integer, which cannot itself contain a tab or newline)
alongside `branch` and `dirty`, followed by `path`'s own raw bytes read back by exact byte count
rather than by splitting on any separator byte `path` could collide with; `contracts/interfaces.md`
section 5 has the exact shape. A path containing an embedded newline is never written to, or matched
against, the memo at all — command substitution's own trailing-newline stripping could otherwise
shorten a stored value ending in a newline into something that spuriously matches a different,
shorter path, so the round trip is skipped entirely for such a path rather than risk that failure
mode; the live lookup still runs for it on every invocation, so the pane in front of the user is
never wrong, only uncached.

**Testing**: the same dependency-free runner (`tests/run.sh`). Two new pure functions
(`format_duration`, `parse_git_status`) are fixture-testable with no tmux, no fzf and no git
binary required to run the tests themselves (research.md R7). `render_display`'s rewritten body
is exercised by the existing runner too, but its two existing test files assert the *previous*
five-column contract and will fail once this feature is implemented — flagged explicitly below
and in research.md R6/R8 as needing the owner's agreement before either is touched, per this
project's rule that existing test files are immutable without that agreement. Everything that
touches tmux, git as a live subprocess, or fzf's own preview-refresh timing is glue, verified by
hand per `quickstart.md`, exactly the split Principle IV draws.

**Target Platform**: Linux, one local tmux server, one user. Unchanged.

**Project Type**: tmux plugin, shell only. Unchanged.

**Performance Goals**: a refresh tick still completes comfortably inside one second (FR-016), and
this feature specifically must not make it slower. The design's central cost concern — a git
subprocess joining the once-a-second loop — is closed by construction (research.md R1/R3/R4): the
memo file makes a live `git` invocation an event that happens at most once per selection change,
not once per tick, and every other new per-tick cost is one additional `tmux display-message`
call in `scripts/preview.sh` (metadata fields for the information area, batched into the same
format-string call already established elsewhere in this plugin) — no additional
`tmux capture-pane` call, since the preview body already captures the pane's content and that
same capture is reused for the state classification the information area now also needs
(research.md R5).

**Constraints**: unchanged — strictly read-only toward observed panes, no process survives the
popup closing, failures produce one readable line, unloading the plugin leaves no binding, hook
or option behind. This feature adds no binding, hook or option at all — the layout, the field
list and the git-refresh cadence are all fixed in the two changed scripts, per the spec's own
Assumptions ruling out a configuration surface for any of it.

**Scale/Scope**: unchanged — tens of panes, a handful of agents, one machine, one user.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Gate | Verdict |
|---|---|---|
| I. Simplicity First | No abstraction without a second use case; fewest moving parts; no new configuration option | PASS, with one recorded tension. No new configuration option — the region proportions, the information-area field list and the git-refresh cadence are all fixed values, matching the spec's own Assumptions. `render_display`'s internal column-priority machinery (four candidate assemblies, a title/path budget split) is deleted outright now that the list shows only two fields — this is the design getting *simpler* in the place that mattered most under 002. The one tension: a second small cache file is added (git-status.tsv) where 002's own R10 precedent preferred merging into one. Argued in research.md R4 as a case where the two designs do **not** both work equally — merging would hand two independently-triggered processes (list-agents.sh's per-tick full rewrite, preview.sh's on-change memo write) joint ownership of one full-replace file, a real race, not a style preference — so Simplicity First's "fewer files, when both work" tie-breaker does not apply here the way it did in 002. |
| II. Fast Iteration Over Ceremony | Small changes, reloadable in a live session | PASS. Every new or rewritten pure function is testable standalone via `tests/run.sh` with no tmux, no fzf and no git binary; only `popup.sh`'s `--preview-window` value and `preview.sh`'s new tmux/git calls need a live reload to observe, the same category of glue 001 and 002 already had. |
| III. tmux-Native and Dependency-Minimal | No new dependency without written justification | PASS, with `git` recorded as a new dependency (Technical Context, above) — the first this plugin has added beyond tmux, fzf and a POSIX/bash shell. Justified in writing: FR-007's git fields cannot be produced by tmux or fzf at all, and the dependency degrades to plain unavailable-text rather than failing the popup when git is missing (FR-010), keeping the constitution's "degrade to one clear message rather than an error trace" satisfied. |
| IV. Verify in a Real Session Before Done | Automated tests for tmux-independent logic; declared manual check for glue | PASS by design. `format_duration` and `parse_git_status` are pure and fixture-testable; `render_display`'s rewritten body is pure and testable once its two existing test files are (with the owner's agreement) rewritten for the new contract. Everything that gathers live data — every tmux call and the git subprocess in `scripts/preview.sh` — is explicitly out of `lib.sh` by design (research.md R5's "gathering cannot live in a pure function" reasoning) and is enumerated as a live-session-only check in `quickstart.md`. |
| V. Reversible, Single-User Scope | Small reversible steps; clean unload | PASS. No new binding, hook or option, so `uninstall.tmux`'s existing contract is untouched. Every change is confined to `lib.sh`, `popup.sh` and `preview.sh`'s internals plus one new disposable cache file, and is a plain, revertible diff — deleting `git-status.tsv` at any time is exactly as safe as deleting `state.tsv` already is. |

**A second tension, not a gate failure, carried forward the same way 002 carried R3/R5**:
`render_display`'s two existing test files (`tests/cases/render-display.sh`,
`tests/cases/render-display-extensions.sh`) assert the five-column priority-drop contract this
feature deletes. Neither file can continue to pass unmodified once `render_display` only ever
emits a glyph and a (possibly elided) session name — `render-display.sh` asserts a title
survives inside the display field, which becomes false; `render-display-extensions.sh`'s entire
Part A is the priority-drop mechanism itself, and even Part B (Spacer Row rendering — a claim
accurate when this plan was written; `group_rows`, the sole producer of a Spacer Row, is since
removed, tasks.md T049, though `render_display`'s own tolerance for one on input is untouched)
reuses width values Part A's now-meaningless search would derive. This project's own rule — existing test files are immutable without the owner's explicit
confirmation — means this plan cannot silently rewrite either file itself; it is recorded here
and argued in full in research.md R6/R8 as a decision for the owner to make before an
implementation pass touches `render_display`, not one this planning pass makes on its own.

Post-design re-check appears at the end of this document.

## Project Structure

### Documentation (this feature)

```text
specs/003-three-pane-layout/
├── spec.md                # Already written
├── plan.md                # This file
├── research.md            # Phase 0 output
├── data-model.md          # Phase 1 output
├── quickstart.md          # Phase 1 output
├── contracts/
│   └── interfaces.md      # Phase 1 output
└── tasks.md                # Written later by /speckit-tasks, not by this command
```

### Source Code (repository root)

```text
tmuxai.tmux              # Unchanged by this feature
uninstall.tmux           # Unchanged by this feature
scripts/
├── popup.sh             # Changed: --preview-window right,80% (explicit, replacing fzf's
│                         #   own default split); initial list-width seed recomputed for a
│                         #   20% share instead of 50% (widened from an original 30% share
│                         #   at the owner's later, explicit request, research.md R12). No
│                         #   new bind, no new flag beyond that.
├── list-agents.sh       # Changed (contracts/interfaces.md section 1): still emits pane_ref +
│                         #   display, still pipes through order_rows | render_display (group_rows
│                         #   no longer runs between them — removed, tasks.md T049), and the
│                         #   working directory is now fetched per pane rather than in the bulk
│                         #   listing, and every field of a pane's row is swept through a field
│                         #   sanitiser before assembly — see that section for why.
├── preview.sh            # Changed, substantially: still takes one pane reference as $1, but
│                         #   now composes the information area (one tmux display-message call
│                         #   for metadata fields, the existing capture-pane call reused for
│                         #   state classification, a memo-gated git lookup), a rule sized from
│                         #   $FZF_PREVIEW_COLUMNS, and the pane preview body sized from the
│                         #   remaining $FZF_PREVIEW_LINES, in that order, as one composed
│                         #   standard-output stream.
└── lib.sh               # Changed: render_display's body rewritten to a (glyph, elided session
                          #   name, width-permitting dimmed project label) contract; two new pure functions,
                          #   format_duration and parse_git_status; render_info, a new pure
                          #   composer for the information area's text block. No function
                          #   removed; no existing function's public contract narrowed except
                          #   render_display's own (widened is not the right word either — its
                          #   output shape, pane_ref + display, is unchanged; what display can
                          #   contain changes: title, path and window:pane are out, the project
                          #   label is in, per FR-003 as amended 2026-11-03).
tests/
├── run.sh                # Unchanged
├── fixtures/             # Gains one new fixture: a recorded `git status --porcelain --branch`
│                         #   sample (clean, dirty and no-repo variants), for parse_git_status's
│                         #   test — never modifies pane-active.txt/pane-quiet.txt/
│                         #   panes-mixed.txt, which stay exactly what render_row/
│                         #   filter_valid_rows/waiting_matched already depend on unchanged.
└── cases/                # Gains cases for format_duration, parse_git_status and render_info
                          #   (new functions, new files, no approval needed). render-display.sh
                          #   and render-display-extensions.sh need rewriting for the new
                          #   contract — existing files, owner's agreement required first
                          #   (Constitution Check, above; research.md R6/R8).
```

**Structure Decision**: No new script file, in either the documentation tree or the source tree
— the same flat, four-script layout 001 established and 002 reused stands unchanged; this
feature's whole footprint fits inside the four existing scripts plus one new disposable cache
file. The only genuinely new *artifact* on disk anywhere is `git-status.tsv`, a state file, not a
source file, and it is argued for specifically (research.md R4), not defaulted to.

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Second cache file (`git-status.tsv`) | FR-009 requires the git lookup to happen no more than once per selection change, but `scripts/preview.sh` is a fresh process on every invocation with no memory of its own — some on-disk memo is unavoidable, and it must be written by `preview.sh` alone. | Folding the memo into the existing `state.tsv` (mirroring 002's R10 choice for the `#counts` line) was rejected because that file has a *different owner and a different cadence*: `list-agents.sh` rewrites it whole, from scratch, every tick, with no knowledge of the memo line's existence, so the very next tick after `preview.sh` wrote a fresh git result would silently erase it — a real race, not a style choice. Two files, each with exactly one writer and a full-replace-is-safe lifecycle, is the design that actually works; one file that two independently-timed processes must coordinate around is the one that does not. |
| `git` as a new runtime dependency | FR-007 requires the working directory's git branch and uncommitted-changes status; no tmux primitive or existing dependency exposes version-control state. **Ratified by the owner**: accepted, since it follows from the owner's own choice to include git branch and dirty-state information in the information area — a consequence of a selected requirement, not an implementation convenience. | None — tmux and fzf have no concept of a working tree's VCS status at all. The dependency is scoped as narrowly as possible: invoked from exactly one script, gated to run at most once per selection change, and its absence degrades to plain "not available" text (FR-010) rather than breaking the popup, satisfying Principle III's "degrade to one clear message" requirement for an absent optional tool. |

## Post-Design Constitution Re-Check

Re-evaluated after Phase 1 (research.md, data-model.md, contracts/interfaces.md,
quickstart.md). No new violation surfaced beyond the two already recorded above and argued in
full in research.md (R1/R3/R4 for the git-cadence/second-file tension, R6/R8 for the two
existing test files that need the owner's sign-off). Both were visible as soon as the relevant
fact was checked — R1's empirical measurement of fzf's own preview-refresh timing (research.md
R1), and R6/R8's direct reading of what `tests/cases/render-display.sh` and
`tests/cases/render-display-extensions.sh` actually assert — and neither got better or worse for
having the rest of the design built around them. `render_info`, `format_duration` and
`parse_git_status` all came out of Phase 1 exactly as pure and fixture-testable as the
Constitution Check anticipated; no alternative surfaced during data-model or contracts drafting
that would have avoided either tension more cheaply. All five Constitution Check verdicts above
stand unchanged; the second cache file and the `git` dependency remain the two recorded,
justified entries in Complexity Tracking.
