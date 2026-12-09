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
# switch target (T029): the pane's existence is confirmed with one call,
# which doubles as the check for a pane that vanished since the last
# refresh (T030, FR-012) — reported in one line, with the client left
# exactly where it was. Only then does the switch itself run.
#
# ONE-HOP SWITCH (security review, 2026-09-23, supersedes T029's original
# "defensive three-step sequence" — switch the session, select the window,
# select the pane, built from the selected row's session name and window
# index): tmux's own switch-client accepts a PANE target for -t, "a target
# that contains ':', '.' or '%'" (tmux's own manual), and resolves session,
# window and pane in that one call. REPRODUCED (security review,
# 2026-09-23): the three-step form's own middle step reconstructed a target
# by concatenating the selected row's session name and window index as
# "${target_session}:${target_window}" — tmux rejects a control byte in a
# session name, but not a literal colon, so a session named to contain one
# made that concatenation parse as a different session-and-window pair than
# the one actually selected; switch-client (step one) had already moved the
# client to that wrong session before select-window (step two) failed
# against it and the script reported "could not switch" — which is not what
# happened: the client was already moved, directly contradicting this
# file's own "the client left exactly where it was" contract above. Using
# the pane reference itself as the one-hop target sidesteps the whole class
# of bug, since a pane reference (tmux's own "%N" form) has no delimiter a
# free-text session name could ever inject. The invoking-client targeting
# this design existed to preserve (T028/R7 above: switch-client's own -c
# flag, so the switch always lands on the client that actually pressed the
# key rather than whatever tmux resolves as "current" once the popup is
# open) is unaffected — -c and -t are independent flags, and the one-hop
# form still passes both.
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
# which pane is shown from which row is selected. Per FR-005
# (specs/002-popup-visual-redesign/spec.md), which supersedes 001's FR-010
# (a preview shown "if I want one"), the panel is visible the instant the
# popup opens rather than starting hidden; the toggle bind below is
# unchanged and still gives the list full width on request, returning to
# the list at full width with the same row still selected, exactly as
# --track/--id-nth already keeps it through every other reload. `f2` is
# the toggle: a function key, sent by terminals as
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
# 80x15 is chosen from what is actually displayed, now that FR-003 narrows
# the list to two fields and FR-001 fixes the split around it (research.md
# R9 — this is a documentation fix, not a behavioural change; the floor
# itself is unchanged): the list carries only a status glyph, a
# (possibly elided) project name and a git branch (render_display, contracts/interfaces.md
# section 3), needing meaningfully less width than the old five-column row
# did, and the region to its right holds the information area's own short,
# single-line fields (name; session/window/pane; path; title; state and
# duration; git branch and dirty status; pid and command) above the
# preview body. 80 columns is the long-standing baseline width a terminal
# is assumed to offer, comfortably enough for both regions at the fixed
# 25/75 split. 15 rows covers the popup's own chrome (a top and bottom
# border — tmux's own native border since the explicit --border below was
# dropped, drawn around the popup exactly where fzf's own border used to
# be — plus the query line) and still leaves room to see most of a realistic
# inventory (SC-003's "at least 5 agents") without scrolling on every
# keystroke.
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

# Joined with 0x1F (Unit Separator), not a literal tab, so the split below
# is a strict field split rather than bash `read`'s "IFS whitespace"
# collapsing behaviour (scripts/lib.sh's own "_tmuxai_split_tab_line"
# comment covers this in full) — both fields are tmux's own numeric report
# and so in practice can never actually be empty, but the same discipline
# applies here as everywhere else in this codebase that splits a tmux
# multi-field answer, rather than assuming this one call site is the
# exception.
client_dims=$(tmux display-message -p -t "$invoking_client" \
    $'#{client_width}\x1f#{client_height}' 2>/dev/null)
IFS=$'\x1f' read -r client_width client_height <<<"$client_dims"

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

# Owner's own personal fzf preferences. These values are COPIED into this
# script from the owner's own FZF_DEFAULT_OPTS, transcribed once at
# authoring time — not read from it at run time, and nothing in this script
# ever reads that environment variable: tmux does not carry it into the
# environment it hands to a command it spawns itself (confirmed absent from
# both `tmux show-environment -g` and the tmux server process's own
# environment), so FZF_DEFAULT_OPTS cannot reach fzf here even if this
# script left it alone, which is exactly why these values are instead
# hard-coded below and passed explicitly on the invocation further down.
# Applied in full except --height, at the owner's own explicit direction.
# Margin and padding are named here, not only inlined into the fzf
# invocation further down, because the pre-fzf seed width estimate
# immediately below also needs them (see that block's own comment).
_tmuxai_owner_fzf_margin=1
_tmuxai_owner_fzf_padding=0

