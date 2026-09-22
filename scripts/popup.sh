#!/usr/bin/env bash
# scripts/popup.sh — the popup (T012, T017, T018, tasks.md; contracts/
# interfaces.md section 4).
#
# Preconditions, checked before anything is drawn (T012): fzf is present,
# and a tmux server is reachable. A missing dependency is reported as one
# readable line and a non-zero exit, never a trace or raw shell error text
# (FR-017). The line goes to standard output rather than standard error:
# tmux's own run-shell surfaces a command's output as a status-line message,
# which is the "tmux's own messaging" channel the constitution requires — no
# separate `tmux display-message` call is needed, and one would not work
# reliably for the "no server reachable" case in any case.
#
# Beyond the preconditions, this phase (User Story 1) seeds fzf's own tmux
# popup mode with scripts/list-agents.sh and handles the empty inventory
# (T018). User Story 2 (T026) adds the one-second self-refresh: fzf's
# every(1) timer event bound to a synchronous reload of the lister, per the
# exact form confirmed in the installed fzf's own manual (R5) —
#   fzf --track --id-nth 1 --bind 'every(1):reload-sync:<lister>'
# — paired with --track and --id-nth 1 so the cursor stays pinned to the
# pane-reference column (field 1) across every reload rather than drifting
# under the user once a second. Without that pairing the refresh would fight
# the user's own selection, per R5. The preview window is a later story and
# is deliberately absent — adding it now would make this phase untestable
# on its own.
#
# User Story 3 (T028-T031) adds the jump. The invoking client is recorded
# (T028) before the popup opens, because once it is open an implicit
# "current client" can resolve to a different client than the one that
# pressed the key, if more than one is attached (research.md R7). fzf's own
# exit status distinguishes a confirmed selection from every other way it
# can exit (Escape, Ctrl-C, Ctrl-G, or a filter that matches nothing), and
# only a confirmed selection with non-empty output changes anything (T031,
# FR-011). On a confirmed selection, the chosen row's first field — the
# pane reference — is both the identity fzf tracked across reloads and the
# switch target (T029): the pane's existence is confirmed and its current
# session and window looked up in one call, which doubles as the check for
# a pane that vanished since the last refresh (T030, FR-012) — reported in
# one line, with the client left exactly where it was. Only then does the
# defensive three-step sequence run: switch the session, select the
# window, select the pane — preferred over one combined target because the
# combined form's cross-session behaviour is cheaper to make robust than to
# verify (R7).
#
# User Story 4 (T035) adds the preview window: scripts/preview.sh run
# against the row under the cursor. fzf resolves {1} against the raw
# tab-delimited line, independent of --with-nth (confirmed in fzf's own
# manual: --with-nth governs display only, and a field index expression
# such as {1} still addresses the underlying delimited field) — so the
# preview always sees the pane reference in field 1, the same identity
# column --track/--id-nth pin the cursor to, never the display text the
# user actually sees. Preview and the once-a-second reload both act on the
# same tracked identity, so a reload mid-preview does not desynchronise
# which pane is shown from which row is selected. Per FR-010 and the
# project owner's own words — a preview shown "if I want one" — the panel
# starts hidden (`--preview-window hidden`) and is revealed on request,
# dismissing it returns to the list at full width with the same row still
# selected, exactly as --track/--id-nth already keeps it through every
# other reload. `f2` is the toggle: a function key, sent by terminals as
# its own distinct escape sequence rather than a control byte, so it
# arrives the same way in every terminal tested, never collides with a
# character someone might type to filter the list, and is not one of
# fzf's own default in-finder bindings (ctrl-j/k, ctrl-p/n, ctrl-a/e,
# tab/shift-tab, enter, ctrl-c/g, esc). ctrl-/ is also bound to the same
# toggle-preview action, fzf's own documented pattern for this action —
# harmless to keep alongside f2 for a terminal that does deliver it
# distinguishably, but it is many terminals that do not (some send the
# same byte as ctrl-_, some send nothing at all), which is why it is not
# relied on alone.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# shellcheck source=./lib.sh
source "$script_dir/lib.sh"

if ! command -v fzf >/dev/null 2>&1; then
    echo "tmuxai: fzf is required but was not found on PATH"
    exit 1
