#!/usr/bin/env bash
# tests/cases/list-column-width.sh — coverage for `list_column_width`
# (scripts/lib.sh), added for the width-arithmetic regression fix
# (code review, 2026-09-23): the every(1) reload used to pass fzf's own
# $FZF_COLUMNS straight through as the list column's width. fzf's own
# manual states $FZF_COLUMNS reports "the number of columns fzf takes up
# excluding padding and margin" — the WHOLE finder, preview window
# included — not the list column alone, and MEASURED to stay unchanged
# when the preview is toggled off. Left uncorrected, this plugin's own
# eliding (elide_end) never triggered on a reload, and fzf's own display
# hard-truncated an overlong row with no shortening marker of this
# plugin's own. list_column_width is the pure arithmetic behind the fix,
# pulled out here so tests/run.sh can exercise it directly (this function's
# only caller, scripts/list-agents.sh, is exercised through fzf's own
# environment at run time and cannot be reached here, per research.md R10).
#
# The two overhead constants (WITH_PREVIEW / NO_PREVIEW) this function uses
# were MEASURED against a running, borderless fzf instance (scripts/
# popup.sh's own --border was removed in the same change set — see that
# script's own border-removal comment) at the exact --preview-window/
# --margin/--padding values scripts/popup.sh's real invocation uses:
# candidate WIDTH values were fed to list-agents.sh in a throwaway isolated
# tmux server (never the owner's live session) and the boundary at which
# fzf's own hard truncation first replaced this plugin's own elide_end
# ellipsis was located directly. The fixture values below (194 total
# columns, 151 preview columns) are the exact figures read back from that
# measurement, not invented round numbers, so the expected widths (36 with
# the preview visible, 191 with it hidden) are what was actually observed,
# not merely what the arithmetic predicts.
#
# Reads no file and never invokes tmux or fzf, per research.md R10.

expected() {
    printf 'with_preview_measured\t%s\n' 36
    printf 'no_preview_measured\t%s\n' 191

    printf 'preview_columns_empty\t%s\n' 191
    printf 'preview_columns_non_numeric\t%s\n' 191
    printf 'preview_columns_zero\t%s\n' 191
    printf 'preview_columns_negative\t%s\n' 191

    printf 'fzf_columns_empty\t%s\n' ''
    printf 'fzf_columns_non_numeric\t%s\n' ''
    printf 'fzf_columns_zero\t%s\n' ''
    printf 'fzf_columns_negative\t%s\n' ''

    printf 'floored_at_zero\t%s\n' 0
}

actual() {
    # MEASURED fixture (see this file's own header): a 196-column pane,
    # margin=1/padding=0, --preview-window right,80%, no --border. fzf's
    # own reported $FZF_COLUMNS was 194 throughout; $FZF_PREVIEW_COLUMNS
    # was 151 with the preview visible, empty with it toggled off.
    printf 'with_preview_measured\t%s\n' "$(list_column_width 194 151)"
    printf 'no_preview_measured\t%s\n' "$(list_column_width 194 '')"

    # Every shape FZF_PREVIEW_COLUMNS can take when the preview is not
    # currently contributing a real column count must resolve exactly like
    # "preview hidden" (empty) does above, never like an error.
    printf 'preview_columns_empty\t%s\n' "$(list_column_width 194 '')"
    printf 'preview_columns_non_numeric\t%s\n' "$(list_column_width 194 'abc')"
    printf 'preview_columns_zero\t%s\n' "$(list_column_width 194 0)"
    printf 'preview_columns_negative\t%s\n' "$(list_column_width 194 -5)"

    # FZF_COLUMNS itself absent, non-numeric or not a positive integer
    # degrades to the empty string, the same tolerant-input convention
    # render_display's own WIDTH argument already established — the
    # caller (scripts/list-agents.sh) falls through to render_display's
    # own built-in default rather than this function guessing one.
    printf 'fzf_columns_empty\t%s\n' "$(list_column_width '' 151)"
    printf 'fzf_columns_non_numeric\t%s\n' "$(list_column_width 'abc' 151)"
    printf 'fzf_columns_zero\t%s\n' "$(list_column_width 0 151)"
    printf 'fzf_columns_negative\t%s\n' "$(list_column_width -5 151)"

    # A preview column count within the overhead's own margin of the total
    # (here, equal to it) would go negative through plain subtraction;
    # floored at 0 rather than ever going negative.
    printf 'floored_at_zero\t%s\n' "$(list_column_width 10 10)"
}