# T015 (specs/002-popup-visual-redesign/tasks.md; research.md R4): the very
# first frame is printed to fzf's standard input before fzf itself has
# started, so $FZF_COLUMNS/$FZF_PREVIEW_COLUMNS (T016 below; scripts/
# list-agents.sh's own list_column_width, scripts/lib.sh) do not exist yet
# for this one call. Approximate both instead, from the same client
# dimensions already queried above for the 80x15 floor check, and hand the
# pair to list_column_width (scripts/lib.sh) exactly as the every(1) reload
# (T016) does with the real values — rather than recomputing the list
# column's width here by a second, independent formula.
#
# DUPLICATED FORMULA REMOVED (code review, 2026-09-24): this call used to
# compute the list column's width itself, as 20% of the popup minus a small
# constant of its own. MEASURED, in a throwaway isolated tmux server (never
# the owner's live session, never attached to it): that duplicate formula's
# floored 20%-of-popup division and list_column_width's own
# subtraction-based arithmetic (scripts/lib.sh) diverge by exactly one
# column whenever the popup's column count is a multiple of five — one
# route rounds down where the other effectively rounds up — so a session
# name sitting right at the truncation boundary was padded one column too
# wide on this first frame only, until the first once-a-second reload
# corrected it. The two routes agreed at the two widths (220, 300) this
# call's overhead constant happened to be calibrated against, which is why
# the drift went unnoticed. Calling list_column_width itself from both call
# sites removes the second formula rather than re-tuning its constant, so
# the two cannot drift apart again.
#
# MEASURED (owner's personal fzf config, above): each unit of --margin costs
# 2 columns off fzf's own drawable area, one from each side, and each unit
# of --padding costs 2 more on top of that — confirmed by reading fzf's own
# reported column count back out of a running instance under several
# margin/padding combinations. $FZF_COLUMNS (T016 below) already nets both
# out on its own, so the every(1) reload needs no adjustment for them. This
# one-off pre-fzf estimate is not so lucky: it runs before fzf has parsed
# any option at all, so it has no way to know about a margin or padding
# about to be applied unless told here, explicitly, in the same units fzf
# itself uses. Left uncorrected, the very first frame would be sized
# against a width wider than what margin/padding actually leave to draw
# into, until the first once-a-second reload corrects it a moment later.
#
# PREDICTING $FZF_PREVIEW_COLUMNS (code review, 2026-09-24): list_column_width
# also needs a preview-column count standing in for the real
# $FZF_PREVIEW_COLUMNS, which likewise does not exist yet at this point.
# MEASURED directly, in the same throwaway isolated tmux server referenced
# above, at the exact --preview-window/--margin/--padding values the fzf
# invocation below requests (no --border; see that removal's own comment),
# on fzf 0.74.2 (margin 1, padding 0, preview right at 75%), at every popup
# width from 77 through 300 columns (224 widths): $FZF_PREVIEW_COLUMNS
# equals floor($FZF_COLUMNS*75/100) - 4 in every case — the preview
# window's own default rounded-corner border plus its interior padding;
# the overhead of 4 does not depend on the percentage. No exception at any
# width, including every multiple of 5 where the formula this replaces
# disagreed with list_column_width's own truth.
# $FZF_COLUMNS itself needs no separate prediction here: it is exactly
# _tmuxai_initial_popup_cols below, by construction — the same
# margin/padding/border-corrected quantity list_column_width's first
# argument already receives at the every(1) reload.
_tmuxai_predicted_preview_cols_pct=75
_tmuxai_predicted_preview_cols_overhead=4