fi

if ! tmux list-sessions >/dev/null 2>&1; then
    echo "tmuxai: no tmux server is reachable"
    exit 1
fi

# T028 (research.md R7): record the invoking client now, while it is
# unambiguous — before the popup opens and before anything else runs. This
# is what later lets the switch target the client that actually pressed
# the key, rather than whatever tmux would resolve as "current" once the
# popup is on screen and, potentially, more than one client is attached.
invoking_client=$(tmux display-message -p '#{client_name}')

# T047 (Edge Cases: "What happens when the terminal is too small for the
# popup to be drawn?"; FR-017): the percentage clamp below only ever
# shrinks the popup relative to the client's own size, so it cannot stop a
# tiny client from getting a tiny, unreadable popup — 90% of a twelve-row
# terminal is still a twelve-row terminal, near enough. That needs an
# absolute floor on the client's real dimensions, checked here, before
# anything is drawn, alongside the other preconditions.
#
# 80x15 is chosen from what is actually displayed: the list columns after
# the header are agent, session, window, pane, title, and path
# (list-agents.sh/render_row) — six tab-delimited fields that, once a
# session name, a title, and a path are in the mix, need meaningfully more
# than a few dozen columns before fzf's own truncation makes entries
# indistinguishable from one another; 80 columns is the long-standing
# baseline width a terminal is assumed to offer. 15 rows covers fzf's own
# chrome (a top and bottom border plus the query line) and still leaves
# room to see most of a realistic inventory (SC-003's "at least 5 agents")
# without scrolling on every keystroke.
#
# Queried against the invoking client specifically, for the same reason
# invoking_client is captured above rather than read again later (R7): an
# unqualified #{client_width}/#{client_height} would resolve against
# whatever tmux calls "current" once more than one client is attached,
# which is not necessarily the client that pressed the key. If tmux cannot
# answer for that client — e.g. it has since detached — the query below
# degrades to an empty result rather than a raw error (2>/dev/null,
# matching the same pattern already used for the pane-gone check further
# down), and an empty or non-numeric answer is reported as the same kind
# of single readable line rather than being treated as "big enough".
_tmuxai_popup_min_width=80
_tmuxai_popup_min_height=15

client_dims=$(tmux display-message -p -t "$invoking_client" \
    $'#{client_width}\t#{client_height}' 2>/dev/null)
IFS=$'\t' read -r client_width client_height <<<"$client_dims"

case "$client_width" in '' | *[!0-9]*) client_width=0 ;; esac
case "$client_height" in '' | *[!0-9]*) client_height=0 ;; esac

if [ "$client_width" -lt "$_tmuxai_popup_min_width" ] \
    || [ "$client_height" -lt "$_tmuxai_popup_min_height" ]
then
    echo "tmuxai: terminal is too small for the popup" \
        "(need at least ${_tmuxai_popup_min_width}x${_tmuxai_popup_min_height})"
    exit 1
fi

# Popup size (contracts/interfaces.md section 8): a proportion of the
# terminal, clamped here rather than trusted to tmux or fzf, because
# tmux's documented behaviour when a requested popup exceeds the terminal
# could not be confirmed (research.md R4).
_tmuxai_popup_width_pct=90
_tmuxai_popup_height_pct=90
_tmuxai_popup_min_pct=20
_tmuxai_popup_max_pct=95

_tmuxai_clamp_pct() {
    local value="$1"

    if [ "$value" -lt "$_tmuxai_popup_min_pct" ]; then
        value="$_tmuxai_popup_min_pct"
    elif [ "$value" -gt "$_tmuxai_popup_max_pct" ]; then
        value="$_tmuxai_popup_max_pct"
    fi
    printf '%s' "$value"
}

popup_width=$(_tmuxai_clamp_pct "$_tmuxai_popup_width_pct")
popup_height=$(_tmuxai_clamp_pct "$_tmuxai_popup_height_pct")

# $script_dir is interpolated below into two command strings that fzf
# itself later runs through a shell (the reload bind and the preview
# command) rather than exec'd directly, so it must be shell-quoted, not
# just embedded as plain text — an install path containing a space or a
# shell metacharacter would otherwise break both, and a metacharacter
# could cause unintended commands to run. shell_quote (lib.sh) renders it
# in portable single-quoted form, understood by any POSIX shell fzf might
# run this through, not only bash.
script_dir_q=$(shell_quote "$script_dir")

