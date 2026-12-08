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
# SECURITY FIX (code review, 2026-09-23; supersedes the shape-check fix
# applied to filter_valid_rows and the reconstruction loop applied to
# render_display, both in lib.sh, neither of which holds on its own): path
# (#{pane_current_path}) is deliberately NOT part of the one bulk
# `tmux list-panes -F` call below any more — see _tmuxai_pane_format's own
# comment for why, and the per-pane loop further down for where a real,
# sanitised path is fetched instead. Every other field in that bulk call
# (pane_id, dead, agent, session name, window index/name, pane index, pane
# title) is tmux-controlled text, none of it able to smuggle a newline into
# the bulk listing's own tab/newline framing, but not all by the same
# mechanism: tmux itself rejects an embedded control byte, including a
# literal newline, when a session is named, a window is named or renamed, or
# a pane title is set — the guard behind session name, window index/name and
# pane title (pane_id and dead need no such guard either: neither is free
# text, both are tmux's own fixed-shape identifiers). agent
# (#{pane_current_command}) is protected differently, since nothing "sets" a
# reported command the way a session or window is named: MEASURED directly,
# against tmux 3.7b (the version this repository's own findings are already
# pinned to elsewhere, e.g. specs/003-three-pane-layout/research.md), a
# foreground process whose reported name would otherwise contain a control
# byte makes tmux report that field as the EMPTY string rather than the raw
# byte — a different mechanism with the same practical effect for this
# field, untested against other tmux versions per that same existing
# convention of stating what a live-tmux-behaviour claim is pinned to. A
# working directory has no such guard — the filesystem permits a
# literal newline in a directory name, and tmux passes #{pane_current_path}
# through unfiltered — so it was, before this fix, the one field able to
# fragment a single pane's bulk-listing line into two, the second one built
# entirely from attacker-chosen text and admitted as a wholly fabricated
# pane record (MEASURED: a crafted directory name reliably produced exactly
# this, with a pane_ref of the attacker's own choosing reaching selection
# tracking, the preview invocation and the post-selection field read, all
# of which trust column 1). Because that forged fragment can be built to
# carry precisely the tab count filter_valid_rows requires, no check
# performed after the bulk listing already contains the fragment can
# reliably tell it apart from a real record — the fix has to keep the
# hostile byte out of that one shared, multi-pane stream in the first
# place, which a per-field, per-pane fetch (below) does structurally: each
# pane's path is captured on its own into one bash string via command
# substitution, sanitised, and only then woven into that pane's own row —
# never sharing a stream with any other pane's data before that happens.
# filter_valid_rows's own shape check and render_display's own
# reconstruction loop (lib.sh) are consequently defence in depth from here
# on for this production pipeline, not the primary guard — see their own
# comments in lib.sh for the fuller reassessment. This is also why
# specs/003-three-pane-layout/contracts/interfaces.md section 1 no longer
# reads "unchanged" for this file; the amendment there records why.
#
# SECURITY HARDENING (defence in depth, owner direction, 2026-09-23): the
# two mechanisms named above — tmux rejecting a control byte when a session
# or window is named or a pane title is set, and tmux reporting agent as
# empty rather than raw when it would otherwise contain one — were both
# MEASURED true against the installed tmux, but neither is a specified
# guarantee this plugin controls. Every field of each pane's row, path
# included, is now also swept through `_tmuxai_sanitize_bulk_row` (lib.sh)
# at the point this file assembles that row, below, so no control or escape
# byte reaches the rendered stream regardless of what tmux version is
# installed or how it behaves.
#
# CORRECTED CLAIM (code review, 2026-09-23): this comment used to also claim
# the sweep stops a future, more permissive tmux from reopening the pane_ref
# forgery this file's own SECURITY FIX (above) closed. MEASURED false: that
# forgery works by a hostile newline fragmenting one bulk-listed line into
# two inside filter_valid_rows (lib.sh) — upstream of this per-pane sweep —
# and no amount of stripping control bytes out of an already-fragmented
# row's fields can undo that fragmentation. A future tmux that stopped
# rejecting a control byte in a session/window name or pane title would
# still reopen that channel; only tmux's own validation, not this sweep,
# guards against it. See filter_valid_rows's own SECURITY FIX/CORRECTION
# comments (lib.sh) for the fuller reassessment.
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
#
# T006 (specs/002-popup-visual-redesign/tasks.md; contracts/interfaces.md
# section 1): accepts one optional positional argument, a target list width
# in terminal cells, passed straight through as render_display's own WIDTH
# argument below when given — tolerant of being absent or non-numeric,
# exactly as render_display itself already is, since this script does not
# need to re-validate what render_display already validates. The final
# output stage is order_rows piped into render_display: order_rows sorts on
# the plain eight-field rows and must never have to reason about ANSI
# escape sequences inside a sort key (research.md R9), strictly before
# render_display embeds any colour. group_rows used to run between the two,
# inserting a Spacer Row between Session Groups; removed (UI defect fix,
# owner direction, 2026-09-23, specs/003-three-pane-layout/tasks.md T049) —
# see scripts/lib.sh's own comment at that function's former location.
#
# REGRESSION FIX (code review, 2026-09-23): when this script is called with
# NO width argument at all — scripts/popup.sh's every(1) reload bind, from
# this fix onward — the positional argument is no longer the only source of
# WIDTH. This process, spawned by fzf itself for the reload, already
# inherits $FZF_COLUMNS/$FZF_PREVIEW_COLUMNS from fzf's own environment
# (fzf's manual, "ENVIRONMENT VARIABLES EXPORTED TO CHILD PROCESSES"); the
# real list-column width is resolved from those via list_column_width
# (scripts/lib.sh) exactly when $1 is absent, so the reload bind itself can
# stay as simple as calling this script with no argument at all, rather
# than embedding width arithmetic in the fzf --bind string it is invoked
# from. An explicit $1, when given, always wins outright — this is what
# lets scripts/popup.sh's own pre-fzf seed call keep passing its own
# separately-computed estimate for the one frame drawn before fzf has
# started and $FZF_COLUMNS does not exist yet.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# shellcheck source=./lib.sh
source "$script_dir/lib.sh"

