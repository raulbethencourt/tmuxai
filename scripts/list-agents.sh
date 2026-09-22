#!/usr/bin/env bash
# scripts/list-agents.sh — the lister (T016, T025, tasks.md; contracts/
# interfaces.md section 2).
#
# Reads the pane listing for every session on the server with one explicit
# tmux format string, in the exact tab-separated field order
# filter_valid_rows already expects: pane_ref, dead, agent, session, window,
# pane, title, path. dead (#{pane_dead}) is requested alongside the display
# fields solely because filter_valid_rows needs it to exclude dead panes
# before any state is ever attached to them (data-model.md "Validation
# rules"). window is assembled here, window_index and window_name joined
# with a colon, because that assembly is this script's job, not
# render_row's (tests/cases/render-row.sh). agent is the pane's reported
# foreground command, unvalidated at this point — filter_valid_rows is what
# checks it against the recognised three-name table (R2), so validation
# happens inline with filtering here.
#
# For every pane that survives filter_valid_rows — an agent pane only, never
# every pane on the server, because this runs once a second (R5) — captures
# that one pane's current visible content with a single bounded, read-only
# `tmux capture-pane -p` (no -S/-E: exactly one screenful, never scrollback,
# which is the "tail of a pane's captured content" T024's waiting
# signatures are matched against). Fingerprints that content with `cksum`,
# looks up the pane's previous fingerprint and change moment in the cache
# (read_cache), decides whether it changed this tick, and asks
# classify_state (T023) and waiting_matched (T024) for the real state in
# place of Story 1's placeholder. The complete set of this tick's records is
# then written back with write_cache (T022), replacing the file whole so
# panes absent this tick simply drop out of it (R8). The rendered rows are
# passed through order_rows (T048) before being printed, so the emitted
# inventory has a deterministic order (FR-014) regardless of the order this
# tick's `tmux list-panes` happened to return panes in.
#
# Exits zero even when the inventory is empty: that is valid output meaning
# no agents are running, and this script must not render any message about
# it (contracts/interfaces.md section 2) — scripts/popup.sh does that
# (T018). Exits non-zero only when the pane listing itself could not be
# gathered at all, e.g. no tmux server is reachable.
#
# Side effects: reads the tmux pane listing, captures content from detected
# agent panes only, and rewrites the cache file. Reads no process table and
# sends nothing to any pane (R2, contracts/interfaces.md section 2).
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# shellcheck source=./lib.sh
source "$script_dir/lib.sh"

_tmuxai_pane_format=$'#{pane_id}\t#{pane_dead}\t#{pane_current_command}\t#{session_name}\t#{window_index}:#{window_name}\t#{pane_index}\t#{pane_title}\t#{pane_current_path}'

# One file under the user's cache directory (constitution: "Persistent
# state ... lives in tmux options or in one file under the user's cache
# directory"), holding the Sample Record data-model.md describes. Missing
# or unreadable is never an error (R8) — read_cache already tolerates that.
_tmuxai_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/tmuxai"
_tmuxai_cache_file="$_tmuxai_cache_dir/state.tsv"
mkdir -p "$_tmuxai_cache_dir" 2>/dev/null

panes=$(tmux list-panes -a -F "$_tmuxai_pane_format") || exit 1

valid_rows=$(printf '%s\n' "$panes" | filter_valid_rows)

now=$(date +%s)

# Previous tick's records, indexed by pane_ref for O(1) lookup while
# walking this tick's panes below.
# See lib.sh's "_tmuxai_split_tab_line" comment for why this cannot be a
# plain `IFS=$'\t' read -r ...`: bash treats tab as IFS whitespace
# regardless of what IFS is set to, so a run with an empty field would
# collapse and shift every later field left by one. Substituting tab for
# the non-whitespace 0x1F Unit Separator before splitting avoids that.
declare -A _prev_fingerprint=()
declare -A _prev_changed_at=()
while IFS= read -r _cached_raw_line; do
    IFS=$'\x1f' read -r _cached_pane _cached_fingerprint _cached_changed_at \
        <<<"${_cached_raw_line//$'\t'/$'\x1f'}"
    [ -n "$_cached_pane" ] || continue
    _prev_fingerprint["$_cached_pane"]="$_cached_fingerprint"
    _prev_changed_at["$_cached_pane"]="$_cached_changed_at"
done < <(read_cache "$_tmuxai_cache_file")

rows_out=()
cache_out=()

# Same tab/IFS-whitespace workaround as the cache loop above and as
# lib.sh's filter_valid_rows/render_row/read_cache — see the comment above
# _tmuxai_split_tab_line in lib.sh. $valid_rows already passed through
# filter_valid_rows, but this is a second, independent split of that same
# eight-field row shape and needs the same fix.
while IFS= read -r _row_raw_line; do
    IFS=$'\x1f' read -r pane_ref dead agent session window pane title path \
        <<<"${_row_raw_line//$'\t'/$'\x1f'}"
    [ -n "$pane_ref" ] || continue

    content=$(tmux capture-pane -p -t "$pane_ref" 2>/dev/null)
    fingerprint=$(printf '%s' "$content" | cksum | cut -d' ' -f1)

    prev_fingerprint="${_prev_fingerprint[$pane_ref]:-}"
    prev_changed_at="${_prev_changed_at[$pane_ref]:-}"

    if [ -n "$prev_changed_at" ] && [ "$fingerprint" = "$prev_fingerprint" ]
    then
        changed_at="$prev_changed_at"
    else
        changed_at="$now"
    fi

    case "$changed_at" in
        '' | *[!0-9]*) ticks_since_change=0 ;;
        *) ticks_since_change=$((now - changed_at)) ;;
    esac

    waiting=$(printf '%s' "$content" | waiting_matched "$agent")
    state=$(classify_state "$waiting" "$ticks_since_change")

    cache_out+=("$(printf '%s\t%s\t%s' "$pane_ref" "$fingerprint" "$changed_at")")

    row=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$pane_ref" "$agent" "$session" "$window" "$pane" "$title" "$path" \
        | render_row "$state")
    rows_out+=("$row")
done <<<"$valid_rows"

if [ "${#cache_out[@]}" -gt 0 ]; then
    printf '%s\n' "${cache_out[@]}" | write_cache "$_tmuxai_cache_file"
else
    : | write_cache "$_tmuxai_cache_file"
fi

if [ "${#rows_out[@]}" -gt 0 ]; then
    printf '%s\n' "${rows_out[@]}" | order_rows
fi
