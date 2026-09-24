#!/usr/bin/env bash
# tests/cases/render-info-labelled-columns.sh — coverage for the
# information-area formatting pass (owner-reported UI defect, 2026-09-23:
# "could be better formatted and with more colours" — nothing labelled,
# co-located values ran together, only the glyph carried colour). A NEW
# file: tests/cases/render-info.sh, tests/cases/render-info-elision-
# labelling.sh, tests/cases/render-info-hostile-fields.sh and tests/cases/
# sanitize-field-eight-bit-control.sh are existing cases and are not edited
# here, per this project's immutable-test-file rule. Unlike those four,
# this file is itself new/unshipped and is extended in place as the
# formatting pass grows, rather than spawning a further new file each time.
#
# EXTENDED (owner-reported, second UI pass, 2026-09-23, once tests/cases/
# render-info-elision-labelling.sh and tests/cases/sanitize-field-eight-
# bit-control.sh had each had one assertion amended under their own
# authorisation — see those files' own headers and specs/003-three-pane-
# layout/tasks.md): pins the rest of the formatting pass those two
# amendments unblocked.
#   - line 5 (title) now gets the same fixed six-column label the other
#     labelled lines use;
#   - every label, including path (line 4) and title (line 5), shares the
#     exact same colour (Status Role's 'done' dim code) — checked directly
#     by comparing each label's own SGR-wrapped bytes, not just "some colour
#     applied", so two different codes would be caught. Path and title were,
#     until specs/003-three-pane-layout/tasks.md T053, a structural
#     exception forced plain by render-info-hostile-fields.sh's then-strict
#     oracle (that file forbade any escape byte at all on either line); the
#     owner authorised narrowing that oracle to what it actually protects
#     (see that file's own AMENDMENT NOTE), which removed the reason for the
#     exception, so this file now asserts the same dimming for all six
#     labels rather than carving path/title out as unstyled;
#   - line 6 (git) now states clean/dirty as a COLOURED WORD (waiting's
#     yellow for dirty, done's dim for clean) in place of the former plain
#     leading marker character ("!"/"-"), which is retired here along with
#     the assertions that pinned it;
#   - a title beginning with a symbol directly butted against its first word
#     gains exactly two inserted spaces between them
#     (_tmuxai_space_after_leading_symbol); a title already starting with a
#     letter/digit, or empty, or a single character, passes through
#     unchanged. THIRD-PASS UPDATE (owner-reported, live-panel follow-up,
#     2026-09-23, specs/003-three-pane-layout/tasks.md T053): a title that
#     already carried exactly one space there used to pass through
#     unchanged too — the owner measured that one space is not visually
#     enough to clear the leading glyph's own font rendering, so the
#     function now normalises to exactly two spaces regardless of whether
#     the original title had zero or one there. The former
#     "title_symbol_spaced_unchanged" assertion is amended below to expect
#     the normalised two-space form instead of byte-for-byte passthrough —
#     this file is itself new/mutable (this file's own header, above), not
#     one of the immutable test files, so no separate authorisation note is
#     required beyond this one.
#
# Field values are neutral/synthetic and pairwise non-overlapping, the same
# discipline tests/cases/render-info.sh already uses. Reads no file and
# never invokes tmux, fzf or git.

_rlc_name='beacon'
_rlc_session='ops-ring'
_rlc_window='3:shellpane'
_rlc_pane='5'
_rlc_path='/var/lib/example-service'
_rlc_title='routine sweep'
_rlc_branch='trunk'
_rlc_pid='11223'
_rlc_command='sweepcmd'

# Deliberately SHARED trailing text ('urgent rollback needed') between the
# glued and spaced fixtures below, differing only in whether zero or one
# space originally separated the leading symbol from it — so the single
# shared _rlc_title_symbol_normalised_expected value proves both shapes
# converge on the exact same rendered form, not merely that each
# independently contains two spaces somewhere.
_rlc_title_symbol_glued='*urgent rollback needed'
_rlc_title_symbol_spaced='* urgent rollback needed'
_rlc_title_symbol_normalised_expected='*  urgent rollback needed'
_rlc_title_plain='ordinary title with no symbol'

