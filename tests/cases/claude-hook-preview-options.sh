#!/usr/bin/env bash
# RED test: preview.sh ORs the Claude hook options into the previewed pane's
# state. Pending uses the lister's cached fingerprint (state.tsv field 2),
# not a fresh one. Static idle screen is done today.

_cpo_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
_cpo_screen="$_cpo_h/claude-idle-prompt.txt"
_cpo_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _cpo_row pin_matches_cached_fp waiting
    _cpo_row pin_not_matching_cached_fp done
    _cpo_row pin_matches_fresh_fp_only done
    _cpo_row bg_now working
    _cpo_row no_options done
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_cpo_h/claude-hook-reader-helpers.sh"
    local now old fp
    now=$(date +%s)
    old=$((now - 100))
    fp=$(_chr_fp "$_cpo_screen")
    # Cached fingerprint 4242 (deliberately unlike the screen's real one).
    _cpo_row pin_matches_cached_fp "$(_chr_preview_state "$old|$old:4242|" "$_cpo_screen" 4242)"
    _cpo_row pin_not_matching_cached_fp "$(_chr_preview_state "$old|$old:9999|" "$_cpo_screen" 4242)"
    _cpo_row pin_matches_fresh_fp_only "$(_chr_preview_state "$old|$old:$fp|" "$_cpo_screen" 4242)"
    _cpo_row bg_now "$(_chr_preview_state "||$now" "$_cpo_screen" 4242)"
    _cpo_row no_options "$(_chr_preview_state '||' "$_cpo_screen" 4242)"
}