# MEASURED (throwaway isolated tmux server, a real `fzf --tmux` popup, not
# a plain pane): tmux's own display-popup allocates the floating pane's own
# pty at the REQUESTED size minus a fixed 2 columns and 2 rows for its own
# border — confirmed directly, at two different client widths (220 and
# 300, both at this same popup_width_pct/popup_height_pct), that the
# delivered pane always came back exactly 2 narrower and 2 shorter than
# requested. This reduction happens at the tmux layer, allocating the pty,
# strictly before fzf itself ever runs or decides anything about a border
# of its own — so it applies REGARDLESS of whether --border is passed to
# fzf below (both were measured to deliver the identical size), and is a
# separate deduction from the margin/padding subtraction that follows,
# which is fzf's own internal accounting of the pty it was already handed.
# Without this term, _tmuxai_initial_popup_cols below overshoots the real
# FZF_COLUMNS fzf goes on to report by exactly this amount — MEASURED
# directly: omitting it here reproduced fzf's own hard truncation on the
# very first frame, before the every(1) reload ever gets a chance to
# correct anything, for a session name that should have shown this
# plugin's own shortening marker from the start.
_tmuxai_tmux_popup_border_overhead=2

_tmuxai_initial_popup_cols=$((client_width * popup_width / 100 \
    - _tmuxai_tmux_popup_border_overhead \
    - 2 * _tmuxai_owner_fzf_margin - 2 * _tmuxai_owner_fzf_padding))

_tmuxai_predicted_preview_cols=$((_tmuxai_initial_popup_cols \
    * _tmuxai_predicted_preview_cols_pct / 100 \
    - _tmuxai_predicted_preview_cols_overhead))

_tmuxai_initial_list_width=$(list_column_width \
    "$_tmuxai_initial_popup_cols" "$_tmuxai_predicted_preview_cols")

