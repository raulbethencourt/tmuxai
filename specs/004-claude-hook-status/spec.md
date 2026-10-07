# Feature Specification: Claude Hook-Reported Status

**Feature Branch**: none — spec directory `specs/004-claude-hook-status` (no branch automation configured)

**Created**: 2026-10-07

**Status**: Draft

**Input**: Approved plan `plan-004-claude-hook-status-v3.md` (including the Critic final-check notes and open-question defaults, accepted by the owner 2026-10-07)

## Problem Statement

The popup classifies a Claude Code pane by scraping its visible content. Several scraping fixes have already landed (permission dialogs, running subagents, dialogs with a task list below them); the remaining weakness is that two facts are shown on screen unreliably or not at all:

1. **A permission or question dialog is pending.** Whether the dialog is detected depends on how Claude Code lays out the screen.
2. **Background subagents are running** while Claude's own prompt is idle. The screen only shows this through a roster that lags.

Claude Code knows both facts exactly and can report them through hooks. Hooks add signals; they never remove any, so the scraper keeps working for every pane and for every agent that is not Claude Code.

## Solution Approach

A Claude Code plugin ships one hook script. Its hooks write three tmux pane options. The popup readers (`scripts/list-agents.sh`, `scripts/preview.sh`) fetch those options in one `display-message` call per Claude pane, derive two flags with a stateless rule, and OR them with the scraped `waiting_matched` / `working_matched` flags before the unchanged `classify_state`. When the options are absent, malformed or stale, the flags are 0 and scraping alone decides.

Claude Code loads hooks only from a Claude Code plugin or from Claude settings; this design deliberately avoids touching Claude settings, so the only install surface is a Claude Code plugin delivered through a local marketplace in this repository (`.claude-plugin/marketplace.json`, plugin in `claude-plugin/`). tmux does not load the hook.

## User-Facing Behaviour (Three Product Rules)

1. **Plain idle prompt = done**: idle prompt visible, no dialog, no background subagents, hook options absent or stale → `classify_state` returns idle.
2. **Pending dialog = waiting**: a PermissionRequest (or an AskUserQuestion PreToolUse) sets the pending option; one second later a pin of the pane's screen fingerprint is taken. The pane reads as waiting while the pending event is at most 2 seconds old, or for as long as the pin equals the current screen fingerprint. Esc or deny changes the screen, so the pin stops matching and scraping decides again.
3. **Idle with own running background subagents = working**: a Stop payload showing running subagents refreshes the bg option; the pane reads as working while that option is at most 300 seconds old. A Stop payload with no running subagent clears it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hooks MUST report "dialog pending" and "background subagents running" to tmux pane options, independently of what the scraper can see.
- **FR-002**: The reader rule MUST be stateless and identical in `list-agents.sh` and `preview.sh`: pending flag = 1 iff the pending epoch is valid AND (`0 <= now - epoch <= 2` OR pin == `<epoch>:<current fingerprint>`); bg flag = 1 iff `0 <= now - bg_epoch <= 300`. Anything empty, non-numeric, malformed or in the future yields 0.
- **FR-003**: The pin MUST be bound to its pending epoch (a pin from an older event never matches) and taken by a one-shot tmux server job 1 second after the pending event. The 2-second grace equals the pin delay plus 1.
- **FR-004**: The current fingerprint MUST come from one shared function, `pane_fingerprint`, producing exactly the value the lister already stores (`cksum` of the captured content, trailing blank lines stripped). The preview uses the lister's cached `state.tsv` field 2.
- **FR-005**: The hook MUST write only when the target pane's foreground command is `claude` and `@tmuxai-bound-key` is non-empty, so it is a no-op after tmuxai is uninstalled.
- **FR-006**: `uninstall.tmux` MUST unset the three options on every pane.
- **FR-007**: `hook.sh` MUST be self-contained (never sources `lib.sh`, no `jq`), always exit 0 with empty stdout and stderr, and do nothing outside tmux or with an invalid `TMUX_PANE`. No payload byte may reach a command line; its own path is single-quoted (`'` → `'\''`) and `#` doubled for tmux format expansion, or the pin is skipped if the path cannot be made safe.
- **FR-008**: Every hook-derived signal MUST fall back to scraping when absent or stale; plugin disabled or uninstalled behaviour MUST equal today's.
- **FR-009**: The hook MUST NOT delay Claude: registered in exec form, timeout 2, not async; the pin job runs on the tmux server in the background.

### Key Entities

- **@tmuxai-claude-pending**: epoch seconds, set on PermissionRequest and PreToolUse (AskUserQuestion). Unset by Stop, reset (SessionStart/SessionEnd) and, if L5 is Yes, idle_prompt.
- **@tmuxai-claude-pin**: `<epoch>:<cksum>`, written by the pin job; unset whenever a new pending is set and by reset.
- **@tmuxai-claude-bg**: epoch seconds, refreshed whenever a Stop (or SubagentStop, if L6d is Yes) payload has a `background_tasks` key with a running subagent entry; unset when the key is present without one; left untouched when the key is absent; unset by reset.

## Success Criteria *(mandatory)*

- **SC-001**: With a dialog up, the pane reads waiting immediately and for as long as the dialog is untouched, even when the scraper does not see it.
- **SC-002**: After Esc or deny with the popup closed, reopening it shows scraping's verdict, not waiting. Known exception (accepted risk): deny within about 1 second of the dialog and then leaving the pane makes the pin capture the idle prompt, so the pane reads waiting until any screen change in that pane.
- **SC-003**: Background subagents read as working while they run and return to the scraped state after they finish, or after at most 300 seconds without a refresh.
- **SC-004**: Uninstalling tmuxai leaves no `@tmuxai-claude-*` option on any pane; with the plugin disabled the popup behaves exactly as before.
- **SC-005**: `hook.sh pending` and `stop` complete in under 20 ms, and a list-agents tick with three Claude panes is not measurably slower.

## Assumptions

- Claude Code 2.1.292 and tmux 3.7b (README prerequisite 3.3+; `run-shell -d` needs 3.2+).
- The hook receives `TMUX` and `TMUX_PANE`, and exec-form `args` work (spike items L1; the plan names the fallback if not).
- The dialog is drawn and the screen is stable for 3 seconds with a real statusLine (spike item L2; the plan names the fallback if not).
- Live Claude Code facts the design depends on (L1-L12, ExitPlanMode, pin equality) are settled by the spike before production code is written.

## Out of Scope

- Any change to how non-Claude agents are classified.
- Refresh rate, layout or other popup behaviour.
- Installing the hook through Claude settings or any path other than the Claude Code plugin.
- Detecting which of several `claude` processes in one pane owns an event (nested `claude -p` is recorded in the spike; the ps/tty check is deferred unless it shows overwriting).