_rlc_width_generous=100
_rlc_lines=20
_rlc_width_label_drop=3

_esc=$(printf '\033')

_rlc_line() {
    printf '%s\n' "$1" | awk -F'\n' -v n="$2" 'NR==n'
}

_rlc_strip_ansi() {
    printf '%s' "$1" | sed "s/${_esc}\[[0-9;]*m//g"
}

_rlc_has_escape() {
    if printf '%s' "$1" | grep -qF -- "$_esc"; then
        printf 'yes'
    else
        printf 'no'
    fi
}

_rlc_render() {
    # $1 width, $2 state, $3 git_dirty
    render_info "$1" "$_rlc_lines" "$_rlc_name" "$_rlc_session" \
        "$_rlc_window" "$_rlc_pane" "$_rlc_path" "$_rlc_title" "$2" \
        100 "$_rlc_branch" "$3" "$_rlc_pid" "$_rlc_command"
}

# _rlc_dimmed LABEL_TEXT — the exact SGR-wrapped bytes every uniformly
# dimmed label must produce, built from the Status Role table's own 'done'
# code rather than a hard-coded "2", so this test tracks the library's own
# colour choice instead of re-guessing it.
_rlc_dimmed() {
    printf "${_esc}[%sm%s${_esc}[0m" "${_tmuxai_status_sgr[done]}" "$1"
}

expected() {
    # Column alignment: every labelled line's value starts at the same
    # stripped-of-colour column (6, the fixed label width) — title included.
    printf 'name_label_col\t%s\n' 6
    printf 'loc_label_col\t%s\n' 6
    printf 'path_label_col\t%s\n' 6
    printf 'title_label_col\t%s\n' 6
    printf 'git_label_col\t%s\n' 6

    # One shared label colour: name/loc/path/title/git/pane-pid all dim
    # identically — no more forced-plain exception for path or title.
    printf 'name_label_dimmed\t%s\n' 'yes'
    printf 'loc_label_dimmed\t%s\n' 'yes'
    printf 'path_label_dimmed\t%s\n' 'yes'
    printf 'title_label_dimmed\t%s\n' 'yes'
    printf 'git_label_dimmed\t%s\n' 'yes'
    printf 'pid_label_dimmed\t%s\n' 'yes'

    # FOURTH-PASS UPDATE (owner-reported, live-panel follow-up, 2026-09-23,
    # specs/003-three-pane-layout/tasks.md T053): only the literal "pane
    # pid " label words dim now — the PID digits and COMMAND both render
    # plain, matching every other line's own "label dimmed, value plain"
    # convention, which line 7 did not follow before this pass.
    printf 'pid_number_plain\t%s\n' 'yes'

    # NO_COLOR strips every escape byte from the whole block, line 1
    # included.
    printf 'no_color_has_no_escape\t%s\n' 'yes'

    # Co-located values are pipe-separated, not merely space-joined.
    printf 'loc_has_pipe\t%s\n' 'yes'
    printf 'git_has_pipe\t%s\n' 'yes'

    # Clean/dirty state is a coloured word now, no leading marker character.
    printf 'dirty_word_coloured\t%s\n' 'yes'
    printf 'dirty_no_marker_char\t%s\n' 'yes'
    printf 'clean_word_coloured\t%s\n' 'yes'
    printf 'clean_no_marker_char\t%s\n' 'yes'

    # Line 1's state word is coloured per-state at a generous width, and
    # every state's own Status Role colour is the one used.
    printf 'state_word_working_coloured\t%s\n' 'yes'
    printf 'state_word_waiting_coloured\t%s\n' 'yes'
    printf 'state_word_done_coloured\t%s\n' 'yes'

    # A label narrower than WIDTH itself is dropped, not truncated, and
    # the value still fills exactly WIDTH.
    printf 'label_dropped_when_too_narrow\t%s\n' 'yes'
    printf 'label_dropped_line_width\t%s\n' "$_rlc_width_label_drop"

    # A title's leading symbol glued to its first word, and one already
    # carrying a single space there, both normalise to exactly two spaces
    # (THIRD-PASS UPDATE, this file's own header note, above) and end up
    # identical in form; a title starting with a letter is untouched.
    printf 'title_symbol_glued_gains_two_spaces\t%s\n' 'yes'
    printf 'title_symbol_spaced_normalised_to_two_spaces\t%s\n' 'yes'
    printf 'title_symbol_glued_and_spaced_match\t%s\n' 'yes'
    printf 'title_plain_unchanged\t%s\n' 'yes'
}