rows=$("$script_dir/list-agents.sh" "$_tmuxai_initial_list_width")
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
# T007 (specs/002-popup-visual-redesign/tasks.md): the row the lister now
# emits is exactly two tab-separated fields, pane_ref then a fully
# pre-rendered display string (research.md R1) — --with-nth 2 shows only
# the second one. --with-nth governs display only (confirmed in fzf's own
# manual, already relied on in 001): --track, --id-nth 1 below, the
# preview command's {1} further down, and the confirmed-selection `cut -f1`
# after fzf returns all still address the underlying field 1 (pane_ref)
# exactly as before this change, unaffected by what --with-nth shows.
#
# T012: --ansi is required for fzf to interpret the SGR codes render_display
# now embeds around each row's status glyph, rather than showing them as
# literal escape bytes (research.md R1, R9).
#
# OWNER'S PERSONAL FZF CONFIGURATION: applied below in full, except
# --height (owner's own explicit instruction). These are the same values
# transcribed from the owner's own FZF_DEFAULT_OPTS at authoring time (see
# "Owner's own personal fzf preferences" above), hard-coded here rather
# than read from that environment variable at run time — see
# _tmuxai_owner_fzf_margin's own comment above for why tmux does not hand
# it to fzf on its own.
#
# Colour roles (--color=, T037 originally, revised here): fzf resolves a
# role named more than once on the same command line with the last one
# winning, so this plugin's own rule is to never name a role twice in the
# first place — each role below is written exactly once, by whichever side
# (this plugin or the owner's theme) is the one that should determine it,
# so there is nothing left for run-time ordering to resolve for colour:
#   - fg+, hl+, bg+ and header ARE named by the owner's own theme, so only
#     the owner's value is written for each of those roles now; this
#     plugin's own prior value for each is gone, not merely overridden.
#     bg+ used to be a hard-coded, deliberately loud `blue` fill behind
#     --highlight-line's selection bar (T038) — exactly what the owner
#     asked to have replaced with their own, quieter theme colour. fg+/hl+
#     used to be pinned to -1 (terminal default) specifically so neither
#     could overwrite the embedded per-row status glyph colour
#     (status_render, scripts/lib.sh) on the current/matched line
#     (research.md R2); per the owner's own direction that a role their
#     theme names wins outright, their colours apply there instead now.
#     MEASURED against a real popup (throwaway tmux server, not the
#     owner's live session): the glyph keeps its own distinct colour on the
#     current row regardless, because it is wrapped in its own SGR codes
#     ending in an explicit reset (status_render's own contract) — fg+
#     only ever colours the plain text after that reset, so the two do not
#     collide in practice.
#   - gutter and border are NOT named by the owner's theme, and this plugin
#     still genuinely needs both for correctness, not taste: left unset,
#     fzf falls back to its own built-in "dark"/"base16" scheme
#     (research.md R2) — fixed 256-colour or base16 index values that never
#     track the terminal's theme (FR-003) — for the gutter strip every row
#     draws and the border fzf still draws. STILL TRUE (code review,
#     2026-09-23) after this popup's own explicit --border was removed
#     (see that removal's own comment, below): --preview-window draws its
#     own border by default (border-rounded, fzf's own manual) regardless
#     of whether --border is ever given for the finder as a whole, so the
#     border colour role governs that border now, not the removed one.
#     Both stay at -1 (terminal default), this plugin's own original
#     choice, unchanged.
#   - footer is dropped rather than kept at -1: nothing in this popup's own
#     fzf invocation ever sets --footer text, so the footer role is never
#     actually drawn on screen either way — a colour for a role this popup
#     never renders was pruned as dead weight, not carried forward out of
#     habit.
#   - fg, hl, info, prompt, spinner, pointer and marker are roles this
#     plugin never styled at all before now; the owner's theme names every
#     one of them, so every one is added, verbatim.
#
# Info display (--info=, two occurrences, deliberately): the owner's own
# config sets --info twice, to two different values (inline, then hidden)
# — kept here exactly as they have it, in that same order, rather than
# collapsed to whichever one "wins," because that is what their own config
# already does and this plugin is not second-guessing it. The later one
# (hidden) is what actually governs by fzf's own last-one-wins rule, so the
# visible effect is that fzf's match counter is not shown — confirmed
# intentional, not a regression, by the owner.
#
# Margin/padding (--margin=/--padding=): the owner's own outer margin and
# (zero) inner padding, applied verbatim via the named variables above so
# the pre-fzf width estimate (T015, above) and the flags actually handed to
# fzf can never drift apart.
#
# Prompt (--prompt): the owner's own decorative glyph, plus the two literal
# trailing spaces already in their own config. MEASURED (throwaway tmux
# server, cursor position after printing only the glyph): this codepoint
# renders as exactly ONE terminal cell under the installed tmux, not two,
# despite Unicode itself classifying it as East-Asian-Width "Ambiguous."
# This plugin's own width arithmetic (cell_width, scripts/lib.sh; the
# pre-fzf seed estimate above) never measures the prompt string at all — it
# sizes only the list column's rendered text — so this measurement changes
# nothing in that arithmetic; it is recorded here because it was checked,
# not assumed, per the review this feature went through.
#
# Key bindings (--bind=tab:..., --bind=btab:..., --bind=ctrl-g:...): part
# of the owner's own personal fzf configuration, transcribed verbatim (see
# "Owner's own personal fzf preferences" above) so this popup behaves
# exactly like the finder the owner already uses everywhere else. That is
# also why tab is bound to `up` and shift-tab to `down` here: fzf's own
# defaults for these two keys are toggle+down (tab) and toggle+up (btab) —
# meaningless in this popup anyway since it never enables --multi — so the
# owner's own remap intentionally points each key in the OPPOSITE direction
# from fzf's own default. This is a deliberate choice carried over from the
# owner's own config, not a transposed pair, and must NOT be "corrected" to
# match fzf's defaults — doing so would break the exact muscle memory this
# transcription exists to preserve. ctrl-g is NOT harmless the same way:
# fzf's own default binds ctrl-g to `abort`
# (confirmed in fzf's own manual, ACTION table) — the exact key this
# script's own T031 comment further down already documents as one of the
# ways the popup can be dismissed (exit 130, "must change nothing"). The
# owner's ctrl-g:first REPLACES that default, so ctrl-g no longer dismisses
# the popup at all once this is applied — it moves the cursor to the first
# row instead, and dismissal still works via Escape, Ctrl-C or Ctrl-Q
# (fzf's other three default abort keys, all still unbound here and so
# still active). This is a genuine, checked conflict, not a hypothetical
# one — applied anyway per the owner's own explicit "every one of their key
# bindings" direction, and called out here, in the report this change
# shipped with, and in T031's own comment below, rather than silently
# reworked around.
#
# T014/T016 (specs/002-popup-visual-redesign/tasks.md; contracts/
# interfaces.md section 4): --preview-window hidden is gone, so the preview
# is visible from the moment the popup opens (FR-005) rather than on
# request — the toggle bind further down is unchanged and still gives the
# list full width on request.
#
# REGRESSION (code review, 2026-09-23) AND ITS FIX: the every(1) reload
# used to pass $FZF_COLUMNS straight through as list-agents.sh's width
# argument. The comment this replaces claimed $FZF_COLUMNS reports "the
# list section's real column count net of whatever width the always-visible
# preview is currently taking," and that this was what let the row layout
# "adapt automatically whenever the preview is toggled." BOTH CLAIMS ARE
# FALSE, confirmed against fzf's own manual and MEASURED directly in a
# throwaway isolated tmux server (never the owner's live session): fzf's
# manual states plainly that $FZF_COLUMNS reports "the number of columns
# fzf takes up excluding padding and margin" — the WHOLE finder, preview
# window included, not the list section alone — and a direct reload-bind
# measurement confirmed its value does not change at all when the preview
# is toggled off with f2. Left uncorrected, the row handed to fzf was
# always padded to a width wider than the list column actually has: this
# plugin's own eliding (elide_end, scripts/lib.sh) never triggered, because
# it was never given a narrow enough WIDTH to elide against, and fzf's own
# display then hard-truncated the overlong row with no shortening marker of
# this plugin's own — defeating FR-012/FR-013's shortening indicator a
# moment after the popup opened, on every reload after the first (the
# pre-fzf seed call above, T015, was unaffected — it never used
# $FZF_COLUMNS at all).
#
# Fixed by no longer computing WIDTH in this bind string at all: fzf also
# exports $FZF_PREVIEW_COLUMNS to every child process it spawns, including
# a reload command (fzf's manual, "ENVIRONMENT VARIABLES EXPORTED TO CHILD
# PROCESSES" — not scoped to the preview command alone), reporting the
# preview window's own column count when visible and empty when the
# preview is hidden — MEASURED, this is exactly how it behaves across an
# f2 toggle. scripts/list-agents.sh, when called with no width argument at
# all (as the reload bind below now does), resolves the real list-column
# width itself from $FZF_COLUMNS and $FZF_PREVIEW_COLUMNS via
# list_column_width (scripts/lib.sh) — see that function's own comment for
# the corrected arithmetic and the MEASURED overhead constants it uses.
# This is what actually lets the row layout adapt whenever the preview is
# toggled, with nothing in this plugin needing to track the toggle's state
# — the property the replaced comment claimed for the wrong mechanism.
#
# T038: --highlight-line makes the selected row's highlight span its full
# width rather than only its text (FR-007) — confirmed in fzf's own
# --help text to do exactly this, with no caveat attached (research.md
# R7).
#
# T004 (research.md R9): --preview-window right,75% replaces fzf's own
# default (right,50%) that 002's own research.md R4 deliberately relied on
# when nothing fixed a ratio — FR-001 now fixes one ("roughly 25%" for the
# list, "roughly 75%" for the region beside it), so the condition that
# justified the default no longer holds. Widened by ten points from the
# original 30/70 split at the owner's later, explicit request (research.md
# R12) — the list itself carries only two short fields (FR-003), so it was
# judged to still have room to give up; later narrowed 80% to 75% at the
# owner's request (list column 20% to 25%). This is the only
# region-proportion flag this feature adds; no bind accompanies it, and no
# configuration surface is introduced for the ratio (Principle I).
#
# BORDER REMOVAL (UI defect fix, owner-reported, 2026-09-23): --border used
# to be requested explicitly here. fzf's own manual, in its documentation
# for --tmux (--popup): on tmux 3.7 and above, a floating pane is
# non-modal — the pane can be clicked away from, resized, moved with the
# mouse — and "the native border of the pane is the handle for moving and
# resizing it, so it is used by default." fzf draws its OWN border instead,
# in a MODAL popup, "when a border style is explicitly specified with
# --border, so that it is the only border shown" — exactly what this
# invocation used to do. Two borders were briefly painted in sequence on
# every open: tmux's own native border first, immediately replaced by fzf's
# own drawn border once fzf finished starting — the flash the owner
# reported. Dropping --border lets tmux's native border stand from the
# first frame, with nothing drawn over it. Two accepted, explicit
# consequences: the popup is non-modal now (mouse move/resize become
# possible, which was never this popup's own feature to begin with, so this
# is a side effect of the fix rather than a goal of it), and the border no
# longer takes its colour from the owner's own fzf theme (tmux's native
# border is tmux's own to colour, not fzf's --color=border role — see that
# role's own comment above for why it is still needed regardless, for the
# preview window's own separate border). The preview window still draws its
# own border by default (border-rounded, fzf's manual) — --border only ever
# governed the border around the finder as a whole, never the preview's
# own — so removing it does not touch the preview/list divider at all.
# T022 (research.md R13): per-popup state dir for the focus guard
# (scripts/focus-guard.sh), removed on every exit path.
TMUXAI_STATE_DIR=$(mktemp -d) || { echo "tmuxai: could not create a state directory"; exit 1; }
export TMUXAI_STATE_DIR
trap 'rm -rf "$TMUXAI_STATE_DIR"' EXIT
trap 'exit 1' HUP INT TERM

