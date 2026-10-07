# Quickstart: Claude Hook-Reported Status

How to verify this feature. Basic popup install and the test runner are governed by `specs/001-agent-status-popup/quickstart.md`; this file covers only what 004 adds. Prerequisites are unchanged (tmux 3.3+, fzf 0.73.0+, bash 5) plus the Claude Code CLI.

## Install the plugin (the only install surface)

Claude Code loads hooks only from a Claude Code plugin; tmux does not load them. There is no `/plugin add` command and no tmux `source-file`.

```
claude plugin marketplace add /home/rabeta/git_apps/tmuxai
claude plugin install tmuxai-hook-spike@tmuxai-local
```

Then, in Claude Code, `/reload-plugins` and `/hooks` to confirm the hook entries are listed. (Marketplace `tmuxai-local` is `.claude-plugin/marketplace.json`; the plugin lives in `claude-plugin/`. The production plugin keeps this marketplace; its plugin name is set by T014.)

Single session without a machine-wide install: start Claude with `--plugin-dir /home/rabeta/git_apps/tmuxai/claude-plugin`.

**Privacy warning (spike plugin).** A marketplace install logs every Claude session on this machine, all tool calls, not just tmux panes. Raw payloads (prompts, file contents, paths) are stored locally under `~/.cache/tmuxai/hook-spike` (directory 0700, files 0600) until you delete them. Do not share the log as is.

**Removal.**

```
claude plugin uninstall tmuxai-hook-spike@tmuxai-local
claude plugin marketplace remove tmuxai-local
rm -r ~/.cache/tmuxai/hook-spike   # once no longer needed
```

## Spike scenarios (Phase 1)

Run inside tmux, in a Claude pane, with the plugin installed. Do each, then summarise.

1. Permission dialog left untouched for 3 seconds or more.
2. Approve a slow command (the dialog closes, the command keeps running).
3. Deny a permission dialog.
4. Esc on a permission dialog.
5. AskUserQuestion: answer it once, Esc it once.
6. ExitPlanMode (plan-mode approval).
7. Background subagents running, then finishing (including the final report-back).
8. `/clear`, resume, and compact.
9. Stay idle 60 seconds or more after an Esc or a deny.
10. A `claude` in another pane started with the first pane's `TMUX_PANE` value.
11. Optionally, a nested `claude -p` run from inside a Claude pane.

Summarise with `claude-plugin/spike-report.sh` (or `claude-plugin/spike-report.sh <log-file>`; default log `~/.cache/tmuxai/hook-spike/events.log`). It reports env and argv per event, event order per session, payload fields, `background_tasks` entries, and whether the pane fingerprint stayed stable across the +1s, +2s, +3s snapshots. Copy the findings into plan.md's "Live Findings" table (L1-L12, ExitPlanMode) and compare a logged fingerprint with the lister's `state.tsv` field 2 for the pin-equality row.

## Run the tests

`tests/run.sh`, no arguments, no tmux, no fzf. New cases cover `pane_fingerprint`, `claude_pending_flag`, `claude_bg_flag`, the OR composition, and the `hook.sh` subprocess with a stub `tmux`.

## End-to-end checks (after implementation)

With the production plugin loaded and a real statusLine:

1. Dialog up: the pane reads waiting immediately and while the dialog is untouched.
2. Esc or deny with the popup closed, then open it: not waiting.
3. Arrow keys inside a dialog: falls back to scraping (documented).
4. AskUserQuestion: waiting.
5. Background subagents: working while they run, then done.
6. Plain idle prompt: done.
7. Folder-trust or `/model` picker: waiting through scraping.
8. With a dialog up, `tmux show-options -pv -t <pane> @tmuxai-claude-pin` equals `<epoch>:` followed by `state.tsv` field 2.
9. Uninstall tmuxai: the hook writes nothing; `uninstall.tmux` leaves no `@tmuxai-claude-*` option on any pane.
10. Plugin disabled: behaviour identical to today.

Automated: the pure functions and the hook subprocess (`tests/run.sh`). Manual: everything above (Principle IV).

## Not here

- No setting for the 2-second grace or the 300-second bg window.
- No install path other than the Claude Code plugin.
