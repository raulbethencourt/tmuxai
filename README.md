<p align="center"><img src="docs/images/logo.svg" alt="tmuxai" width="360"></p>

# tmuxai

![The tmuxai popup open over a Claude session](docs/images/popup.png)

A tmux popup that lists every `claude`, `pi`, and `opencode` agent running anywhere on
the server, tells you which one is working, waiting on you, or done, and jumps you to
it. See [specs/001-agent-status-popup/spec.md](specs/001-agent-status-popup/spec.md) for
the full feature spec.

## Prerequisites

- tmux 3.3+
- [fzf](https://github.com/junegunn/fzf) — the popup, list, preview and live refresh are
  all fzf's. Without it on `PATH`, the key prints one readable line naming the problem
  instead of opening anything.

## Install

With a tmux plugin manager such as [TPM](https://github.com/tmux-plugins/tpm), add this
repository to `.tmux.conf`:

```tmux
set -g @plugin '<path-or-url-to-this-repository>'
```

Then `prefix + I` to fetch it and load it. While developing, point the plugin manager at
a local checkout instead — no build step either way.

## Use

`prefix` then `a` opens the popup. Move the selection with the usual fzf keys, `enter`
jumps to the highlighted agent's pane, `esc` closes the popup without changing anything.
The preview starts hidden; press `f2` (or `ctrl-/`, on terminals that deliver it) to show
the selected pane's recent output, and again to hide it.

## Actions

On a Claude Code row, four keys act on that agent without leaving the popup. Press
`alt-?` in the popup to show or hide the key legend. The popup's own up/down bindings
take precedence over custom up/down bindings in `FZF_DEFAULT_OPTS`.

- `alt-r` **reply**: the query line becomes the reply prompt "❯ " and does not name the
  project, so check the selected row before typing. Type one line and press Enter to send
  it to the agent's input and submit it. Esc, `ctrl-c` and an empty Enter return to the
  list with no message, and the popup stays open. Only works at an empty prompt; Claude's
  dimmed suggested reply counts as empty. Whitespace-only text is treated as empty.
  Typing does not filter the list in reply mode. `ctrl-q` closes the popup with no message.
- `alt-a` **approve**: with fzf, lists the permission prompt's own options, including
  always-allow, with the cursor on 1; pick one (digit keys jump and accept) and that single
  digit is sent. Without fzf it approves once (option 1, never always-allow). Question
  dialogs are still refused: answer those with `alt-q`.
- `alt-x` **kill**: stops the Claude session after a `y/N` question. The default is no.
  The session stays resumable with `claude attach <id>`, and the pane returns to its
  shell. Every other pane showing the same session stops too. The session is identified
  only by an exact `claude attach <id>` process line in the pane, or by a pane title that
  matches exactly one session in its folder. Otherwise, and in Claude's agent list, kill
  is refused. Restart is not offered.
- `alt-q` **answer**: answers a waiting question that has one pick. The popup lists the
  question and its numbered options: with `fzf` installed, press the option's number key
  or move to it and press Enter; without it, type the number and press Enter. The digit
  is sent to the pane with no Enter. `esc`, `ctrl-c`, EOF or an empty line cancels. Tabbed,
  multi-pick, permission, no-question and unreadable screens are refused with their
  reason. While background subagents run, the screen keeps changing, so the answer is
  refused as "changed since the last refresh".

Cancel a reply with `esc` or `ctrl-c`. In kill, `ctrl-c`, an empty line or `n` also cancels.

The four keys do nothing on pi or opencode rows; each says the action is for Claude
Code only.

Every action re-checks its pane before sending anything, and refuses with one line when:

- the pane changed since the popup last refreshed (for example, the agent started working
  or the text on screen moved);
- the pane is in copy mode, or its input is mirrored to other panes;
- the reply is busy, has draft text, or contains text Claude would read as a command or
  file mention (a leading `!`, `#`, `?`, `&` or `@`, an `@` mention, or a trailing
  `\` or `;`), or control characters.

Outcomes appear on the tmux message line while the popup stays open.

Action keys act only after you have moved the cursor onto the row. If a refresh moves the
selection by itself (for example, the row you were on disappeared), the keys do nothing
until you press a movement key. No message appears in that case.

## Restore Claude sessions after a reboot

[tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) reopens your panes after a
reboot, but a restarted `claude` starts a new session. With this line in `.tmux.conf`,
each restored pane that was running Claude reattaches its own background session with
`claude attach <id>`:

```tmux
set -g @resurrect-processes '"claude->/path/to/tmuxai/scripts/claude-resume.sh"'
```

Use the absolute path to your checkout, without a `~` prefix. When the session cannot be
identified with certainty, the pane opens `claude agents --cwd <folder>` instead, the
session list for that folder.

Requirements: tmux-resurrect, `jq`, and Claude Code background sessions (`claude agents`).

Known limits:

- The match relies on Claude Code setting the pane title to the session name.
- Two panes with the same session name in the same folder are ambiguous, so both fall back
  to the list.

## Options

| tmux option | Purpose | Default |
|---|---|---|
| `@tmuxai-key` | Which key, after `prefix`, opens the popup | `a` |

Popup size is not user-configurable: it is a built-in default, clamped to the terminal.
This is the deliberate limit of the configuration surface — see
[contracts/interfaces.md, section 8](specs/001-agent-status-popup/contracts/interfaces.md).

## Uninstall

Removing the plugin does **not** clean up after itself. TPM's own clean command
(`prefix + alt + u`) only deletes a plugin's directory once it's taken out of the plugin
list — it never runs anything inside that directory first, so the key binding is left
pointing at a script that no longer exists, and the plugin's own tracking option is left
set.

Run the uninstaller yourself, before or instead of removing the plugin:

```
tmux run-shell <plugin_dir>/uninstall.tmux
```

This unbinds the key and clears its own tracking option — nothing is left behind. It can
also be run by hand at any time to switch the plugin off without removing the checkout.
It does not restore a binding that existed on that key before tmuxai was installed — the
plugin never recorded what, if anything, was there before, so it has nothing to restore.

## Known fragile spot

Telling "waiting for you" apart from "done" works by matching each agent's prompt text
against the tail of its captured pane output. That match is only as good as the pattern:

- `pi` — confirmed against a real prompt.
- `claude` — matched on the selector footer, in its single-question form ("Enter to select ·
  ↑/↓ to navigate · Esc to cancel") and its tabbed multi-question form ("Enter to select ·
  Tab/Arrow keys to navigate · Esc to cancel"), and on the "No, and tell Claude what to do
  differently" option that ends every tool-permission dialog (checked against the strings
  in the installed Claude Code 2.1.292, not against a live dialog). A claude pane idle
  with background subagents running (its "● main" roster) reads as working.
- `opencode` — no pattern at all yet.

Until opencode is confirmed, an agent genuinely waiting on you can read as done instead.
It fails in the safe direction — you get a stale-looking row, never a crash or a false
"waiting" — but it means don't fully trust "done" for opencode yet.