# Each movement key records the row it lands on: fzf expands {1} when the
# chained action runs, i.e. after the move (probed on fzf 0.74.2).
guard_q=$(shell_quote "$script_dir/focus-guard.sh")
_tmuxai_mark="+execute-silent(${guard_q} mark {1})"
reply_q=$(shell_quote "$script_dir/reply-mode.sh")

# Every close key goes through reply-mode.sh: if it cannot run, refuse to start rather
# than open a popup with no way out.
if [ "$(FZF_KEY=esc FZF_INPUT_STATE=enabled TMUXAI_STATE_DIR="$TMUXAI_STATE_DIR" "$script_dir/reply-mode.sh" key 2>/dev/null)" != abort ]; then
    echo "tmuxai: reply-mode.sh is not working; the popup was not opened"
    exit 1
fi

selection=$(printf '%s\n' "$rows" | fzf \
    --tmux "${popup_width}%,${popup_height}%" \
    --delimiter '\t' \
    --with-nth 2 \
    --ansi \
    --color=gutter:-1,border:-1,fg:#ebdbb2,hl:#fabd2f,fg+:#ebdbb2,bg+:#3c3836,hl+:#fabd2f,info:#83a598,prompt:#ea6962,spinner:#fabd2f,pointer:#83a598,marker:#fe8019,header:#665c54 \
    --highlight-line \
    --track \
    --id-nth 1 \
    --margin="$_tmuxai_owner_fzf_margin" \
    --padding="$_tmuxai_owner_fzf_padding" \
    --info=inline \
    --header $'M-r reply  M-a approve  M-q answer  M-x kill  M-? hide this' \
    --bind 'start:hide-header' \
    --bind 'alt-?:toggle-header' \
    "--bind=tab:up${_tmuxai_mark}" \
    "--bind=btab:down${_tmuxai_mark}" \
    "--bind=ctrl-g:first${_tmuxai_mark}" \
    "--bind=up:up${_tmuxai_mark}" \
    "--bind=down:down${_tmuxai_mark}" \
    "--bind=ctrl-j:down${_tmuxai_mark}" \
    "--bind=ctrl-n:down${_tmuxai_mark}" \
    "--bind=ctrl-k:up${_tmuxai_mark}" \
    "--bind=ctrl-p:up${_tmuxai_mark}" \
    "--bind=page-up:page-up${_tmuxai_mark}" \
    "--bind=page-down:page-down${_tmuxai_mark}" \
    --bind "focus:execute-silent(${guard_q} focus {1})" \
    --bind "alt-a:execute(${guard_q} check {1} && ${script_dir_q}/actions.sh approve {1} {3} $(shell_quote "$invoking_client"))" \
    --bind "alt-r:transform(${reply_q} start {1} {3} $(shell_quote "$invoking_client"))" \
    --bind "alt-q:execute(${guard_q} check {1} && ${script_dir_q}/actions.sh answer {1} {3} $(shell_quote "$invoking_client"))" \
    --bind "enter,esc,ctrl-c,ctrl-q,ctrl-d,double-click:transform(${reply_q} key $(shell_quote "$invoking_client"))" \
    --bind "alt-x:execute(${guard_q} check {1} && ${script_dir_q}/actions.sh kill {1} {3} $(shell_quote "$invoking_client"))" \
    --bind "every(1):reload-sync(${script_dir_q}/list-agents.sh 2>/dev/null)" \
    --preview-window right,75% \
    --preview "${script_dir_q}/preview.sh {1}" \
    --bind 'f2:toggle-preview' \
    --bind 'ctrl-/:toggle-preview' \
    --prompt '󰀘  ' \
    --info=hidden)