rows=$("$script_dir/list-agents.sh")
status=$?

if [ "$status" -ne 0 ]; then
    echo "tmuxai: could not gather the agent inventory"
    exit 1
fi

# Empty output from the lister is its valid, contractual result (section 2)
# and must not be rendered as an empty box (T018, FR-006). The lister must
# not say this itself, so it is said here instead.
if [ -z "$rows" ]; then
    echo "tmuxai: no agents are running"
    exit 0
fi

# The reload-sync command's stderr is discarded here (only here — the
# one-off `rows=$(...)` call above still surfaces it normally): if the
# cache file can't be written, list-agents.sh reports that as one readable
# line on stderr (write_cache, FR-017), but this bind runs it once a
# second and fzf never captures a reload command's stderr, so an
# unwritable cache would otherwise repaint that same line into the popup's
# own display on every tick. Discarding it here is plain redirection, adds
# no state and no new mechanism, and does not weaken FR-017 itself — that
# requirement governs the line's format (never a trace/dump), not how many
# times a recurring background reload repaints it.
selection=$(printf '%s\n' "$rows" | fzf \
    --tmux "${popup_width}%,${popup_height}%" \
    --delimiter '\t' \
    --with-nth 2.. \
    --track \
    --id-nth 1 \
    --bind "every(1):reload-sync:${script_dir_q}/list-agents.sh 2>/dev/null" \
    --preview "${script_dir_q}/preview.sh {1}" \
    --preview-window hidden \
    --bind 'f2:toggle-preview' \
    --bind 'ctrl-/:toggle-preview')
fzf_status=$?

# T031 (FR-011): fzf's exit status marks a confirmed selection (0, with
# output) apart from every other way the popup can end — Escape or Ctrl-G
# (130), Ctrl-C (130), or a typed filter matching nothing (1). None of
# those is a failure; each is a dismissal, and a dismissal must change
# nothing at all. A careless non-zero check here would turn an ordinary
# Escape into an error message, which is exactly what this guards against.
if [ "$fzf_status" -ne 0 ] || [ -z "$selection" ]; then
    exit 0
fi

# T029 (research.md R7): the chosen row's first field is the pane
# reference — the identity fzf tracked across reloads (T026) and the
# switch target. Looking it up now, in one call, both confirms the pane
# still exists and reads the session and window it currently lives in;
# tmux's own view of "current" may have moved the pane since the last
# refresh tick, so its window is read fresh here rather than trusted from
# the (possibly one second stale) selected row.
pane_ref=$(printf '%s' "$selection" | cut -f1)

# T030 (FR-012): the list refreshes once a second, so acting on a row
# whose pane died a moment ago is an ordinary occurrence, not an edge
# case. Measured live: tmux display-message does not fail and prints
# nothing to stderr for a target that no longer exists — it exits zero
# with every requested format field expanded empty — so exit status
# cannot be the signal here. A live pane's session name is never empty,
# so an empty session field is what "gone" actually looks like, and that
# is reported in one readable line with the client left exactly where it
# already was; the switch below is never attempted.
target=$(tmux display-message -p -t "$pane_ref" \
    $'#{session_name}\t#{window_index}' 2>/dev/null)
IFS=$'\t' read -r target_session target_window <<<"$target"

if [ -z "$target_session" ]; then
    echo "tmuxai: that pane is gone"
    exit 0
fi

# T029: the defensive sequence from R7 — switch the session, then select
# the window, then select the pane — rather than one combined target,
# because the combined form's behaviour across sessions is cheaper to
# make robust than to verify. Each command's own error output is
# discarded in favour of the one readable line below (FR-017); a failure
# here past the existence check above is not expected in ordinary use.
if tmux switch-client -c "$invoking_client" -t "$target_session" 2>/dev/null \
    && tmux select-window -t "${target_session}:${target_window}" 2>/dev/null \
    && tmux select-pane -t "$pane_ref" 2>/dev/null
then
    exit 0
fi

echo "tmuxai: could not switch to that pane"
exit 1