# See this file's own REGRESSION FIX comment above: an explicit $1 always
# wins; only when it is empty does $FZF_COLUMNS/$FZF_PREVIEW_COLUMNS (real
# environment variables in the every(1) reload's own process, exported by
# fzf itself) get consulted at all.
_tmuxai_list_width="${1:-}"
if [ -z "$_tmuxai_list_width" ]; then
    _tmuxai_list_width=$(list_column_width \
        "${FZF_COLUMNS:-}" "${FZF_PREVIEW_COLUMNS:-}")
fi

# _tmuxai_pane_format deliberately omits #{pane_current_path} and ends in a
# literal trailing tab instead, producing an always-empty 8th field: seven
# tabs, eight fields, exactly the shape filter_valid_rows and render_row
# already require (see the SECURITY FIX comment above for why path cannot
# safely be part of this bulk, multi-pane, single tmux-call listing at
# all). The per-pane loop below replaces that empty placeholder with a
# real, individually-fetched, individually-sanitised path for every pane
# that survives filter_valid_rows.
_tmuxai_pane_format=$'#{pane_id}\t#{pane_dead}\t#{pane_current_command}\t#{session_name}\t#{window_index}:#{window_name}\t#{pane_index}\t#{pane_title}\t'

# The three Claude hook pane options in one format. `s!...!!:` is tmux's
# regex substitution (always extended regex), deleting the matched bytes. The
# pending and bg fields keep digits only. The pin class is spelled as removal
# ranges (\x01-/ and <-\x7f) so it keeps digits, colon, semicolon and bytes
# >= 0x80: a literal colon inside a modifier argument would end it, and ";" is
# excluded from the range because the format parser also ends a modifier
# argument at ";" or ":". Keeping those extra bytes is safe because the reader
# validates the pin by exact equality with "<pending>:<fingerprint>"; "|" and
# newline are always removed, so the "|" split cannot shift.
_tmuxai_claude_opts_format=$'#{s![^0-9]!!:@tmuxai-claude-pending}|#{s![\x01-/<-\x7f]!!:@tmuxai-claude-pin}|#{s![^0-9]!!:@tmuxai-claude-bg}'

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
    # dead (field 2) is read as the positional placeholder "_": filter_valid_rows
    # has already excluded every dead pane before this loop ever runs, so this
    # loop itself has no use for the field — read it into "_" (bash's own
    # conventionally-ignored variable name, recognised as such by shellcheck)
    # rather than into a named variable this loop never reads, which is what a
    # static-analysis pass flags as unused.
    IFS=$'\x1f' read -r pane_ref _ agent session window pane title path \
        <<<"${_row_raw_line//$'\t'/$'\x1f'}"
    [ -n "$pane_ref" ] || continue

    # SECURITY FIX (see _tmuxai_pane_format's own comment above): path is
    # never read from the bulk listing (always empty there by construction)
    # — fetched here instead, one pane at a time, for pane_ref values that
    # have already survived filter_valid_rows. `tmux display-message`'s own
    # output for this single pane is captured whole, via command
    # substitution, into one shell string; command substitution does not
    # split on an embedded newline the way a line-oriented `read` does, so
    # a raw newline in this pane's own working-directory name lands as
    # ordinary character data in $path, never as a stream delimiter another
    # pane's data could be smuggled across. _tmuxai_sanitize_field (lib.sh)
    # — the same helper render_display and render_info already use for
    # every other free-text field they render — then strips that newline
    # (and any other C0/DEL/conditional-C1 control byte) before $path is
    # ever woven into this pane's own tab-separated row below, so no byte
    # capable of breaking that row's line-and-tab framing reaches the
    # stream filter_valid_rows, render_row, order_rows and render_display
    # all still share downstream.
    path=$(tmux display-message -p -t "$pane_ref" '#{pane_current_path}' 2>/dev/null)
    path=$(_tmuxai_sanitize_field "$path")

    content=$(tmux capture-pane -p -t "$pane_ref" 2>/dev/null)
    fingerprint=$(printf '%s' "$content" | pane_fingerprint)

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
    working=$(printf '%s' "$content" | working_matched "$agent")

    # Claude hook signals (@tmuxai-claude-{pending,pin,bg}, written by the
    # plugin's Claude Code hooks): OR-only, so a hook can add waiting/working
    # to what the screen shows but never remove it. Fetched per Claude pane
    # (one tmux call, captured whole like path above — never read from the
    # bulk listing, whose line framing a pane-controlled value could break),
    # each value sanitised by tmux itself to digits (pin: digits, colon, semicolon and
    # bytes >= 0x80; safe because the pin is only ever compared for exact
    # equality with "<epoch>:<fingerprint>") and joined with "|", which the sanitising removes from the values.
    if [ "$agent" = "claude" ]; then
        claude_opts=$(tmux display-message -p -t "$pane_ref" \
            "$_tmuxai_claude_opts_format" 2>/dev/null)
        IFS='|' read -r claude_pending claude_pin claude_bg \
            <<<"$claude_opts"
        if [ "$(claude_pending_flag "$now" "${claude_pending:-}" \
            "${claude_pin:-}" "$fingerprint")" = 1 ]; then
            waiting=1
        fi
        if [ "$(claude_bg_flag "$now" "${claude_bg:-}")" = 1 ]; then
            working=1
        fi
    fi

    state=$(classify_state "$waiting" "$ticks_since_change" "$working")

    cache_out+=("$(printf '%s\t%s\t%s' "$pane_ref" "$fingerprint" "$changed_at")")

    # SECURITY HARDENING (defence in depth, owner direction, 2026-09-23):
    # pane_ref, agent, session, window, pane and title all still reach here
    # exactly as the single bulk `tmux list-panes -F` call above reported
    # them — protected today, per `_tmuxai_pane_format`'s own comment, by a
    # mix of tmux's own input validation (session/window/title) and tmux's
    # empty-rather-than-raw behaviour (agent), neither of which this
    # codebase enforces itself. Every field of this row — including path,
    # already sanitised once above, harmlessly re-swept here too — is now
    # run through `_tmuxai_sanitize_bulk_row` (lib.sh) so no control or
    # escape byte reaches render_row's output regardless of what tmux hands
    # over. That covers escape-byte injection only, not the pane_ref forgery
    # a future, more permissive tmux could still reopen upstream of this
    # sweep — see this file's own SECURITY HARDENING comment above (near
    # `_tmuxai_pane_format`) for the corrected scope, and that function's
    # own comment for why this sweep lives here rather than inside
    # filter_valid_rows or render_row.
    row=$(_tmuxai_sanitize_bulk_row \
        "$pane_ref" "$agent" "$session" "$window" "$pane" "$title" "$path" \
        | render_row "$state")
    rows_out+=("$row")