fzf_status=$?

# T031 (FR-011): fzf's exit status marks a confirmed selection (0, with
# output) apart from every other way the popup can end — Escape, Ctrl-C or
# Ctrl-Q (130), or a typed filter matching nothing (1). None of those is a
# failure; each is a dismissal, and a dismissal must change nothing at all.
# A careless non-zero check here would turn an ordinary Escape into an
# error message, which is exactly what this guards against.
#
# OWNER'S FZF CONFIGURATION (see the invocation above): Ctrl-G used to be a
# fourth way to reach this same exit-130 path — fzf's own default binds it
# to `abort` — but the owner's own --bind=ctrl-g:first rebinds it to move
# the cursor to the first row instead, so it no longer dismisses the popup
# at all. Recorded here rather than silently dropped from this comment,
# since this is the one place that used to document Ctrl-G as an exit path;
# Escape, Ctrl-C and Ctrl-Q still reach this branch outside reply mode (the
# reply-mode.sh transform prints `abort`, which exits 130 like the default).
if [ "$fzf_status" -ne 0 ] || [ -z "$selection" ]; then
    exit 0
fi

# T029 (research.md R7): the chosen row's first field is the pane
# reference — the identity fzf tracked across reloads (T026) and the
# switch target.
pane_ref=$(printf '%s' "$selection" | cut -f1)

