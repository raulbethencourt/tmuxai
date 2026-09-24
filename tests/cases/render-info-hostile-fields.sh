#!/usr/bin/env bash
# tests/cases/render-info-hostile-fields.sh — RED-phase test for two Phase 8
# convergence findings (specs/003-three-pane-layout/tasks.md T035, T036)
# against `render_info WIDTH LINES NAME SESSION WINDOW PANE PATH TITLE STATE
# DURATION_SECONDS GIT_BRANCH GIT_DIRTY PID COMMAND` in scripts/lib.sh. A
# NEW file, added alongside tests/cases/render-info.sh rather than editing
# it — existing test files are immutable in this project without the
# owner's explicit sign-off, and none was sought for that file here.
#
# T035 — the interface contract's pure-functions section
# (specs/003-three-pane-layout/contracts/interfaces.md section 3) requires
# render_info to emit exactly seven lines, one per field, whatever its field
# values contain. MEASURED: a working directory and a pane title each
# carrying a single embedded newline made the function emit nine lines
# instead of seven — the text after each newline becomes its own
# unlabelled line inside what is meant to be a structured one-field-per-line
# block, so content from outside this plugin's control (a directory name or
# a pane title, both legally allowed to contain a newline on this platform)
# can masquerade as one of the plugin's own fields. This also breaks
# scripts/preview.sh's height budgeting, which computes its trim against a
# fixed line count (Phase 7's T030 height ruling rests on that count being
# seven) — not exercised here, since that computation is preview.sh glue,
# outside what this pure-function suite covers, but it is the reason the
# exact count matters beyond tidiness.
#
# T036 — the elision helpers (elide_middle, elide_end) are not
# escape-aware, and render_info passes working directory, title, branch and
# command through them unsanitised. MEASURED, two distinct consequences:
#   - shortening (eliding) a value that carries a colour-opening escape
#     sequence at a narrow width severs the sequence mid-way, leaving a raw
#     escape byte in the output that survives even after stripping every
#     WELL-FORMED "\e[...m" sequence out;
#   - even when no elision is needed (the value already fits WIDTH), a
#     value carrying a complete, well-formed escape sequence still reaches
#     the output unstripped, and because _tmuxai_fit_width's padding is
#     computed from the RAW character count (escape bytes included), the
#     line's VISIBLE width (what a stripped-of-escapes count would give) no
#     longer matches WIDTH itself — escape bytes consume budget that should
#     have gone to padding.
# This is the same defect class render_display's own row rendering was
# engineered against (measure-and-fit on plain text, style only afterwards)
# — the difference is only the status glyph's own line in render_info gets
# that treatment; the content fields (path/title/branch/command) do not.
# Distinguished here from the composer's OWN legitimate styling (line 1's
# status-glyph SGR wrapping, which must keep working and stay closed) by
# checking line 1 separately from the hostile content lines.
#
# AMENDMENT NOTE (specs/003-three-pane-layout/tasks.md T053, owner-
# authorised): coloured_path_no_raw_escape and coloured_title_no_raw_escape
# below used to require that lines 4 and 5 carry NO escape byte AT ALL,
# checked directly against the panel's own normally-styled output. That is
# broader than what T036 actually protects: T036's finding is about a
# HOSTILE FIELD VALUE smuggling or severing an escape sequence into the
# rendered line, not about whether the panel's own label may ever carry one
# of its own. The owner separately authorised styling the path and title
# labels with the same dim colour every other label already carries
# (render_info's own "THIRD PASS" comment, scripts/lib.sh), which makes the
# old, unconditional assertion fail for a reason that has nothing to do with
# hostile input — it is tripped by the panel's own deliberate styling
# instead. Narrowed here to what the property actually is: both checks now
# render under NO_COLOR=1, render_info's own documented no-colour mode,
# which strips every SGR byte the panel itself would otherwise add
# (status_render, _tmuxai_dim and the git dirty-word colouring all check
# NO_COLOR independently) — so the panel contributes zero escape bytes of
# its own in that mode, and any escape byte still found on line 4 or line 5
# there can only have originated from the hostile field value itself. That
# isolates exactly the property T036 cares about, unweakened: a field value
# injecting a raw or well-formed escape sequence, or one whose escape is
# severed by elision, still makes these checks fail, since NO_COLOR removes
# the panel's own escapes but never touches whatever _tmuxai_sanitize_field
# failed to strip from the field itself. The visible-width assertions
# immediately below are unchanged and still run against the normally-styled
# (NO_COLOR unset) output, since WIDTH-budget correctness does not depend on
# which mode renders the line. Nothing else in this file was touched under
# this exception.
#
# Field values below are neutral and synthetic (no real project or client
# name), and pairwise non-overlapping the same way tests/cases/render-info.sh
# already disciplines itself, so a grep -F search for one marker can never
# be satisfied by a different field's text. Reads no file and never invokes
# tmux, fzf or git, per research.md R10/R11.