done <<<"$valid_rows"

# T035 (specs/002-popup-visual-redesign/tasks.md; contracts/interfaces.md
# section 1, research.md R10): summarize_counts reads the same Agent
# Instance rows already classified this tick (rows_out, eight-field shape —
# group_rows, which used to insert a Spacer Row into this stream, is
# removed, tasks.md T049) and writes
# "#counts\t<n_working>\t<n_waiting>", prepended ahead of the per-pane
# records write_cache already wrote every tick. No additional
# `tmux capture-pane` call: the counts come from classification work this
# script already performed for the rows themselves.
if [ "${#rows_out[@]}" -gt 0 ]; then
    counts_line=$(printf '%s\n' "${rows_out[@]}" | summarize_counts)
else
    counts_line=$(summarize_counts </dev/null)
fi

{
    printf '%s\n' "$counts_line"
    if [ "${#cache_out[@]}" -gt 0 ]; then
        printf '%s\n' "${cache_out[@]}"
    fi
} | write_cache "$_tmuxai_cache_file"

if [ "${#rows_out[@]}" -gt 0 ]; then
    # Hidden field 3 (spec 006): this tick's fingerprint, joined on field 1.
    printf '%s\n' "${rows_out[@]}" | order_rows | render_display "$_tmuxai_list_width" \
        | awk -F'\t' 'NR == FNR { fp[$1] = $2; next } { print $0 "\t" fp[$1] }' \
            <(printf '%s\n' "${cache_out[@]}") -
fi
