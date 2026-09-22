#!/usr/bin/env bash
# tmuxai.tmux — plugin entry point (T011, tasks.md; contracts/interfaces.md
# section 1).
#
# Run once by a plugin manager (or `tmux source-file`) when the plugin
# loads. Reads the key-binding option, falling back to a built-in default
# when it is unset, installs exactly one key binding, and returns. It starts
# nothing, writes nothing outside the binding itself, and leaves no
# background process behind. Removing the plugin does NOT run any cleanup
# automatically — TPM's own clean command only deletes the plugin's
# directory and invokes nothing inside it (confirmed by reading TPM's
# clean_plugins.sh). `uninstall.tmux`, alongside this file, unbinds the key
# and clears the tracking option below, but it must be run by hand —
# `tmux run-shell <plugin_dir>/uninstall.tmux` — before, or instead of,
# removing the plugin, or the key stays bound to a script that is gone
# (T038, T052).
set -u

_tmuxai_key_option="@tmuxai-key"
_tmuxai_bound_key_option="@tmuxai-bound-key"
_tmuxai_default_key="a"

plugin_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# shellcheck source=./scripts/lib.sh
source "$plugin_dir/scripts/lib.sh"

key=$(tmux show-option -gqv "$_tmuxai_key_option")
[ -n "$key" ] || key="$_tmuxai_default_key"

# If a previous load of this plugin bound a different key (the user changed
# @tmuxai-key and reloaded), that old binding is about to become untracked
# by the line below — unbind it first so it doesn't linger forever with
# nothing left to remove it (T053). Best-effort, like uninstall.tmux's own
# unbind: no previously recorded key, or the recorded key being the same
# one about to be (re)bound, are both fine and left alone. This does not
# restore whatever binding, if any, existed on that key before this plugin
# was ever installed — the plugin never recorded what was there before, so
# it has nothing to restore. Only bindings this plugin itself created are
# ever cleaned up.
previous_key=$(tmux show-option -gqv "$_tmuxai_bound_key_option")
if [ -n "$previous_key" ] && [ "$previous_key" != "$key" ]; then
    tmux unbind-key "$previous_key" 2>/dev/null
fi

# $plugin_dir is interpolated below into a command string that tmux itself
# later runs through a shell (run-shell), so it must be shell-quoted, not
# just embedded as plain text — an install path containing a space or a
# shell metacharacter would otherwise break the binding. shell_quote
# (scripts/lib.sh) renders it in portable single-quoted form, understood
# by any POSIX shell tmux might run this through, not only bash (same
# approach as scripts/popup.sh).
plugin_dir_q=$(shell_quote "$plugin_dir")

if tmux bind-key "$key" run-shell -b "${plugin_dir_q}/scripts/popup.sh"; then
    # Record exactly which key ended up bound, in the plugin's own option
    # (contracts/interfaces.md section 7: "reading and setting the plugin's
    # own options"). @tmuxai-key is the user's setting and may change or be
    # removed without the plugin's knowledge; this is the plugin's own note
    # to itself of what it actually did, so uninstall.tmux can unbind
    # precisely that key later — never guessing from a since-changed
    # @tmuxai-key or a since-changed built-in default — and then clear this
    # option too, leaving nothing behind.
    tmux set-option -g "$_tmuxai_bound_key_option" "$key"
else
    echo "tmuxai: could not bind key \"$key\""

    # The block above unbound $previous_key on the assumption that this
    # bind-key would succeed and this option would be overwritten to match.
    # It did not: $previous_key is now unbound, but the option above still
    # names it, so it would go on naming a key nothing is bound to. Only
    # true when $previous_key was actually unbound (non-empty and distinct
    # from $key) — otherwise the option, if set at all, still accurately
    # describes whatever remains bound and is left alone.
    if [ -n "$previous_key" ] && [ "$previous_key" != "$key" ]; then
        tmux set-option -gu "$_tmuxai_bound_key_option" 2>/dev/null
    fi
fi
