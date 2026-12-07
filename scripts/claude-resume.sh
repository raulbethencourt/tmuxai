#!/usr/bin/env bash
# scripts/claude-resume.sh — run by tmux-resurrect inside a restored pane that
# was running claude. Reattaches that pane's Claude background session when it
# can be identified unambiguously; otherwise opens the agents list. It always
# ends by exec'ing claude, never by failing.

fallback() { exec claude agents --cwd "$PWD"; }

# Leading status glyph: one non-ASCII UTF-8 char plus a space. Byte ranges under
# LC_ALL=C so the result does not depend on the server's locale.
strip_glyph() { LC_ALL=C sed -E 's/^[\xc2-\xf4][\x80-\xbf]+ //'; }

key=$(tmux display-message -p -t "${TMUX_PANE:-}" '#S	#I	#P') || fallback

dir=$(tmux show-option -gqv @resurrect-dir 2>/dev/null)
dir=${dir/#\~/$HOME}
dir=${dir//\$HOME/$HOME}
last="${dir:-${XDG_DATA_HOME:-$HOME/.local/share}/tmux/resurrect}/last"
[ -r "$last" ] || fallback

# Pane rows for this folder: titles of every pane, and this pane's own title.
# awk, not `read`: field 7 may be empty and IFS-tab splitting would collapse it.
titles=$(awk -F'\t' -v d=":$PWD" '$1=="pane" && $8==d {print $7}' "$last" | strip_glyph)
own=$(awk -F'\t' -v k="$key" -v d=":$PWD" \
    '$1=="pane" && $8==d && ($2 FS $3 FS $6)==k {print $7; exit}' "$last" | strip_glyph)
[ -n "$own" ] || fallback
[ "$(printf '%s\n' "$titles" | grep -Fxc -- "$own")" = 1 ] || fallback

id=$(timeout 10 claude agents --json --all 2>/dev/null |
    jq -r --arg n "$own" --arg d "$PWD" \
        '[.[] | select(.name == $n and .cwd == $d)] | if length == 1 then .[0].id else empty end' \
        2>/dev/null) || fallback
[[ $id =~ ^[0-9a-f]{8}$ ]] || fallback

exec claude attach "$id"
