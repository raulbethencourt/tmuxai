---

description: "Task list for Claude hook-reported status"

---

# Tasks: Claude Hook-Reported Status

**Input**: `/specs/004-claude-hook-status/` — spec.md, plan.md, quickstart.md; approved design `plan-004-claude-hook-status-v3.md`

**Tests**: Pure logic gets a failing test before its implementation: `pane_fingerprint`, `claude_pending_flag`, `claude_bg_flag`, the OR composition through `classify_state`, and the `hook.sh` subprocess (stub `tmux` in `mktemp -d`, cleaned up). Glue that needs live Claude Code and a live tmux server (hook firing, option persistence, fingerprint equality with a real statusLine) is verified by hand per `quickstart.md`. No existing test file is modified.

**Organization**: Phase 1 spike (live verification only), Phase 2 implementation (tests first), Phase 3 verification.

## Format: `[ID] [P] Description`

- **[P]**: different files, no dependency on a task in flight

## Paths

- Built: `.claude-plugin/marketplace.json`, `claude-plugin/.claude-plugin/plugin.json`, `claude-plugin/hooks/hooks.json`, `claude-plugin/hook.sh` (logging-only), `claude-plugin/spike-report.sh`, `claude-plugin/README.md`
- To change: `scripts/lib.sh`, `scripts/list-agents.sh`, `scripts/preview.sh`, `uninstall.tmux`, `README.md`, `claude-plugin/hook.sh`, `claude-plugin/hooks/hooks.json`
- New: `tests/cases/*`, `tests/fixtures/claude-hook-*.json` (redacted)

---

## Phase 1: Spike — live verification

**Purpose**: Settle the decision points in plan.md's "Live Findings" with real Claude Code before any production code. The logging-only plugin is already built (marketplace `tmuxai-local`, plugin `tmuxai-hook-spike`); it records raw payloads and screen fingerprints under `~/.cache/tmuxai/hook-spike` (0700/0600). No unit tests in this phase.

- [x] T001 Build the logging-only spike plugin: `claude-plugin/` (manifest, `hooks/hooks.json`, `hook.sh`, `spike-report.sh`, `README.md`) and the root `.claude-plugin/marketplace.json`.
- [ ] T002 Install the spike (`claude plugin marketplace add /home/rabeta/git_apps/tmuxai`, `claude plugin install tmuxai-hook-spike@tmuxai-local`, `/reload-plugins`, `/hooks`), or run one session with `claude --plugin-dir <repo>/claude-plugin`. Record L11: validate (`claude plugin validate claude-plugin`), install, `/hooks` listing, and whether an edit applies after `/reload-plugins`.
- [ ] T003 Exercise the scenarios in `quickstart.md` "Spike scenarios" (permission dialog untouched 3s+, slow approve, deny, Esc, AskUserQuestion answered and Esc'd, ExitPlanMode, background subagents running then finishing, /clear, resume, compact, idle 60s+ after Esc/deny, a claude in another pane with the first pane's `TMUX_PANE`, optionally nested `claude -p`).
- [ ] T004 Run `claude-plugin/spike-report.sh` and fill the Finding column of plan.md's "Live Findings" for L1-L12 and ExitPlanMode.
- [ ] T005 With a dialog up, compare the logged pane fingerprint against the lister's `state.tsv` field 2 (pin-equality row).
- [ ] T006 [P] Save redacted fixtures from the captures: `tests/fixtures/claude-hook-*.json` (Stop with running subagent, Stop with empty list, Stop without `background_tasks`, SubagentStop if L6d is Yes) and the dialog and statusLine pane captures.
- [ ] T007 Decide the L6 bg question (keep `@tmuxai-claude-bg` or take the "drop bg" branch) and every other branch; if a finding makes the design impossible (L1 No, or L2 still unstable), halt and raise it with the owner before Phase 2.

---

## Phase 2: Implementation — tests first

### Tests (write, run, see RED)

