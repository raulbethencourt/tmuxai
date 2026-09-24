# Implementation Plan: Popup Visual Redesign

**Branch**: none — spec directory `specs/002-popup-visual-redesign` | **Date**: 2026-09-23 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/002-popup-visual-redesign/spec.md`

## Summary

The popup already lists every recognised agent pane and its state as text; this feature makes
that same information readable as shape and colour at a glance, makes the preview permanently
visible instead of on-request (superseding 001's FR-010), keeps columns aligned and sensibly
shortened under the narrower width the always-on preview leaves the list, groups entries by
session with visible spacing, and draws every colour it uses from the terminal's own palette.
**The session-grouping spacing and the fzf-drawn border described above are since changed** (UI
defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md` T049/T058): the
visible-spacing mechanism (`group_rows`'s Spacer Row) was deleted after it proved selectable with
no real pane behind it, and `--border` was removed in favour of tmux's own native popup border
after the fzf-drawn one caused a visible flash on open. See this document's own Project Structure
section, below, for the corrected file-by-file description.

No new file is added and no new external dependency is introduced. The whole of this feature
lives inside the three existing scripts that already divide the work along the lines the
constitution's simplicity principle already established in 001: `scripts/lib.sh` gains seven
new pure text-transform functions and one extension to an eighth (`read_cache`'s new metadata
guard); `scripts/list-agents.sh` gains a width argument and calls the new rendering functions
after its existing `order_rows` stage; `scripts/popup.sh` gains fzf invocation flags
(`--ansi`, `--highlight-line`, an explicit `--color` spec, `--border` with a live
`--border-label`) and drops `--preview-window hidden`. **`--border` and `--border-label` are
since removed** (same remediation as above): the border is tmux's own native one, carrying no
live count; `--ansi` and `--highlight-line` stand as originally described, but the `--color`
spec does not — it is since superseded by the owner's own personal fzf colour configuration,
reproduced exactly rather than restricted to the sixteen base ANSI colours and `-1` (owner
direction, 2026-09-24, `scripts/popup.sh`'s own "OWNER'S PERSONAL FZF CONFIGURATION" comment;
recorded in full in research.md R2 and tasks.md T049). **One of the seven pure functions this
paragraph's own opening sentence credits `scripts/lib.sh` with gaining, `group_rows`, is since
removed** (UI defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md`
T049 — same remediation as above): six remain from this feature's own scope, not seven; see this
document's own Project Structure section, below, for the file-by-file account.
`scripts/preview.sh` is untouched by this feature specifically, though it is substantially
rewritten by `specs/003-three-pane-layout`.

## Technical Context

**Language/Version**: bash, same target as 001 — bash 5, POSIX constructs preferred,
bash-only features used where they earn their keep. No change.

**Primary Dependencies**: tmux 3.7b and fzf 0.74.2, the same two verified in 001 and nothing
else. This feature adds no dependency: every new behaviour is either a pure bash text
transform or an fzf invocation flag/bind already present in the installed fzf. Two of those
flags — `$FZF_COLUMNS` exported to reload commands, and `transform-border-label` — were
confirmed present in 0.74.2 but could not be checked against fzf's release history for exactly
when they were introduced; flagged in research.md R4/R10 as a live-session verification item,
not treated as settled.

**Since verified** (T001, `tasks.md`; research.md R4/R10): this was an open item when this
section was first drafted, not left unresolved afterward. Both flags were subsequently checked
directly against fzf's own upstream changelog, not only the installed manual page —
`$FZF_COLUMNS` exported to child processes was introduced in fzf 0.46.0, `transform-border-label`
in fzf 0.37.0, both comfortably predating the plugin's documented 0.73.0 floor. `quickstart.md`'s
own Prerequisites section reflects the same confirmed result.

**Storage**: the same one cache file 001 established, extended with one prepended metadata
line (`#counts\t<n_working>\t<n_waiting>`) rather than a second file — see research.md R10 for
why a second file was considered and rejected. Still rewritten in full each tick, still safe to
delete at any time.

**Testing**: the same dependency-free runner (`tests/run.sh`), exercising the same style of
fixture-driven pure-function tests 001 established. Seven new pure functions in
`scripts/lib.sh` are all fixture-testable with no tmux and no fzf; the fzf-runtime specifics
(colour survival under `--ansi`, border-label rendering, the width-reflow timing) are glue,
verified by hand per `quickstart.md`, exactly the split Principle IV draws.

**Since corrected** (UI defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/
tasks.md` T049/T054): `group_rows`, one of the seven functions named above, is removed, leaving
six; and `transform-border-label`'s border-label rendering, named above as a live-session glue
check, no longer applies — the border-label mechanism itself is removed, so there is nothing left
there to verify by hand. `quickstart.md`'s own "Verify the fzf-specific mechanics" section
reflects both removals.

**Target Platform**: Linux, one local tmux server, one user. Unchanged.

**Project Type**: tmux plugin, shell only. Unchanged.

**Performance Goals**: unchanged — a refresh tick still completes comfortably inside one
second, and FR-018 requires this feature specifically not to make it slower or costlier. The
design's one new per-tick cost (the border-label's `transform-border-label` read) is a local
file read, not an additional `tmux capture-pane` call, by construction (research.md R10).

**Constraints**: unchanged — strictly read-only toward observed panes, no process survives the
popup closing, failures produce one readable line, unloading the plugin leaves no binding, hook
or option behind. This feature adds no binding, hook or option at all.

**Scale/Scope**: unchanged — tens of panes, a handful of agents, one machine, one user.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Gate | Verdict |
|---|---|---|
| I. Simplicity First | No abstraction without a second use case; fewest moving parts; no new configuration option | PASS. No new file. No new option — the spec's own Assumptions rule one out explicitly, and every visual choice (glyphs, colours, column order, split ratio) is a fixed value in `scripts/lib.sh`/`scripts/popup.sh`, changeable by editing the default rather than by adding a knob. The one new piece of state (the cache file's `#counts` line) reuses the existing single file rather than adding a second one, chosen specifically because two designs both worked and the constitution's own "one file" wording favoured the one with fewer files. |
| II. Fast Iteration Over Ceremony | Small changes, reloadable in a live session | PASS. Every new function is testable standalone via `tests/run.sh` with no tmux and no fzf; only the fzf invocation flags in `popup.sh` need a live reload to observe, same as 001's own glue did. |
| III. tmux-Native and Dependency-Minimal | No new dependency without written justification | PASS. No new dependency. The fzf dependency 001 already recorded and justified is unchanged in scope — this feature uses more of fzf's own surface (`--ansi`, `--highlight-line`, `--color`, `--border`, `transform-border-label`, `$FZF_COLUMNS`) but adds no new tool and issues no new tmux command (contracts/interfaces.md section 5). `--border` and `transform-border-label` are since removed (UI defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md` T058/T054); this verdict is unaffected, since their removal drops fzf surface used rather than adding any. |
| IV. Verify in a Real Session Before Done | Automated tests for tmux-independent logic; declared manual check for glue | PASS by design. All seven new functions are pure and fixture-testable (one of the seven, `group_rows`, is since removed — six remain; see Summary and Project Structure, above, for the 2026-09-23 remediation). The fzf-runtime specifics — colour actually surviving selection/match-highlight, the border-native-vs-drawn trade-off, the width-reflow timing — are explicitly enumerated as live-session-only checks in `quickstart.md`, not silently assumed. |
| V. Reversible, Single-User Scope | Small reversible steps; clean unload | PASS. No new binding, hook or option, so `uninstall.tmux`'s existing contract is untouched. Every change is confined to three existing scripts' internals and is a plain, revertible diff. |

One tension is carried forward rather than resolved by a gate verdict, because no gate line
fits it cleanly: **R3** trades the native tmux popup border (which User Story 5 frames as the
ideal) for an fzf-drawn one, specifically because FR-014's live-count label cannot be guaranteed
visible on a native border without a tmux setting (`pane-border-status`) that defaults off and
was measured off on this repository's own server. This does not fail any Constitution
principle — it is a spec-internal trade-off between a story's framing and a MUST requirement —
but it is exactly the kind of decision this plan is responsible for making explicit rather than
resolving silently, so it is recorded here and argued in full in research.md R3. **Since
resolved** (UI defect fix, owner direction, 2026-09-23, `specs/003-three-pane-layout/tasks.md`
T058/T054): the fzf-drawn border produced a visible flash on open and is reversed in favour of
the native border this tension traded away, and FR-014's live-count label — the requirement the
trade existed to satisfy — is separately removed outright rather than kept working without it.
The tension itself is now moot, not merely resolved differently than argued here.

A second tension is carried forward the same way: **R5** — SC-005's literal wording asks for
column alignment that holds even for wide-display characters, which is not achievable without a
text-measurement dependency Principle III forbids adding. The design delivers exact alignment
for every single-cell character (which covers all multi-byte, non-wide characters) and
internally-coherent-but-not-always-cross-row-aligned rows for the minority containing a
double-width character. This is inherited from the given research handed into this planning
pass, not introduced by a design choice made here, and is likewise recorded rather than quietly
satisfied by claiming more than the design actually delivers.

Post-design re-check appears at the end of this document.

## Project Structure

### Documentation (this feature)

```text
specs/002-popup-visual-redesign/
├── spec.md               # Already written
├── plan.md               # This file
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
├── popup.sh             # Changed: fzf invocation flags/binds, width seeding, one-hop switch (--border and --border-label/transform-border-label since removed, remediation 2026-09-23)
├── list-agents.sh       # Changed: accepts optional width argument, calls render_display, prepends #counts to the cache write (group_rows removed during remediation, 2026-09-23)
├── preview.sh           # Unchanged by this feature (substantially rewritten later by specs/003-three-pane-layout)
└── lib.sh               # Changed: seven new pure functions, Status Role table, guarded accessors for table lookups (group_rows removed during remediation, 2026-09-23)
tests/
├── run.sh                # Unchanged
├── fixtures/             # Unchanged by this plan; a real implementation adds fixtures for the new functions, never edits existing ones
└── cases/                # Unchanged by this plan; a real implementation adds cases, never edits existing ones (group-rows.sh and group-rows-spacer-field-sanitized.sh since deleted along with group_rows, remediation 2026-09-23 — quickstart.md's own "Run the tests" section has the full account)
```

**Structure Decision**: No new file, in either the documentation tree or the source tree. This
feature reuses 001's flat plugin layout exactly — the same four scripts, the same
scripts/tests split, the same absence of per-feature source nesting — because nothing about a
visual redesign of an existing popup calls for a new file, and Principle I's "fewer files, fewer
moving parts" tie-breaker applies squarely: every new behaviour fits inside the existing
division of responsibility (`lib.sh` holds pure transforms, `list-agents.sh` builds rows,
`popup.sh` owns the fzf invocation) without needing a new seam.

## Complexity Tracking

No new violation. The fzf dependency 001 recorded and justified in its own Complexity Tracking
table is unchanged in scope by this feature — it is used more fully (more of its own flags and
binds), not extended to a new tool or a new kind of dependency — so it is not re-litigated here.
This feature introduces no other candidate for this table: no new file, no new configuration
surface, no new tmux command, no new external tool.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| — none — | — | — |

## Post-Design Constitution Re-Check

Re-evaluated after Phase 1 (research.md, data-model.md, contracts/interfaces.md,
quickstart.md). No new violation surfaced by the design. The two tensions recorded under the
Constitution Check above (R3's border choice, R5's alignment limit) are unchanged by having
gone through the full design pass — both were visible as soon as the relevant fact was checked
(R3 against this server's own `pane-border-status`; R5 against the given research's own
character-versus-cell limitation) and neither got better or worse for having the rest of the
design built around them. **R3's tension is since moot rather than merely unchanged** (see this
document's own Constitution Check section, above, for the 2026-09-23 remediation that removed
both the fzf-drawn border and the border-label it existed to serve). The cache file gained one
line rather than a sibling file, exactly as decided before Phase 1 began; no alternative surfaced
during data-model or contracts drafting that would have changed that call. All five Constitution
Check verdicts above stand unchanged.