_rh_name='beacon'
_rh_session='outpost-cluster'
_rh_window='2:workbench'
_rh_pane='3'
_rh_state='working'
_rh_duration_seconds=45
_rh_git_branch='main'
_rh_git_dirty='0'
_rh_pid='7788'
_rh_command='runworker'

_rh_width_generous=200
_rh_width_severing=5
_rh_lines=20

_esc=$(printf '\033')

# --- T035 fixtures: a working directory and a pane title, each carrying
# exactly one embedded, literal newline. The text after the newline is a
# marker unique enough that it cannot appear anywhere else in this file's
# output by coincidence.
_rh_path_prefix='/srv/apps/edge-service/workdir'
_rh_path_marker='injected-path-followup-marker'
_rh_path_hostile=$(printf '%s\n%s' "$_rh_path_prefix" "$_rh_path_marker")

_rh_title_prefix='deploy the staging rollout'
_rh_title_marker='injected-title-followup-marker'
_rh_title_hostile=$(printf '%s\n%s' "$_rh_title_prefix" "$_rh_title_marker")

# --- T036 fixtures: a working directory and a pane title, each carrying a
# complete, well-formed colour-opening escape sequence (no trailing reset —
# exactly the shape measured to bleed colour into whatever is drawn below
# it) glued directly onto ordinary text.
_rh_path_coloured=$(printf '/srv/apps/%s[31mworkdir' "$_esc")
_rh_title_coloured=$(printf '%s[31mALERTLONGERTITLETEXT' "$_esc")

_rh_line() {
    # $1 = full render_info output, $2 = 1-based line number.
    printf '%s\n' "$1" | awk -F'\n' -v n="$2" 'NR==n'
}

# _rh_line_count — total number of lines in a render_info block, counted the
# same way tests/cases/render-info.sh already counts them (grep -c .): every
# line here always carries visible text, so a blank-line edge case is not a
# concern.
_rh_line_count() {
    printf '%s\n' "$1" | grep -c .
}