# SECURITY FIX (security review, 2026-09-23): pane_ref, above, is used
# below as a tmux target with no validation of its own — fzf's own
# --with-nth means the confirmed selection's displayed text is never this
# field (T007's own comment further up), but the tracked identity fzf
# hands back on a confirmed selection is still, structurally, whatever
# text sat in field 1 of some row fzf last reloaded, not a value this
# script re-derives or re-checks itself. It was unreachable in practice —
# the only producer of field 1 was ever a real tmux pane_id, and the one
# caller that could once have placed something else there (a Spacer Row's
# `#spacer:<session>` marker) was removed along with its producer,
# group_rows (scripts/lib.sh's own `group_rows — REMOVED` comment) — but
# that removal is exactly why this position is now genuinely unguarded
# rather than merely redundant: nothing left upstream constrains this
# field's shape at all. Checked here, before pane_ref is used as a target
# anywhere below, the same way tmux itself shapes a pane identifier
# (`#{pane_id}`: a literal '%' followed by one or more digits) — degrading
# to the same "that pane is gone" message and exit code used a few lines
# down for a pane that vanished between refresh ticks, rather than
# introducing a new failure mode for what is, from the user's perspective,
# an equally unusable selection.
case "$pane_ref" in
    '%'*) _tmuxai_pane_ref_digits="${pane_ref#%}" ;;
    *) _tmuxai_pane_ref_digits='' ;;
esac
case "$_tmuxai_pane_ref_digits" in
    '' | *[!0-9]*)
        echo "tmuxai: that pane is gone"
        exit 0
        ;;
esac

# T030 (FR-012): the list refreshes once a second, so acting on a row
# whose pane died a moment ago is an ordinary occurrence, not an edge
# case. Measured live: tmux display-message does not fail and prints
# nothing to stderr for a target that no longer exists — it exits zero
# with every requested format field expanded empty — so exit status
# cannot be the signal here. A live pane's session name is never empty, so
# an empty session field is what "gone" actually looks like, and that is
# reported in one readable line with the client left exactly where it
# already was; the switch below is never attempted. Only session_name is
# read now (T029's original three-step form also needed window_index to
# reconstruct a target; the one-hop switch below needs neither, since
# pane_ref alone already resolves session, window and pane).
target_session=$(tmux display-message -p -t "$pane_ref" \
    '#{session_name}' 2>/dev/null)

if [ -z "$target_session" ]; then
    echo "tmuxai: that pane is gone"
    exit 0
fi

# T029 (ONE-HOP SWITCH, security review, 2026-09-23 — see this file's own
# top-of-file comment for the full rationale and the bug this replaces):
# switch-client's own -t accepts a pane target directly ("a target that
# contains ':', '.' or '%'", tmux's own manual), resolving session, window
# and pane in the one call, targeted at the invoking client (-c) exactly as
# the original three-step form was. Its own error output is discarded in
# favour of the one readable line below (FR-017); a failure here past the
# existence check above is not expected in ordinary use.
if tmux switch-client -c "$invoking_client" -t "$pane_ref" 2>/dev/null; then
    exit 0
fi

echo "tmuxai: could not switch to that pane"
exit 1
