# Phase 0 Research: AI Agent Status Popup

Every decision below was checked against the target machine — tmux 3.7b, fzf 0.74.2 — or
against tmux's own documentation and source. Findings measured on the live server are
marked as such, because two of them overturned assumptions that looked entirely reasonable
beforehand.

## R1. Per-pane activity: tmux cannot answer "is this pane busy"

**Decision**: Derive activity by fingerprinting each agent pane's captured content once per
tick and comparing it against the previous tick.

**Rationale**: tmux exposes activity timestamps only at window and session scope. There is no
per-pane equivalent. Measured on the live server: asking for a per-pane last-activity value
across every pane returns empty for all of them, confirming no such variable exists in 3.7b.
The silence-monitoring mechanism is a per-window boolean alert with a threshold, not a
queryable duration, and switching it on would alter the user's own status-line alerts, which
the spec forbids as a side effect.

Measured confirmation that fingerprinting works: sampling three live agent panes two seconds
apart, one was unchanged and two had changed. The two that changed were actively producing
output; the one that had not was idle. The signal is real, and it does not depend on knowing
anything about the agent.

**Alternatives considered**: Arithmetic on the window-level activity timestamp, rejected
because a window holding several panes conflates them. Enabling silence monitoring plus its
alert hook, rejected as visibly intrusive and threshold-only. tmux's newer per-second monitor
hooks, rejected as version-fragile and, in any case, reporting change rather than duration.

## R2. Identifying agents: the pane's reported command is enough

**Decision**: Match each pane's reported foreground command against a three-name table:
claude, pi, opencode. No process inspection of any kind.

**Rationale**: Measured on the live server, every supported agent reports its own name as the
pane's foreground command. Three claude panes reported claude, one pi pane reported pi, and
one opencode pane reported opencode. The lookup the plugin needs is therefore a string
comparison against a three-entry table, and nothing more.

**A superseded finding, recorded rather than deleted.** An earlier draft of this document
concluded the opposite, reasoning from the launcher scripts on disk: pi and codex are bash
wrappers that replace themselves with a node package binary, so the pane's command ought to
read node rather than the agent's name. Measurement contradicted that. The pi process renames
itself and reports as pi. The inference was sound and the conclusion was still wrong, because
a launcher's source is not evidence about the running process — only the running process is.
This is kept here because the same reasoning will look tempting again the next time an agent
is added.

**Two measured facts that matter more than they look**:

- The pane process id is the shell, not the agent. Across all five agent panes observed, it resolved to zsh, with the agent running as a child of that shell. tmux derives the pane's reported command from the terminal's foreground process group, not from that process id. Any code that reads the pane process id expecting to find the agent will find the shell every single time.
- The pane title is display text, not a status source. claude writes its current task there and leaves it unchanged after the task ends; pi writes a static string. It is worth showing to the user and worthless as a liveness signal.

**Rejected: a process-tree fallback for agents that hide behind a runtime.** No supported
agent does. Building the fallback now would be machinery serving no case that exists, which
Principle I forbids until a second concrete use case appears. The remedy is recorded so it
does not have to be rediscovered: walk the children of the pane's process, which is the shell,
and match their command lines against a distinctive package fragment. Deliberately not built.

**Consequence**: the plugin needs no process-inspection tooling at all, which removes a
dependency the earlier draft had taken on and leaves tmux, fzf and standard shell utilities as
the whole of it.

**Scope note**: codex, named in the original request, was replaced by opencode at the user's
direction. oh-my-pi was raised and deferred because it is not installed on this machine and
could not be measured; adding it later means adding one row to the table and verifying that
row against a live pane, not revisiting this decision.

## R3. Selection interface: fzf, with the tradeoff stated

**Decision**: fzf, running inside a tmux popup.

**Rationale**: It supplies as configuration what would otherwise be several hundred lines of
terminal handling: a scrolling keyboard-navigable list, fuzzy filtering, a live preview
window driven by a command per selected row, a timer-driven reload, and cursor identity
across reloads. It is the established pattern in the tmux plugin ecosystem. It is a shell-
invoked binary, not a framework, so the implementation stays plain shell.

**Alternatives considered**: tmux's own menu facility, rejected because it has no preview and
no refresh — it is evaluated once when displayed. tmux's tree chooser, which does have a live
preview, rejected because it cannot run inside a popup; that limitation is an open, unresolved
request upstream. A hand-rolled selection loop, rejected on cost and risk: the fiddly parts,
redraw without flicker and cursor stability across a once-per-second reload, are exactly the
parts that break.

**Recorded as a constitutional deviation** in the plan's Complexity Tracking, because
Principle III's default is tmux and a shell only.

## R4. Popup: let fzf draw it

**Decision**: Use fzf's own tmux popup mode rather than wrapping fzf inside a hand-written
popup invocation.

**Rationale**: fzf's popup mode needs tmux 3.3 or newer and the target runs 3.7b. It handles
sizing, borders and teardown, and returns the selection on standard output to the calling
script exactly as an ordinary fzf invocation does, which keeps the calling script a plain
pipeline. Wrapping the popup command by hand would add a layer whose only job is to reproduce
what fzf already does. Popup dimensions are expressed as proportions of the terminal and
clamped by the script, because tmux's documented behaviour when a requested popup exceeds the
terminal could not be confirmed.

## R5. Refreshing once a second without losing the cursor

