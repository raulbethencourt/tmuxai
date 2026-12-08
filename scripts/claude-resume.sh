#!/usr/bin/env bash
# scripts/claude-resume.sh — run by tmux-resurrect inside a restored pane that
# was running claude. Reattaches that pane's Claude background session when it
# can be identified unambiguously; otherwise opens the agents list. It always
# ends by exec'ing claude, never by failing.

fallback() { exec claude agents --cwd "$PWD"; }

source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh" 2>/dev/null || fallback

key=$(tmux display-message -p -t "${TMUX_PANE:-}" '#S	#I	#P') || fallback

dir=$(tmux show-option -gqv @resurrect-dir 2>/dev/null)
dir=${dir/#\~/$HOME}
dir=${dir//\$HOME/$HOME}
last="${dir:-${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect}/last"
[ -r "$last" ] || fallback

# Pane rows for this folder: titles of every pane, and this pane's own title.
# awk, not `read`: field 7 may be empty and IFS-tab splitting would collapse it.
titles=$(awk -F'\t' -v d=":$PWD" '$1=="pane" && $8==d {print $7}' "$last" | strip_status_glyph)
own=$(awk -F'\t' -v k="$key" -v d=":$PWD" \
    '$1=="pane" && $8==d && ($2 FS $3 FS $6)==k {print $7; exit}' "$last" | strip_status_glyph)
[ -n "$own" ] || fallback
[ "$(printf '%s\n' "$titles" | grep -Fxc -- "$own")" = 1 ] || fallback

id=$(timeout 10 claude agents --json --all 2>/dev/null | session_id_by_name_cwd "$own" "$PWD")
[ -n "$id" ] || fallback

exec claude attach "$id"
