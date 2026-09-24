#!/usr/bin/env bash
# tests/cases/strip-sgr.sh — pins strip_sgr's contract (scripts/lib.sh),
# moved here (code review, 2026-09-23) from an untested inline `sed`
# transform in scripts/preview.sh — see strip_sgr's own comment in lib.sh
# for the full rationale. A NEW file: no pre-existing test covered this
# transform at all before the move, so there is nothing to extend.
#
# Contract asserted here (scripts/lib.sh, strip_sgr's own comment):
# strip_sgr VALUE writes VALUE to standard output with every complete
# `ESC [ <params> <letter>` sequence removed — ESC (0x1b), `[`, zero or more
# digits/semicolons, one ASCII letter — leaving any surrounding plain text
# untouched. A lone ESC not followed by `[`, or an incomplete/truncated
# sequence, is left exactly as it was: this is plain, non-greedy pattern
# matching, not an escape-sequence parser.
#
# Properties asserted below:
#   - a single SGR colour-opening sequence and its trailing reset are both
#     removed, leaving only the plain text that was wrapped in them
#     (the exact shape status_render's own output takes, and exactly what
#     scripts/preview.sh needs stripped before handing content to
#     waiting_matched);
#   - a multi-parameter sequence (";"-separated codes) is removed as one
#     unit, not left partially stripped;
#   - a non-"m" CSI sequence (a cursor-movement letter, not a colour one) is
#     also removed, matching this function's own documented "one letter"
#     shape rather than "m" specifically;
#   - plain text with no escape byte at all survives completely unchanged;
#   - a lone ESC byte with no following "[" survives unchanged, since it is
#     not a complete sequence this function's own contract promises to
#     remove;
#   - text before, between and after multiple sequences on the same value
#     all survive, in order, so this is a removal, not a truncation at the
#     first match.
#
# Reads no file and never invokes tmux, fzf or git, per
# specs/001-agent-status-popup/research.md R10.

_esc=$(printf '\033')

# A single colour-opening sequence (cyan) wrapping "glyph", followed by a
# reset — the exact shape status_render's own output takes.
_ss_coloured=$(printf '%s[36mglyph%s[0m' "$_esc" "$_esc")

# A multi-parameter sequence: bold (1) plus red (31).
_ss_multiparam=$(printf 'before%s[1;31mmarker%safter' "$_esc" "$(printf '%s[0m' "$_esc")")

# A non-colour CSI sequence: cursor-forward ("C"), not "m".
_ss_cursor=$(printf 'left%s[5Cright' "$_esc")

# Plain text, no escape byte at all.
_ss_plain='ordinary pane title with no styling'

# A lone ESC with no following "[": not a complete sequence, must survive.
_ss_lone_esc=$(printf 'lone%sesc' "$_esc")

expected() {
    printf 'coloured\t%s\n' 'glyph'
    printf 'multiparam\t%s\n' 'beforemarkerafter'
    printf 'cursor\t%s\n' 'leftright'
    printf 'plain\t%s\n' "$_ss_plain"
    printf 'lone_esc_survives\t%s\n' 'yes'
}

actual() {
    printf 'coloured\t%s\n' "$(strip_sgr "$_ss_coloured")"
    printf 'multiparam\t%s\n' "$(strip_sgr "$_ss_multiparam")"
    printf 'cursor\t%s\n' "$(strip_sgr "$_ss_cursor")"
    printf 'plain\t%s\n' "$(strip_sgr "$_ss_plain")"

    local stripped_lone
    stripped_lone=$(strip_sgr "$_ss_lone_esc")
    if [ "$stripped_lone" = "$_ss_lone_esc" ]; then
        printf 'lone_esc_survives\t%s\n' 'yes'
    else
        printf 'lone_esc_survives\t%s\n' 'no'
    fi
}
