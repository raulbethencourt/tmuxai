# Implementation Plan: Claude Hook-Reported Status

**Branch**: none — spec directory `specs/004-claude-hook-status` | **Date**: 2026-10-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `spec.md`, approved design `plan-004-claude-hook-status-v3.md` (Critic final check: PROCEED)

## Summary

A Claude Code plugin's hooks write three tmux pane options per Claude pane (`@tmuxai-claude-pending`, `@tmuxai-claude-pin`, `@tmuxai-claude-bg`). The popup readers fetch them in one `display-message` call per Claude pane, derive a pending flag and a bg flag with a stateless rule, and OR them with the scraped flags before the unchanged `classify_state`. Scraping runs for every pane; hooks can only add.

## Install surface

Claude Code hooks load only from a Claude Code plugin (or Claude settings, which this design avoids). tmux never loads the hook. The only install surface is the local marketplace at the repo root:

- Marketplace: `.claude-plugin/marketplace.json`, name `tmuxai-local`, plugin source `./claude-plugin`.
- Plugin: `claude-plugin/` (`.claude-plugin/plugin.json`, `hooks/hooks.json`, `hook.sh`). Spike plugin name `tmuxai-hook-spike`.
- Install: `claude plugin marketplace add /home/rabeta/git_apps/tmuxai`, then `claude plugin install tmuxai-hook-spike@tmuxai-local`, then `/reload-plugins` and `/hooks` inside Claude.
- Single session without a machine-wide install: `claude --plugin-dir <repo>/claude-plugin` (flag present in the installed CLI's help).
- Removal: `claude plugin uninstall …`, `claude plugin marketplace remove tmuxai-local`, delete `~/.cache/tmuxai/hook-spike` once no longer needed (spike only).

## Design

### Pane options written by the hook

| Option | Value | Set by | Unset by |
|---|---|---|---|
| `@tmuxai-claude-pending` | `<epoch>` | PermissionRequest; PreToolUse matcher AskUserQuestion | Stop; reset (SessionStart/SessionEnd); idle_prompt (only if L5 Yes) |
| `@tmuxai-claude-pin` | `<epoch>:<cksum>` | one-shot tmux server job 1s after pending | the pending setter (call 1); reset |
| `@tmuxai-claude-bg` | `<epoch>` | Stop when the payload has a `background_tasks` key with a running subagent entry; SubagentStop (only if L6d Yes), same logic | Stop/SubagentStop with the key present and no running subagent; reset. Key absent: untouched |

### hook.sh modes

| Mode | Registered on | Does |
|---|---|---|
| pending | PermissionRequest; PreToolUse matcher AskUserQuestion | Call 1: guarded `if-shell` sets pending to epoch E and unsets pin. Call 2 (unguarded, harmless after uninstall since the pin write is guarded): `run-shell -b -d 1 "'<own path>' pin E %N"`. |
| pin E %N | tmux job | `capture-pane`, `cksum`, guarded `set-option -p @tmuxai-claude-pin "E:<cksum>"`. |
| stop | Stop | Unset pending. If the payload has a `background_tasks` key: bg = now when a running subagent entry exists, else unset bg. Key absent: bg untouched. |
| subagent-stop | SubagentStop (only if L6d Yes) | Same bg logic; never touches pending. |
| reset | SessionStart, SessionEnd | Unset all three. |
| idle | Notification idle_prompt (only if L5 Yes) | Unset pending. |

Running-subagent test: a string-aware single-pass awk scanner bounded to the `background_tasks` array (strings tokenised first, so quoted brackets/keys never match; type/status read at entry level only; stops at the array's closing bracket), input capped at 400000 bytes, fail-safe outcomes: cut before the key → absent; cut or ended inside the array without a complete running entry → absent (never none); a running entry seen is decided immediately; the literals come only from the L6 capture. Exec form, timeout 2, not async. Own path single-quoted (`'` → `'\''`) and checked; every `#` doubled (tmux expands formats in the `run-shell` string before `/bin/sh`), or paths containing `#` refuse with exit 0 and no pin. Epoch is digits only; pane id `^%[0-9]+$`; no payload byte reaches a command line. Always exit 0, empty stdout and stderr.

Guards: every write requires the target pane's foreground command == `claude` and `@tmuxai-bound-key` non-empty (no-op after tmuxai uninstall; `uninstall.tmux` clears leftovers).

### Reader rule (stateless; identical in list-agents.sh and preview.sh)

- pending flag = 1 iff pending epoch valid AND (`0 <= now - epoch <= 2` OR pin == `<epoch>:<current fingerprint>`). Grace = pin delay + 1.
- bg flag = 1 iff `0 <= now - bg_epoch <= 300`.
- No `#pin` lines, no `read_pins`, no consumed state, no lister/preview split.
- Fetch: `display-message -p -t "$pane_ref" '#{s![^0-9]!!:@tmuxai-claude-pending}|#{s![\x01-/<-\x7f]!!:@tmuxai-claude-pin}|#{s![^0-9]!!:@tmuxai-claude-bg}'`, captured whole, split with `IFS='|'` (a non-whitespace separator keeps empty fields). The pin uses removal byte ranges (keeping digits, colon, semicolon and bytes >= 0x80) because a literal ":" or ";" ends a modifier argument in the tmux format parser; the reader validates the pin by exact equality, and "|" and newline are always removed.
- Preview fingerprint = the lister's cached `state.tsv` field 2 (agrees within one tick); a pane missing from `state.tsv` falls back to scraping; the preview may show waiting one extra tick after dismissal.

### Fail-safe properties

A pin taken before the dialog is drawn never matches, so scraping decides. Arrow keys in a dialog change the screen, so scraping decides (documented). A stale pending with a changed screen is inert. Esc or deny with the popup closed: on open, screen != pin, so scraping decides.

### Source layout

Built (spike): `.claude-plugin/marketplace.json`, `claude-plugin/.claude-plugin/plugin.json`, `claude-plugin/hooks/hooks.json`, `claude-plugin/hook.sh` (logging-only), `claude-plugin/spike-report.sh`, `claude-plugin/README.md`.

To build: `scripts/lib.sh` (`pane_fingerprint`, `claude_pending_flag NOW PENDING PIN FP`, `claude_bg_flag NOW BG`, and an L2-branch-only status-row strip transform if L2 needs it), `scripts/list-agents.sh` (use `pane_fingerprint`, fetch + OR), `scripts/preview.sh` (same fetch + OR), production `claude-plugin/hook.sh` and `hooks/hooks.json` replacing the spike logger, `uninstall.tmux` (unset the three options on every pane), `README.md` (plugin install/uninstall; rewrite "Known fragile spot"), new `tests/cases/*` and redacted `tests/fixtures/claude-hook-*.json`. No existing test is modified.

## Constitution Check

| Principle | Verdict | Notes |
|---|---|---|
| I. Simplicity First | PASS, with one recorded deviation. | No configuration option; three fixed pane options; one self-contained hook script; no persistent state beyond tmux options. Deviation below. |
| II. Fast Iteration Over Ceremony | PASS. | Hook logic is testable with a stub tmux and recorded fixtures; reader rule is pure functions in `lib.sh`. |
| III. tmux-Native and Dependency-Minimal | PASS, with one recorded deviation. | Built on tmux options, formats and `run-shell`; no new binary (no `jq`). Deviation below. |
| IV. Verify in a Real Session Before Done | PASS by design. | Pure functions and the hook subprocess are fixture-tested; hook event firing, option persistence and fingerprint equality with a real statusLine are verified by hand per `quickstart.md`. The spike runs first. |
| V. Reversible, Single-User Scope | PASS. | Reversal: `claude plugin uninstall`, `claude plugin marketplace remove tmuxai-local`, and `uninstall.tmux` clears the pane options. |

## Constitution Deviations (Recorded)

- **Principle III, second install surface.** Besides the tmux plugin, the feature needs a Claude Code plugin, installed from a local marketplace in this repository (`claude plugin marketplace add` / `claude plugin install`). It is unavoidable: Claude Code hooks load only from a Claude Code plugin or Claude settings, and the design avoids Claude settings. No new binary is added (no `jq`); `run-shell -d` needs tmux 3.2+, covered by the README's 3.3+ prerequisite.
- **tests/run.sh scope.** The runner's header says it exercises only `lib.sh` pure functions. This feature adds one hook-subprocess case (stub `tmux` in a `mktemp -d` that records argv and serves a capture fixture, cleaned up afterwards). The header comment is the only deviation; the case still needs no tmux server or fzf.

## Accepted Risks

| Risk | Consequence |
|---|---|
| Deny within about 1s, then walk away | The pin captures the idle prompt, so the pane reads waiting until any screen change in that pane (no 2s timeout clears it). |
| Missed bg clear | Up to 300s false working (vs about 30s roster lag today); a subagent silent for over 300s falls back to the roster scrape. |
| Scraped false positives remain | OR means a scraped waiting/working still reaches the popup. |
| Cost | Two tmux calls per pending event (about 8ms); one `display-message` per Claude pane per tick in the reader; one 1s server job per dialog. |

## Live Findings

Filled by the spike. A plugin with the logging-only hook (`claude-plugin/`) is already built; the spike now exercises it against the items below (L11 first, then L1-L12). Branches are the approved plan's; record the outcome in the last column.

| Item | Check | Yes | No | Finding |
|---|---|---|---|---|
| L11 | validate, marketplace add, install, `/hooks`; does an edit apply after `/reload-plugins`? | edit + reload | `claude --plugin-dir`; `claude plugin update`; self-contained either way | Yes: edit + reload |
| L1 | TMUX/TMUX_PANE in hook env? | proceed | stop; infeasible | No: env vars absent in all 273 events. Not infeasible per workaround. Design change required: pane discovery via process ancestry—(a) read TMUX/TMUX_PANE from nearest ancestor's /proc/<pid>/environ (Linux only), or (b) match ancestor pid against tmux pane_pid list (default socket only); both agreed on 119 events; ~2-3ms median, 11ms max. |
| L1 | exec-form args? | use | shell form `"${CLAUDE_PLUGIN_ROOT}"/hook.sh pending` | Yes: args array received by hook |
| L2 | dialog drawn within 1s of PermissionRequest; fingerprint stable 3s with real statusLine, bg subagents, task list? | pin as designed | only bottom status rows change: one strip transform identical in `hook.sh` and `lib.sh`, shared-fixture test; still unstable: drop pending+pin (scraping only) | Yes: pin as designed. Fingerprint stable 3s after PermissionRequest. Bash permission dialog not yet observed. |
| L3 | PermissionRequest fires for AskUserQuestion? | drop PreToolUse matcher | keep | Yes: PermissionRequest fires for AskUserQuestion; drop PreToolUse AskUserQuestion matcher. |
| ExitPlanMode | approval fires PermissionRequest? | nothing | add ExitPlanMode to the PreToolUse matcher | Pending live data |
| L5 | idle_prompt about 60s after Esc/deny? | register idle | accept deny-within-1s risk | Pending live data (idle_prompt fires after Stop when user does not type) |
| L6a | capture Stop `background_tasks` type and status literals | use | drop `@tmuxai-claude-bg`; Stop only clears pending | Yes: use literals. Observed type 'shell' must be ignored; only 'running' status seen. |
| L6b | entries flat? | brace-free regex | drop bg entirely; no jq | Yes: entries flat; brace-free regex. |
| L6c | payload without `background_tasks` possible? | handled (bg untouched) | same code | Yes: Stop without background_tasks observed; handled (bg untouched). |
| L6d | SubagentStop carries the parent's remaining tasks without the finisher? | keep SubagentStop | Stop alone | No: SubagentStop lists finishing subagent itself as running. Use Stop alone; SubagentStop not registered. |
| L6e | final report-back gives Stop with an empty list? | clears promptly | 300s bound | Yes: later Stop payloads show empty list []; bg clears promptly. |
| L7 | bg subagent PermissionRequest draws a dialog? | nothing | pending skips payloads with an unescaped `agent_id` key | Pending live data (tool hooks fire in subagents with agent_id field) |
| L8 | user Stop hook blocks | no action | — | (no action expected) |
| L9 | nested `claude -p` overwrites? | record; ps/tty check deferred | nothing | Pending live data |
| L10 | claude in pane B with TMUX_PANE of pane A | guard no-op unless A's foreground is claude; record | — | Pending live data |
| L12 | /clear, resume, compact fire SessionStart? | reset handles | no extra: stale pending inert on screen change; bg bounded 300s | Yes: SessionStart fires with source 'compact' after compaction; SessionStart[startup] observed. /clear and resume pending. |
| Pin equality | with a dialog up, `@tmuxai-claude-pin` == `<epoch>:` + `state.tsv` field 2 | match | mismatch = silent fallback to scraping | Pending live data |
| Background sessions (new finding) | one Claude Code process in a pane can host several sessions (background jobs). Do hooks filter them? | hook accepts only pane's displayed session | — | No: all 4 observed background sessions resolved to same pane (%14) via shared ancestry. Design change required: hook must accept only the session actually displayed in the pane. How to distinguish from normal session's process ancestry: pending live data. |

Decide at L6, with spike data, whether to keep `@tmuxai-claude-bg` at all: if the roster scrape is reliable in the observed runs, take the "drop bg" branch. Keep SubagentStop mode, the L7 `agent_id` skip and the L9 ps/tty check spike-gated; do not build them speculatively.

## Implementation Notes (from the Critic)

- Re-confirm on a scratch `tmux -L` server, adding a `#` to the hook path: `%N` reaches the job unexpanded, delayed jobs run, a delayed job pending at `kill-server` never runs, the guard `#{&&:#{==:#{pane_current_command},claude},#{!=:#{@tmuxai-bound-key},}}` is truthy when the key is bound to `0`, `if-shell -F … "set-option … ; set-option -pu … ; set-option …"` runs every `;`-joined command, and `#{s/[^a-z0-9 ]//:@opt}` strips newline and tab.

## Verification

`tests/run.sh` green (fzf off PATH, no tmux server); `claude plugin validate claude-plugin`; `/hooks` lists the entries; `hook.sh pending`/`stop` under 20 ms; list-agents tick before/after with 3 Claude panes; the live checks in `quickstart.md`; `uninstall.tmux` leaves no `@tmuxai-claude-*` option.
