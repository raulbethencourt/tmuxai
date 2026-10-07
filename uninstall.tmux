#!/usr/bin/env bash
# uninstall.tmux — clean unload (T038, tasks.md; contracts/interfaces.md
# sections 1 and 7; FR-018).
#
# Nothing runs this automatically. TPM's own clean_plugins.sh (checked by
# reading it) only deletes a plugin's directory when the plugin is taken
# out of the list — it never invokes any script inside that directory
# first, this one included. Removing tmuxai from the plugin list and
# running TPM's clean command therefore leaves the key bound to a script
# that no longer exists unless this file is run first. Run it by hand
# before, or instead of, removing the plugin — `tmux run-shell <plugin_dir>/
# uninstall.tmux` — to switch the plugin off cleanly (T052).
#
# Unbinds exactly the key tmuxai.tmux recorded when it loaded (never a
# freshly re-resolved @tmuxai-key or built-in default, which may have
# changed since install) and clears that tracking option — removing
# exactly what this plugin itself created, and nothing more. The plugin
# registers no tmux hook, so there is none to remove here. Besides that
# option, the Claude Code hooks may have set the pane options
# @tmuxai-claude-pending, @tmuxai-claude-pin and @tmuxai-claude-bg on any
# pane; those are unset on every pane of every session. This does not
# restore a binding that existed on that key before tmuxai was ever
# installed — the plugin never recorded what, if anything, was there
# before, so it has nothing to restore (see tmuxai.tmux, T053).
set -u

_tmuxai_bound_key_option="@tmuxai-bound-key"

bound_key=$(tmux show-option -gqv "$_tmuxai_bound_key_option")

if [ -n "$bound_key" ]; then
    tmux unbind-key "$bound_key" 2>/dev/null
fi

tmux set-option -gu "$_tmuxai_bound_key_option" 2>/dev/null

# The pane options the Claude hooks may have left behind, on every pane of
# the server. Errors are silenced: no server or no panes must not abort the
# rest of the uninstall, and unsetting an option that is not set is harmless.
for _tmuxai_pane in $(tmux list-panes -a -F '#{pane_id}' 2>/dev/null); do
    for _tmuxai_opt in pending pin bg; do
        tmux set-option -pu -t "$_tmuxai_pane" \
            "@tmuxai-claude-$_tmuxai_opt" 2>/dev/null
    done
done