**Decision**: fzf's timer event, set to one second, bound to a synchronous reload, with cursor
tracking pinned to the pane reference column.

**Rationale**: Verified directly in the installed fzf's own manual: the timer event fires
every N seconds, N may be fractional, and the manual's worked example for it is a live process
list refreshed on a timer — almost exactly this use case. The synchronous form of reload
replaces the list without the visible emptying that the plain form causes. Tracking with an
explicit identity column keeps the cursor on the same logical row across reloads; the pane
reference is stable for the pane's lifetime, which makes it the correct identity. Without this
pairing, FR-007 and FR-008 would be in direct conflict: the list would refresh under the
cursor once a second and move the user's selection out from under them.

**Alternatives considered**: An outer loop restarting fzf every second, rejected because it
discards typed filter text and flickers. A key-bound manual refresh, rejected because the user
explicitly chose continuous refresh over a snapshot.

## R6. Preview without disturbing anything

**Decision**: Capture the selected pane's recent output for the preview window, bounded to a
few hundred lines of scrollback, with colour preserved.

**Rationale**: tmux's capture reads the pane's grid data structure directly. It sends no
input, does not move the pane's own scroll position, and does not affect the running program;
this is confirmed at the level of tmux's own source, not merely its documentation. That is
precisely what FR-015 demands. Bounding the captured range keeps the preview instant and
satisfies SC-006.

## R7. Jumping to the chosen pane

**Decision**: Let fzf print the chosen pane reference and have the calling script perform the
switch, targeting the invoking client explicitly.

**Rationale**: Printing and acting afterwards is simpler and far easier to test than binding
an action inside fzf. Targeting the client explicitly matters because when more than one
client is attached, an implicit current client can resolve to a different client than the one
that opened the popup. The invoking client is recorded before the popup opens and passed to
the switch. A defensive sequence — switch the session, then select the window, then select the
pane — is preferred over relying on one combined target, because the combined form's behaviour
across sessions is the sort of thing that is cheaper to make robust than to verify.

**Superseded, recorded rather than deleted** (security review, 2026-09-23): the three-step
sequence above was replaced by a single switch against the pane's own identifier. A security
audit reproduced a real failure the sequence above was meant to guard against but did not:
the window step reconstructed its target by concatenating the session name with the window
index as `session:window`, but tmux permits a colon inside a session name, so a session named
with an embedded colon made that concatenation parse as a different session-and-window pair
than intended, sending the client to the wrong session and then reporting failure. The one-hop
form targets the pane reference directly — a stable identifier with no embedded delimiters —
which tmux resolves to session, window and pane in one call, closing the injection vector this
decision's own reasoning did not anticipate. This decision no longer holds.

## R8. State between ticks

**Decision**: One line-oriented file in the user's cache directory, keyed by pane reference,
holding the last content fingerprint and the moment it last changed.

**Rationale**: Each refresh tick is a fresh process, so nothing can be held in memory between
ticks. The constitution permits exactly one file under the cache directory. Records for panes
that no longer exist are dropped when the file is rewritten, so it cannot grow without bound.
Losing or deleting the file is harmless: every pane is treated as newly sighted, which
classify_state's own two-tick grace window (R9) then reads as working for up to two ticks —
about two seconds — before settling into its accurate state; a pane already blocked on a
prompt reads as waiting throughout, since that check runs first regardless of tick count.

## R9. Classifying into working, waiting and done

**Decision**: Test for waiting first, then for working, then fall through to done.

**Rationale**: An agent blocked on a permission prompt may still animate part of its display,
so a naive "content changed means working" test would misreport the one state the user most
wants to see. Checking the waiting signature first removes that failure. Working is then
defined as a fingerprint that changed within the last two ticks rather than the last one, so a
brief pause between bursts of output does not make an entry flicker between two states once a
second. Sampling only once a second adds up to one more second of lag before that window even
starts counting, so the real worst case before a stopped agent's entry reads as done is 3
seconds, not 2 — expressed in seconds rather than ticks because ticks are this decision's own
implementation detail, and seconds is what the success criteria can actually be checked
against.

**Known fragility, accepted**: the waiting signature is matched against the tail of the pane's
content and is necessarily specific to each agent's prompt style, so it can break when an
agent changes its interface. It is confined to the waiting_match column of the Recognised
Agent Set, the single table (scripts/lib.sh) that also names the agents themselves; it fails
in the safe direction, since a missed waiting prompt reads as done rather than crashing; and
per the constitution it is recorded here rather than engineered around. As of this slice,
opencode's own waiting_match entry is empty — no blocked opencode pane has yet been observed
to justify a signature — so a blocked opencode pane reads as done, never as waiting, until one
is captured and confirmed (data-model.md, spec.md Assumptions).

## R10. Testing approach

**Decision**: Separate every pure function from every tmux call, and test the pure functions
against recorded fixture text with a dependency-free runner.

**Rationale**: The constitution requires automated tests for logic that can run without
tmux and permits a declared manual check for the glue that cannot. Pane-list parsing,
agent matching and state classification are all pure text transformations once the data is
in hand, so they are fixture-testable with no server running. Fixtures are recorded from
the real server so they reflect real output rather than an idealisation of it. A test
framework was rejected: a runner that compares expected output with actual output is a few
dozen lines and adds no dependency, which matters more here than the conveniences a
framework would bring.