- [ ] T008 [P] `tests/cases/` case for `pane_fingerprint`: equals the former `printf '%s' "$content" | cksum | cut -d' ' -f1`, including trailing-blank stripping.
- [ ] T009 [P] `tests/cases/` case for `claude_pending_flag`: empty/non-digit → 0; age 0/1/2 with no pin → 1; age 3 no pin → 0; pin `E:FP` equal to current → 1; different fingerprint → 0; older-epoch pin with equal fingerprint → 0; malformed pin → 0; future → 0.
- [ ] T010 [P] `tests/cases/` case for `claude_bg_flag`: age 0 → 1; 300 → 1; 301 → 0; future → 0; invalid → 0.
- [ ] T011 [P] `tests/cases/` case for OR composition via `classify_state`: roster without bg → working; bg without roster → working; pending without scraped → waiting; scraped waiting without pending → waiting; all 0 → today's result.
- [ ] T012 `tests/cases/` hook-subprocess case (stub `tmux` in `mktemp -d` recording argv and serving a capture fixture; cleaned up): invalid `TMUX_PANE` → no call; pending → guarded `if-shell` (`#{!=:#{@tmuxai-bound-key},}` and `pane_current_command`) setting digits and unsetting pin, then `run-shell -b -d 1` with a correctly quoted path (space, `'` and `#` in path); `pin E %N` → `E:` plus `pane_fingerprint` of the fixture; stop with running subagent → set bg, unset pending; empty list, shell/monitor-only, status completed, escaped type text → unset bg and pending; no `background_tasks` key → unset pending only; subagent-stop never touches pending; reset unsets all three; unknown mode → no call; stub exit 1 → exit 0; stdout and stderr always empty. Update `tests/run.sh`'s header comment to record this one deviation (the header is a comment, not a test).

### Implementation

- [ ] T013 `scripts/lib.sh`: add `pane_fingerprint` (stdin → `cksum`, exactly the lister's method), `claude_pending_flag NOW PENDING PIN FP`, `claude_bg_flag NOW BG`; add the L2-branch status-row strip transform only if T004 chose that branch. Make T008-T011 GREEN.
- [ ] T014 Replace the spike logger with the production `claude-plugin/hook.sh` (modes pending, pin, stop, reset; subagent-stop and idle only if L6d / L5 are Yes) and `claude-plugin/hooks/hooks.json` (events per plan.md, exec form, timeout 2, not async); update `claude-plugin/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` for the production plugin. Self-contained, never sources `lib.sh`. Make T012 GREEN.
- [ ] T015 [P] `scripts/list-agents.sh`: use `pane_fingerprint`; for Claude panes, one `display-message` fetch of the three options (format in plan.md), split with `IFS='|'`, OR the flags with the scraped flags before `classify_state`. No cache changes.
- [ ] T016 [P] `scripts/preview.sh`: same fetch and OR; fingerprint from the lister's cached `state.tsv` field 2.
- [ ] T017 `uninstall.tmux`: unset the three options on every pane.
- [ ] T018 [P] `claude-plugin/README.md`: replace the spike text with the plugin's install and removal via the local marketplace (`claude plugin marketplace add`, `claude plugin install …@tmuxai-local`, `/reload-plugins`, `/hooks`; `claude plugin uninstall`, `claude plugin marketplace remove tmuxai-local`).
- [ ] T019 [P] `README.md`: document the plugin install/uninstall through the local marketplace (no tmux `source-file`; Claude loads the hook), the three pane options and reader rule briefly, and rewrite "Known fragile spot".

---

## Phase 3: Verification

- [ ] T020 `tests/run.sh` green with fzf off PATH and no tmux server; `claude plugin validate claude-plugin`; `/hooks` lists the entries.
- [ ] T021 Live checks from `quickstart.md` "End-to-end checks", with the real statusLine.
- [ ] T022 `hook.sh pending`/`stop` under 20 ms; list-agents tick before/after with 3 Claude panes.
- [ ] T023 Uninstall: `uninstall.tmux` leaves no `@tmuxai-claude-*` option; plugin disabled → behaviour identical to today; non-Claude panes unaffected.
- [ ] T024 Re-confirm the tmux facts on a scratch `tmux -L` server (list in plan.md "Implementation Notes"), with a `#` in the hook path.

---

## Dependencies

- Phase 2 waits for T004-T007 (Live Findings filled, branches chosen).
- Tests T008-T012 must be written and RED before T013-T014.
- T015-T016 depend on T013. T014 can proceed in parallel with T013.
- Phase 3 depends on Phase 2 GREEN.
- Commits are made only on the owner's explicit confirmation.
