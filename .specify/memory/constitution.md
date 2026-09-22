# TmuxAI Constitution

## Core Principles

### I. Simplicity First (NON-NEGOTIABLE)

The simplest thing that works ships. Every feature MUST justify its existence against the
cost of maintaining it alone. Abstractions, configuration options, indirection layers, and
extension points are forbidden until a second concrete use case exists — an anticipated one
does not count. When two designs both work, the one with fewer files, fewer moving parts,
and less persistent state MUST be chosen.

Rationale: this is a single-maintainer plugin used daily by its author. Accidental complexity
is paid out of the same time budget that would otherwise go to features, and there is no team
to amortise it across.

### II. Fast Iteration Over Ceremony

Changes MUST be small enough to reason about in one sitting and to reload into a live tmux
session immediately. Process overhead that does not catch real defects is forbidden: no
mandatory design document for a small change, no approval gate, no release train. The working
loop MUST stay: edit, reload the plugin, observe in a real session, keep or revert.

Rationale: the author is the only user and the only reviewer, and feedback is available within
seconds from a terminal that is already open. Any process that delays that loop costs more
than it protects.

### III. tmux-Native and Dependency-Minimal

Behaviour MUST be built on tmux's own primitives — key tables, options, formats, hooks, panes,
and its display messaging — rather than reimplemented on top of them. The plugin MUST install
and run as a standard tmux plugin loaded from a single entry script, and MUST degrade to one
clear message rather than an error trace when an optional external tool is absent. Adding a
runtime dependency beyond tmux and a POSIX shell requires recording in this repository what it
buys and why tmux alone is insufficient.

Rationale: tmux primitives are already tested, already documented, and survive tmux upgrades.
Every added dependency is a future breakage on a machine the author needs working right now.

### IV. Verify in a Real Session Before Done

No change is complete until it has been exercised in a live tmux session and observed to do
what was intended. Logic that can be exercised without tmux — parsing, formatting, state
transitions, pure helpers — MUST have an automated test written before or alongside the change.
Glue whose only purpose is talking to tmux MAY be verified by hand instead, but the manual
check MUST be stated explicitly when the change is reported. Placeholder tests, skipped or
exclusive-focus tests, and unimplemented branches never count as verification.

Rationale: full test-first discipline on interactive tmux glue would require a harness larger
than the plugin itself. Splitting verification by testability keeps the fast loop of Principle
II intact without letting pure logic go unchecked.

### V. Reversible, Single-User Scope

The plugin serves exactly one user, so backward compatibility is explicitly not a constraint:
options may be renamed, defaults changed, and features removed whenever a simpler shape is
found. In exchange, every change MUST be reversible — landed as a small self-contained commit —
and disabling or unloading the plugin MUST leave tmux in a working state with no orphaned key
bindings, hooks, or options.

Rationale: freedom to break things is what keeps the design from accumulating compatibility
scar tissue, and it is only safe while backing out of a change stays cheap and the plugin can
always be switched off.

## Technology and Environment Constraints

- Target environment is tmux on Linux, loaded as a standard tmux plugin from a single entry
  script at the repository root.
- The default implementation language is POSIX shell, extended to bash only where a bash
  feature is genuinely required. Introducing an additional language or runtime is an
  amendment-worthy decision under Principle III, not a per-feature choice.
- Persistent state, when unavoidable, lives in tmux options or in one file under the user's
  cache directory. No database, no daemon, and no background process that outlives the tmux
  server.
- Secrets, API keys, and tokens MUST be read from the environment or from a file outside the
  repository, and MUST never be written into tracked files, scripts, or any tmux option that
  can surface in status output.
- User-facing errors MUST be a single readable line delivered through tmux's own messaging,
  never a raw stack trace or shell trace dump.

## Development Workflow

- Work in small increments: one behaviour per change, one change per commit, with a subject
  line naming the action taken and the area affected.
- Before any change is reported as done: automated tests for pure logic pass, the change has
  been reloaded and observed in a live tmux session, and any manual-only verification is
  stated explicitly.
- Review is self-review performed as a separate pass reading the diff, never in the same
  breath as writing the code.
- Commits are local and explicitly confirmed by the author. Publishing to a remote is always
  a separate manual act, never part of finishing a change.
- When a change starts growing a configuration surface, a second abstraction layer, or a new
  dependency, stop and re-read Principles I and III before continuing.

## Governance

This constitution supersedes ad hoc habit and any conflicting default process for this
repository. Where a broader personal or organisational rule set is stricter than this
document, the stricter rule applies unless this document names the exemption explicitly —
Principle IV's split between automated and manual verification is one such named exemption.

Amendments: the author amends this document directly, in a change that touches only the
constitution and states what changed and why. No external approval is required, and no
migration plan is required for an amendment that affects only this plugin's own internals.

Versioning: this document follows MAJOR.MINOR.PATCH. MAJOR for removing or redefining a
principle in a way that invalidates decisions already made under it, MINOR for adding a
principle or materially expanding guidance, PATCH for clarifications and wording.

Compliance: every change is checked against these principles at self-review time. A deliberate
deviation MUST be recorded in the commit message that introduces it; an unrecorded deviation
is a defect to fix, not a precedent to follow.

**Version**: 1.0.0 | **Ratified**: 2026-09-22 | **Last Amended**: 2026-09-22