# _rh_marker_is_standalone_line — 'yes' when MARKER appears, once trailing
# padding is trimmed, as an entire line of OUTPUT on its own (the injected,
# unlabelled line T035 measured); 'no' when it never does.
_rh_marker_is_standalone_line() {
    local marker="$1" output="$2" line trimmed
    while IFS= read -r line; do
        trimmed="${line%"${line##*[![:space:]]}"}"
        if [ "$trimmed" = "$marker" ]; then
            printf 'yes'
            return 0
        fi
    done <<<"$output"
    printf 'no'
}

# --- T036 oracles, independent of render_info/elide_end/elide_middle
# themselves (mirrors tests/cases/render-info.sh's own _ri_strip_ansi/
# _ri_visible_width/_ri_no_severed_escape/_ri_styling_closed helpers).
_rh_strip_complete_ansi() {
    printf '%s' "$1" | sed "s/${_esc}\[[0-9;]*m//g"
}

_rh_visible_width() {
    local stripped
    stripped=$(_rh_strip_complete_ansi "$1")
    printf '%s' "${#stripped}"
}

# 'yes' when LINE contains no literal escape byte at all, checked directly
# against the RAW line — not stripped first. A composer that sanitises
# field values before composing a line should never let ANY escape byte
# through, well-formed or not, so this is the strict form of the check.
_rh_raw_line_no_escape_at_all() {
    if printf '%s' "$1" | grep -qF -- "$_esc"; then
        printf 'no'
    else
        printf 'yes'
    fi
}

# 'yes' when LINE, once every WELL-FORMED "\e[...m" sequence has been
# stripped out, carries no leftover raw escape byte at all; 'no' when one
# survives — i.e. eliding a field severed a sequence mid-way and left an
# unterminated fragment neither this strip nor a terminal can make sense of.
# Deliberately weaker than _rh_raw_line_no_escape_at_all above (a
# well-formed sequence stripped cleanly still passes this one), used only
# for the narrow-width severing scenario below, where the point under test
# is specifically whether a FRAGMENT survives, not whether any escape byte
# reached the line at all.
_rh_no_severed_escape_after_strip() {
    local stripped
    stripped=$(_rh_strip_complete_ansi "$1")
    if printf '%s' "$stripped" | grep -qF -- "$_esc"; then
        printf 'no'
    else
        printf 'yes'
    fi
}

# 'yes' when every SGR-opening code found in LINE is followed by a reset
# (\e[0m or \e[m) before the line ends — i.e. nothing is left open to bleed
# into whatever is drawn after this line.
_rh_styling_closed() {
    local codes code open
    codes=$(printf '%s' "$1" | grep -oE "${_esc}\[[0-9;]*m")
    open=0
    while IFS= read -r code; do
        [ -n "$code" ] || continue
        if [ "$code" = "${_esc}[0m" ] || [ "$code" = "${_esc}[m" ]; then
            open=0
        else
            open=1
        fi
    done <<<"$codes"
    if [ "$open" -eq 0 ]; then
        printf 'yes'
    else
        printf 'no'
    fi
}

_rh_render() {
    # $1 width, $2 path, $3 title
    render_info "$1" "$_rh_lines" "$_rh_name" "$_rh_session" "$_rh_window" \
        "$_rh_pane" "$2" "$3" "$_rh_state" "$_rh_duration_seconds" \
        "$_rh_git_branch" "$_rh_git_dirty" "$_rh_pid" "$_rh_command"
}

expected() {
    printf 'newline_line_count\t%s\n' 7
    printf 'newline_path_marker_standalone\t%s\n' 'no'
    printf 'newline_title_marker_standalone\t%s\n' 'no'

    printf 'coloured_path_no_raw_escape\t%s\n' 'yes'
    printf 'coloured_path_visible_width\t%s\n' "$_rh_width_generous"
    printf 'coloured_title_no_raw_escape\t%s\n' 'yes'
    printf 'coloured_title_visible_width\t%s\n' "$_rh_width_generous"

    printf 'severed_title_no_raw_escape\t%s\n' 'yes'

    printf 'composer_own_glyph_styling_closed\t%s\n' 'yes'
}

actual() {
    # Force the ambient environment out of the picture up front: the
    # "coloured" checks below deliberately compare a normally-styled render
    # against an explicit NO_COLOR=1 render, so this test must never pass or
    # fail based on whether NO_COLOR already happened to be set outside it
    # (mirrors tests/cases/render-display-hostile-fields.sh's own
    # convention). Scoped to this subshell only (run.sh captures actual()
    # via command substitution), so nothing leaks to later cases.
    unset NO_COLOR

    local out_newline
    out_newline=$(_rh_render "$_rh_width_generous" "$_rh_path_hostile" "$_rh_title_hostile")

    printf 'newline_line_count\t%s\n' "$(_rh_line_count "$out_newline")"
    printf 'newline_path_marker_standalone\t%s\n' \
        "$(_rh_marker_is_standalone_line "$_rh_path_marker" "$out_newline")"
    printf 'newline_title_marker_standalone\t%s\n' \
        "$(_rh_marker_is_standalone_line "$_rh_title_marker" "$out_newline")"

    local out_coloured line1_coloured line4_coloured line5_coloured
    out_coloured=$(_rh_render "$_rh_width_generous" "$_rh_path_coloured" "$_rh_title_coloured")
    line1_coloured=$(_rh_line "$out_coloured" 1)
    line4_coloured=$(_rh_line "$out_coloured" 4)
    line5_coloured=$(_rh_line "$out_coloured" 5)

    # AMENDMENT (see this file's own header note): rendered under NO_COLOR=1
    # so the panel contributes no escape byte of its own — any escape byte
    # still found here can only have originated from the hostile field
    # value, which is the property this check actually exists to prove.
    local out_coloured_plain line4_coloured_plain line5_coloured_plain
    out_coloured_plain=$(NO_COLOR=1 _rh_render "$_rh_width_generous" \
        "$_rh_path_coloured" "$_rh_title_coloured")
    line4_coloured_plain=$(_rh_line "$out_coloured_plain" 4)
    line5_coloured_plain=$(_rh_line "$out_coloured_plain" 5)

    printf 'coloured_path_no_raw_escape\t%s\n' "$(_rh_raw_line_no_escape_at_all "$line4_coloured_plain")"
    printf 'coloured_path_visible_width\t%s\n' "$(_rh_visible_width "$line4_coloured")"
    printf 'coloured_title_no_raw_escape\t%s\n' "$(_rh_raw_line_no_escape_at_all "$line5_coloured_plain")"
    printf 'coloured_title_visible_width\t%s\n' "$(_rh_visible_width "$line5_coloured")"

    local out_severing line5_severing
    out_severing=$(_rh_render "$_rh_width_severing" "$_rh_path_prefix" "$_rh_title_coloured")
    line5_severing=$(_rh_line "$out_severing" 5)

    printf 'severed_title_no_raw_escape\t%s\n' "$(_rh_no_severed_escape_after_strip "$line5_severing")"

    printf 'composer_own_glyph_styling_closed\t%s\n' "$(_rh_styling_closed "$line1_coloured")"
}
