#!/usr/bin/env bash
# scripts/preview.sh — the preview (T033-T034, tasks.md; contracts/
# interfaces.md section 3; research.md R6).
#
# Takes one pane reference as $1 and writes that pane's recent output to
# standard output, bounded to a fixed number of scrollback lines with
# colour preserved. Wired into scripts/popup.sh's fzf invocation (T035) as
# the command run for the row under the cursor.
#
# `tmux capture-pane -p -e -t "$pane_ref" -S "-$_tmuxai_preview_lines"` is a
# pure read (R6, confirmed at the level of tmux's own source): it sends no
# input, does not move the pane's own scroll position, and does not affect
# the running program. -p prints to stdout instead of a paste buffer; -e
# preserves the SGR colour and attribute escape sequences the contract asks
# for; -S bounds how far back capture reaches so this stays a request for a
# fixed slice of scrollback rather than the whole history, keeping the
# preview instant on every reload (SC-006) instead of pulling more than a
# preview window could ever show.
#
# T034, the degenerate cases: measured directly against this tmux version
# rather than assumed. A pane that no longer exists is not the same
# question `tmux display-message` answers for T030 in scripts/popup.sh —
# that command exits zero with every field expanded empty for a missing
# target on this tmux version, so its exit status alone cannot signal
# "gone". `tmux capture-pane` was checked separately and behaves
# differently: against a pane id that does not exist, it exits non-zero and
# prints nothing to standard output (only "can't find pane: ..." to
# standard error, discarded below in favour of the one readable line the
# constitution requires). That measured difference is why capture-pane's
# own exit status is trusted here as the vanished-pane signal, with no
# separate existence probe. A pane that exists but has produced no output
# at all — confirmed live against a freshly created, untouched pane — is
# the other case: capture-pane succeeds with a genuinely empty result, so
# an empty string on success is treated as "nothing yet" rather than
# folded into the same message as "gone".
set -u

pane_ref="${1:-}"

# A few hundred lines of scrollback, per R6 — enough for a useful peek,
# far short of pulling a pane's whole history on every reload.
_tmuxai_preview_lines=200

if [ -z "$pane_ref" ]; then
    echo "tmuxai: no pane selected"
    exit 0
fi

if ! content=$(tmux capture-pane -p -e -t "$pane_ref" \
    -S "-$_tmuxai_preview_lines" 2>/dev/null); then
    echo "tmuxai: that pane is gone"
    exit 0
fi

if [ -z "$content" ]; then
    echo "tmuxai: that pane has produced no output yet"
    exit 0
fi

printf '%s\n' "$content"