actual() {
    unset NO_COLOR

    local out l2 l3 l4 l5 l6
    out=$(_rlc_render "$_rlc_width_generous" 'working' '1')
    l2=$(_rlc_line "$out" 2)
    l3=$(_rlc_line "$out" 3)
    l4=$(_rlc_line "$out" 4)
    l5=$(_rlc_line "$out" 5)
    l6=$(_rlc_line "$out" 6)

    local s2 s3 s4 s5
    s2=$(_rlc_strip_ansi "$l2")
    s3=$(_rlc_strip_ansi "$l3")
    s4=$(_rlc_strip_ansi "$l4")
    s5=$(_rlc_strip_ansi "$l5")

    if printf '%s' "$s2" | grep -qF -- "$_rlc_name"; then
        printf 'name_label_col\t%s\n' "$(printf '%s' "$s2" | grep -boF -- "$_rlc_name" | head -1 | cut -d: -f1)"
    else
        printf 'name_label_col\t%s\n' 'missing'
    fi
    if printf '%s' "$s3" | grep -qF -- "$_rlc_session"; then
        printf 'loc_label_col\t%s\n' "$(printf '%s' "$s3" | grep -boF -- "$_rlc_session" | head -1 | cut -d: -f1)"
    else
        printf 'loc_label_col\t%s\n' 'missing'
    fi
    if printf '%s' "$s4" | grep -qF -- "$_rlc_path"; then
        printf 'path_label_col\t%s\n' "$(printf '%s' "$s4" | grep -boF -- "$_rlc_path" | head -1 | cut -d: -f1)"
    else
        printf 'path_label_col\t%s\n' 'missing'
    fi
    if printf '%s' "$s5" | grep -qF -- "$_rlc_title"; then
        printf 'title_label_col\t%s\n' "$(printf '%s' "$s5" | grep -boF -- "$_rlc_title" | head -1 | cut -d: -f1)"
    else
        printf 'title_label_col\t%s\n' 'missing'
    fi

    local out_avail l6_avail s6_avail
    out_avail=$(render_info "$_rlc_width_generous" "$_rlc_lines" \
        "$_rlc_name" "$_rlc_session" "$_rlc_window" "$_rlc_pane" \
        "$_rlc_path" "$_rlc_title" 'working' 100 'not available' '' \
        "$_rlc_pid" "$_rlc_command")
    l6_avail=$(_rlc_line "$out_avail" 6)
    s6_avail=$(_rlc_strip_ansi "$l6_avail")
    if printf '%s' "$s6_avail" | grep -qF -- 'not available'; then
        printf 'git_label_col\t%s\n' "$(printf '%s' "$s6_avail" | grep -boF -- 'not available' | head -1 | cut -d: -f1)"
    else
        printf 'git_label_col\t%s\n' 'missing'
    fi

    if printf '%s' "$l2" | grep -qF -- "$(_rlc_dimmed 'name  ')"; then
        printf 'name_label_dimmed\t%s\n' 'yes'
    else
        printf 'name_label_dimmed\t%s\n' 'no'
    fi
    if printf '%s' "$l3" | grep -qF -- "$(_rlc_dimmed 'loc   ')"; then
        printf 'loc_label_dimmed\t%s\n' 'yes'
    else
        printf 'loc_label_dimmed\t%s\n' 'no'
    fi
    if printf '%s' "$l4" | grep -qF -- "$(_rlc_dimmed 'path  ')"; then
        printf 'path_label_dimmed\t%s\n' 'yes'
    else
        printf 'path_label_dimmed\t%s\n' 'no'
    fi
    if printf '%s' "$l5" | grep -qF -- "$(_rlc_dimmed 'title ')"; then
        printf 'title_label_dimmed\t%s\n' 'yes'
    else
        printf 'title_label_dimmed\t%s\n' 'no'
    fi
    if printf '%s' "$l6" | grep -qF -- "$(_rlc_dimmed 'git   ')"; then
        printf 'git_label_dimmed\t%s\n' 'yes'
    else
        printf 'git_label_dimmed\t%s\n' 'no'
    fi

    local out_pid l7
    out_pid=$(_rlc_render "$_rlc_width_generous" 'working' '1')
    l7=$(_rlc_line "$out_pid" 7)
    if printf '%s' "$l7" | grep -qF -- "$(_rlc_dimmed 'pane pid ')"; then
        printf 'pid_label_dimmed\t%s\n' 'yes'
    else
        printf 'pid_label_dimmed\t%s\n' 'no'
    fi

    # FOURTH-PASS UPDATE: proven directly by requiring the dimmed label's
    # own SGR reset to be followed IMMEDIATELY by the plain PID digits, a
    # plain separating space, and the plain COMMAND text, with no further
    # escape byte anywhere in between — not merely "some colour applied",
    # so a regression back to dimming the whole "pane pid <PID> " unit
    # would be caught.
    local pid_plain_suffix
    pid_plain_suffix=$(printf '%s %s' "$_rlc_pid" "$_rlc_command")
    if printf '%s' "$l7" | grep -qF -- "$(_rlc_dimmed 'pane pid ')$pid_plain_suffix"; then
        printf 'pid_number_plain\t%s\n' 'yes'
    else
        printf 'pid_number_plain\t%s\n' 'no'
    fi

    local out_nocolor any_escape line
    out_nocolor=$(NO_COLOR=1 _rlc_render "$_rlc_width_generous" 'working' '1')
    any_escape='no'
    while IFS= read -r line; do
        if [ "$(_rlc_has_escape "$line")" = 'yes' ]; then
            any_escape='yes'
        fi
    done <<<"$out_nocolor"
    printf 'no_color_has_no_escape\t%s\n' "$([ "$any_escape" = 'no' ] && echo yes || echo no)"

    if printf '%s' "$s3" | grep -qF ' | '; then
        printf 'loc_has_pipe\t%s\n' 'yes'
    else
        printf 'loc_has_pipe\t%s\n' 'no'
    fi
    local s6
    s6=$(_rlc_strip_ansi "$l6")
    if printf '%s' "$s6" | grep -qF ' | '; then
        printf 'git_has_pipe\t%s\n' 'yes'
    else
        printf 'git_has_pipe\t%s\n' 'no'
    fi

    local dirty_want
    dirty_want=$(printf "${_esc}[%sm%s${_esc}[0m" "${_tmuxai_status_sgr[waiting]}" 'uncommitted')
    if printf '%s' "$l6" | grep -qF -- "$dirty_want"; then
        printf 'dirty_word_coloured\t%s\n' 'yes'
    else
        printf 'dirty_word_coloured\t%s\n' 'no'
    fi
    if printf '%s' "$s6" | grep -qF -- '! uncommitted'; then
        printf 'dirty_no_marker_char\t%s\n' 'no'
    else
        printf 'dirty_no_marker_char\t%s\n' 'yes'
    fi

    local out_clean l6_clean s6_clean clean_want
    out_clean=$(_rlc_render "$_rlc_width_generous" 'working' '0')
    l6_clean=$(_rlc_line "$out_clean" 6)
    s6_clean=$(_rlc_strip_ansi "$l6_clean")
    clean_want=$(printf "${_esc}[%sm%s${_esc}[0m" "${_tmuxai_status_sgr[done]}" 'clean')
    if printf '%s' "$l6_clean" | grep -qF -- "$clean_want"; then
        printf 'clean_word_coloured\t%s\n' 'yes'
    else
        printf 'clean_word_coloured\t%s\n' 'no'
    fi
    if printf '%s' "$s6_clean" | grep -qF -- '- clean'; then
        printf 'clean_no_marker_char\t%s\n' 'no'
    else
        printf 'clean_no_marker_char\t%s\n' 'yes'
    fi

    local st sgr_code l1 want
    for st in working waiting done; do
        sgr_code="${_tmuxai_status_sgr[$st]}"
        out=$(_rlc_render "$_rlc_width_generous" "$st" '0')
        l1=$(_rlc_line "$out" 1)
        want=$(printf "${_esc}[%sm%s${_esc}[0m" "$sgr_code" "$st")
        if printf '%s' "$l1" | grep -qF -- "$want"; then
            printf 'state_word_%s_coloured\t%s\n' "$st" 'yes'
        else
            printf 'state_word_%s_coloured\t%s\n' "$st" 'no'
        fi
    done

    local out_drop l2_drop
    out_drop=$(_rlc_render "$_rlc_width_label_drop" 'working' '1')
    l2_drop=$(_rlc_line "$out_drop" 2)
    if printf '%s' "$l2_drop" | grep -qF -- 'name'; then
        printf 'label_dropped_when_too_narrow\t%s\n' 'no'
    else
        printf 'label_dropped_when_too_narrow\t%s\n' 'yes'
    fi
    printf 'label_dropped_line_width\t%s\n' "${#l2_drop}"

    local out_glued l5_glued s5_glued
    out_glued=$(render_info "$_rlc_width_generous" "$_rlc_lines" \
        "$_rlc_name" "$_rlc_session" "$_rlc_window" "$_rlc_pane" \
        "$_rlc_path" "$_rlc_title_symbol_glued" 'working' 100 \
        "$_rlc_branch" '1' "$_rlc_pid" "$_rlc_command")
    l5_glued=$(_rlc_line "$out_glued" 5)
    s5_glued=$(_rlc_strip_ansi "$l5_glued")
    if printf '%s' "$s5_glued" | grep -qF -- "$_rlc_title_symbol_normalised_expected"; then
        printf 'title_symbol_glued_gains_two_spaces\t%s\n' 'yes'
    else
        printf 'title_symbol_glued_gains_two_spaces\t%s\n' 'no'
    fi

    local out_spaced l5_spaced s5_spaced
    out_spaced=$(render_info "$_rlc_width_generous" "$_rlc_lines" \
        "$_rlc_name" "$_rlc_session" "$_rlc_window" "$_rlc_pane" \
        "$_rlc_path" "$_rlc_title_symbol_spaced" 'working' 100 \
        "$_rlc_branch" '1' "$_rlc_pid" "$_rlc_command")
    l5_spaced=$(_rlc_line "$out_spaced" 5)
    s5_spaced=$(_rlc_strip_ansi "$l5_spaced")
    if printf '%s' "$s5_spaced" | grep -qF -- "$_rlc_title_symbol_normalised_expected"; then
        printf 'title_symbol_spaced_normalised_to_two_spaces\t%s\n' 'yes'
    else
        printf 'title_symbol_spaced_normalised_to_two_spaces\t%s\n' 'no'
    fi

    # Direct pairwise proof (owner's own "lines up the same way" wording):
    # the glued fixture (zero spaces originally) and the spaced fixture
    # (one space originally) share the same trailing text, so their
    # rendered title columns must come out BYTE-IDENTICAL once normalised,
    # not merely each independently containing two spaces somewhere.
    if [ "$s5_glued" = "$s5_spaced" ]; then
        printf 'title_symbol_glued_and_spaced_match\t%s\n' 'yes'
    else
        printf 'title_symbol_glued_and_spaced_match\t%s\n' 'no'
    fi

    local out_plain l5_plain s5_plain
    out_plain=$(render_info "$_rlc_width_generous" "$_rlc_lines" \
        "$_rlc_name" "$_rlc_session" "$_rlc_window" "$_rlc_pane" \
        "$_rlc_path" "$_rlc_title_plain" 'working' 100 \
        "$_rlc_branch" '1' "$_rlc_pid" "$_rlc_command")
    l5_plain=$(_rlc_line "$out_plain" 5)
    s5_plain=$(_rlc_strip_ansi "$l5_plain")
    if printf '%s' "$s5_plain" | grep -qF -- "$_rlc_title_plain"; then
        printf 'title_plain_unchanged\t%s\n' 'yes'
    else
        printf 'title_plain_unchanged\t%s\n' 'no'
    fi
}
