#!/usr/bin/env bash
# tests/cases/render-info.sh — T014 (tasks.md, User Story 3): RED-phase test
# for `render_info WIDTH LINES NAME SESSION WINDOW PANE PATH TITLE STATE
# DURATION_SECONDS GIT_BRANCH GIT_DIRTY PID COMMAND`, which does not exist
# yet in scripts/lib.sh (contracts/interfaces.md section 3, R7). Written
# before the implementation (T017); expected to FAIL until that task lands.
#
# render_info's contract, restated for this test: every argument is an
# already-resolved plain scalar (this function calls no tmux, no git); it
# writes a fixed set of seven lines, in this order (contracts/interfaces.md
# section 3):
#   1. the status glyph combined with STATE (in words) and
#      format_duration's rendering of DURATION_SECONDS
#   2. NAME
#   3. SESSION, WINDOW, PANE combined
#   4. PATH (elide_middle when overlong)
#   5. TITLE (elide_end when overlong)
#   6. GIT_BRANCH (elide_end when overlong) combined with the dirty state
#      stated as a word -- "uncommitted" when GIT_DIRTY is truthy, "clean"
#      when it is not -- or the "not available" sentinel text as-is when
#      GIT_BRANCH already carries it
#   7. PID combined with COMMAND (elide_end when overlong), labelled as the
#      pane's own per FR-011
#
# AMENDMENT NOTE (T037, owner-authorised): line 6's dirty-state wording was
# originally specified, and this file originally asserted, a bare digit
# beside the branch name. FR-007 requires the information area to present
# whether the tree has uncommitted changes, and a bare digit does not do
# that without reading the source, so the owner granted a narrowly-scoped,
# explicit exception to this repo's immutable-test-file rule to correct
# exactly one assertion: the one checking line 6's dirty indicator, which
# now asserts the word render_info produces ("uncommitted"/"clean") instead
# of the digit it replaces. Its matching fixture value was extended (not
# rewritten) to carry both words. A second, wholly new assertion was added
# alongside it to cover the previously-unexercised clean-state word, since
# adding new assertions is unrestricted. No other assertion in this file was
# touched under this exception.
# Every line is padded/truncated to WIDTH the same way render_display's own
# _tmuxai_fit_width already does. LINES is advisory only: render_info always
# emits its full fixed set of seven lines regardless of LINES's value
# (research.md R10's last bullet).
#
# DURATION WORDING AGREES WITH tests/cases/format-duration.sh (T012) ON
# PURPOSE: DURATION_SECONDS=7500 below is asserted to render as "2h 05m",
# the exact same scheme that file fixes for format_duration itself, per
# tasks.md's "the third function renders the duration through the first
# function, so the wording you fix in test one is the wording test three
# must expect" — the two files were written together to agree.
#
# MEASURE-BEFORE-STYLE, ASSERTED WHERE IT MATTERS MOST: this function's own
# glyph line (line 1) combines styled text (status_render's SGR-wrapped
# glyph) with plain text (STATE, the duration) on one line, which is exactly
# where the defect already found and fixed once in render_display (colour
# applied before the text was measured/truncated, severing escapes and
# losing the trailing reset) would recur if render_info's assembly ever
# styled ahead of fitting. Checked at a width narrow enough to force
# render_info's own _tmuxai_fit_width safety net to truncate line 1, using
# the same independent, escape-stripping oracle render-display.sh already
# established (no shared logic with render_info/cell_width, so a bug in one
# cannot hide from the other).
#
# Field values below are chosen pairwise non-overlapping (no field's full
# text is a substring of another's), the same discipline
# render-display-extensions.sh already uses, so a grep -F search for one
# field's value can never be satisfied by a different field's text.
#
# Reuses elide_middle/elide_end/cell_width/status_render/
# _tmuxai_status_glyph_plain/_tmuxai_fit_width (already implemented) rather
# than asserting a reimplementation of any of them — this test only checks
# that render_info calls through to them correctly.
#
# Neutral, synthetic session/path/title/branch/command values throughout —
# never a real project or client name. Reads no file and never invokes
# tmux, fzf or git, per research.md R10/R11.

_ri_name='watchtower'
_ri_session='gammacluster'
_ri_window='4:editorpane'
_ri_pane='9'
_ri_path='/srv/apps/backend-worker/some/deeply/nested/working/directory/wkdir'
_ri_path_final='wkdir'
_ri_title='refactor the entire pipeline module including retries and backoff logic'
_ri_title_prefix='refac'
_ri_state='working'
_ri_duration_seconds=7500
_ri_duration_rendered='2h 05m'
_ri_git_branch='feature/really-long-branch-name-for-elision-case-verification-test'
_ri_git_branch_prefix='featu'
_ri_git_dirty='1'
_ri_git_dirty_word='uncommitted'
_ri_git_clean='0'
_ri_git_clean_word='clean'
_ri_pid='54321'
_ri_command='runcmd-really-long-reported-process-name-for-elision-verification'
_ri_command_prefix='runcm'

_ri_width_generous=200
_ri_lines_generous=20
_ri_width_narrow=40
_ri_width_very_narrow=8
_ri_lines_narrow=5

_esc=$(printf '\033')

# _ri_strip_ansi STR — independent oracle, no shared logic with render_info
# or cell_width (mirrors tests/cases/render-display.sh's own oracle).
_ri_strip_ansi() {
    printf '%s' "$1" | sed "s/${_esc}\[[0-9;]*m//g"
}

_ri_visible_width() {
    local stripped
    stripped=$(_ri_strip_ansi "$1")
    printf '%s' "${#stripped}"
}

_ri_no_severed_escape() {
    local stripped
    stripped=$(_ri_strip_ansi "$1")
    if printf '%s' "$stripped" | grep -qF "$_esc"; then
        printf 'no'
    else
        printf 'yes'
    fi
}

_ri_styling_closed() {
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

_ri_line() {
    # $1 = full render_info output, $2 = 1-based line number.
    printf '%s\n' "$1" | awk -F'\n' -v n="$2" 'NR==n'
}

_ri_render() {
    render_info "$1" "$2" "$_ri_name" "$_ri_session" "$_ri_window" \
        "$_ri_pane" "$_ri_path" "$_ri_title" "$_ri_state" \
        "$_ri_duration_seconds" "$_ri_git_branch" "$_ri_git_dirty" \
        "$_ri_pid" "$_ri_command"
}

expected() {
    printf 'generous_line_count\t%s\n' 7

    printf 'generous_has_state\t%s\n' 'yes'
    printf 'generous_has_duration\t%s\n' 'yes'
    printf 'generous_has_glyph\t%s\n' 'yes'
    printf 'generous_has_name\t%s\n' 'yes'
    printf 'generous_line3_has_session\t%s\n' 'yes'
    printf 'generous_line3_has_window\t%s\n' 'yes'
    printf 'generous_line3_has_pane\t%s\n' 'yes'
    printf 'generous_has_path\t%s\n' 'yes'
    printf 'generous_has_title\t%s\n' 'yes'
    printf 'generous_has_branch\t%s\n' 'yes'
    printf 'generous_line6_has_dirty\t%s\n' 'yes'
    printf 'generous_line6_has_clean\t%s\n' 'yes'
    printf 'generous_has_pid\t%s\n' 'yes'
    printf 'generous_has_command\t%s\n' 'yes'

    printf 'narrow_path_full_absent\t%s\n' 'yes'
    printf 'narrow_path_final_present\t%s\n' 'yes'
    printf 'narrow_title_full_absent\t%s\n' 'yes'
    printf 'narrow_title_prefix_present\t%s\n' 'yes'
    printf 'narrow_branch_full_absent\t%s\n' 'yes'
    printf 'narrow_branch_prefix_present\t%s\n' 'yes'
    printf 'narrow_command_full_absent\t%s\n' 'yes'
    printf 'narrow_command_prefix_present\t%s\n' 'yes'
    printf 'narrow_line1_width\t%s\n' "$_ri_width_narrow"
    printf 'narrow_line4_width\t%s\n' "$_ri_width_narrow"

    printf 'vnarrow_line1_width\t%s\n' "$_ri_width_very_narrow"
    printf 'vnarrow_line1_no_severed_escape\t%s\n' 'yes'
    printf 'vnarrow_line1_styling_closed\t%s\n' 'yes'

    printf 'lines_advisory_line_count_1\t%s\n' 7
    printf 'lines_advisory_line_count_100\t%s\n' 7

    printf 'sentinel_present\t%s\n' 'yes'
}

actual() {
    # Force the coloured path so the glyph-severed-escape check actually
    # exercises status_render's SGR wrapping; scoped to this subshell only
    # (run.sh captures actual() via command substitution), so nothing leaks
    # to later cases.
    unset NO_COLOR

    local out_generous
    out_generous=$(_ri_render "$_ri_width_generous" "$_ri_lines_generous")

    printf 'generous_line_count\t%s\n' "$(printf '%s\n' "$out_generous" | grep -c .)"

    local line1 line2 line3 line4 line5 line6 line7
    line1=$(_ri_line "$out_generous" 1)
    line2=$(_ri_line "$out_generous" 2)
    line3=$(_ri_line "$out_generous" 3)
    line4=$(_ri_line "$out_generous" 4)
    line5=$(_ri_line "$out_generous" 5)
    line6=$(_ri_line "$out_generous" 6)
    line7=$(_ri_line "$out_generous" 7)

    if printf '%s' "$line1" | grep -qF -- "$_ri_state"; then
        printf 'generous_has_state\t%s\n' 'yes'
    else
        printf 'generous_has_state\t%s\n' 'no'
    fi
    if printf '%s' "$line1" | grep -qF -- "$_ri_duration_rendered"; then
        printf 'generous_has_duration\t%s\n' 'yes'
    else
        printf 'generous_has_duration\t%s\n' 'no'
    fi
    if printf '%s' "$line1" | grep -qF -- "$(status_render "$_ri_state")"; then
        printf 'generous_has_glyph\t%s\n' 'yes'
    else
        printf 'generous_has_glyph\t%s\n' 'no'
    fi

    if printf '%s' "$line2" | grep -qF -- "$_ri_name"; then
        printf 'generous_has_name\t%s\n' 'yes'
    else
        printf 'generous_has_name\t%s\n' 'no'
    fi

    if printf '%s' "$line3" | grep -qF -- "$_ri_session"; then
        printf 'generous_line3_has_session\t%s\n' 'yes'
    else
        printf 'generous_line3_has_session\t%s\n' 'no'
    fi
    if printf '%s' "$line3" | grep -qF -- "$_ri_window"; then
        printf 'generous_line3_has_window\t%s\n' 'yes'
    else
        printf 'generous_line3_has_window\t%s\n' 'no'
    fi
    if printf '%s' "$line3" | grep -qF -- "$_ri_pane"; then
        printf 'generous_line3_has_pane\t%s\n' 'yes'
    else
        printf 'generous_line3_has_pane\t%s\n' 'no'
    fi

    if printf '%s' "$line4" | grep -qF -- "$_ri_path"; then
        printf 'generous_has_path\t%s\n' 'yes'
    else
        printf 'generous_has_path\t%s\n' 'no'
    fi
    if printf '%s' "$line5" | grep -qF -- "$_ri_title"; then
        printf 'generous_has_title\t%s\n' 'yes'
    else
        printf 'generous_has_title\t%s\n' 'no'
    fi
    if printf '%s' "$line6" | grep -qF -- "$_ri_git_branch"; then
        printf 'generous_has_branch\t%s\n' 'yes'
    else
        printf 'generous_has_branch\t%s\n' 'no'
    fi
    if printf '%s' "$line6" | grep -qF -- "$_ri_git_dirty_word"; then
        printf 'generous_line6_has_dirty\t%s\n' 'yes'
    else
        printf 'generous_line6_has_dirty\t%s\n' 'no'
    fi

    local out_clean line6_clean
    out_clean=$(render_info "$_ri_width_generous" "$_ri_lines_generous" \
        "$_ri_name" "$_ri_session" "$_ri_window" "$_ri_pane" "$_ri_path" \
        "$_ri_title" "$_ri_state" "$_ri_duration_seconds" "$_ri_git_branch" \
        "$_ri_git_clean" "$_ri_pid" "$_ri_command")
    line6_clean=$(_ri_line "$out_clean" 6)
    if printf '%s' "$line6_clean" | grep -qF -- "$_ri_git_clean_word"; then
        printf 'generous_line6_has_clean\t%s\n' 'yes'
    else
        printf 'generous_line6_has_clean\t%s\n' 'no'
    fi

    if printf '%s' "$line7" | grep -qF -- "$_ri_pid"; then
        printf 'generous_has_pid\t%s\n' 'yes'
    else
        printf 'generous_has_pid\t%s\n' 'no'
    fi
    if printf '%s' "$line7" | grep -qF -- "$_ri_command"; then
        printf 'generous_has_command\t%s\n' 'yes'
    else
        printf 'generous_has_command\t%s\n' 'no'
    fi

    local out_narrow n_line1 n_line4 n_line5 n_line6 n_line7
    out_narrow=$(_ri_render "$_ri_width_narrow" "$_ri_lines_narrow")
    n_line1=$(_ri_line "$out_narrow" 1)
    n_line4=$(_ri_line "$out_narrow" 4)
    n_line5=$(_ri_line "$out_narrow" 5)
    n_line6=$(_ri_line "$out_narrow" 6)
    n_line7=$(_ri_line "$out_narrow" 7)

    if printf '%s' "$n_line4" | grep -qF -- "$_ri_path"; then
        printf 'narrow_path_full_absent\t%s\n' 'no'
    else
        printf 'narrow_path_full_absent\t%s\n' 'yes'
    fi
    if printf '%s' "$n_line4" | grep -qF -- "$_ri_path_final"; then
        printf 'narrow_path_final_present\t%s\n' 'yes'
    else
        printf 'narrow_path_final_present\t%s\n' 'no'
    fi

    if printf '%s' "$n_line5" | grep -qF -- "$_ri_title"; then
        printf 'narrow_title_full_absent\t%s\n' 'no'
    else
        printf 'narrow_title_full_absent\t%s\n' 'yes'
    fi
    if printf '%s' "$n_line5" | grep -qF -- "$_ri_title_prefix"; then
        printf 'narrow_title_prefix_present\t%s\n' 'yes'
    else
        printf 'narrow_title_prefix_present\t%s\n' 'no'
    fi

    if printf '%s' "$n_line6" | grep -qF -- "$_ri_git_branch"; then
        printf 'narrow_branch_full_absent\t%s\n' 'no'
    else
        printf 'narrow_branch_full_absent\t%s\n' 'yes'
    fi
    if printf '%s' "$n_line6" | grep -qF -- "$_ri_git_branch_prefix"; then
        printf 'narrow_branch_prefix_present\t%s\n' 'yes'
    else
        printf 'narrow_branch_prefix_present\t%s\n' 'no'
    fi

    if printf '%s' "$n_line7" | grep -qF -- "$_ri_command"; then
        printf 'narrow_command_full_absent\t%s\n' 'no'
    else
        printf 'narrow_command_full_absent\t%s\n' 'yes'
    fi
    if printf '%s' "$n_line7" | grep -qF -- "$_ri_command_prefix"; then
        printf 'narrow_command_prefix_present\t%s\n' 'yes'
    else
        printf 'narrow_command_prefix_present\t%s\n' 'no'
    fi

    printf 'narrow_line1_width\t%s\n' "$(_ri_visible_width "$n_line1")"
    printf 'narrow_line4_width\t%s\n' "$(_ri_visible_width "$n_line4")"

    local out_vnarrow v_line1
    out_vnarrow=$(_ri_render "$_ri_width_very_narrow" "$_ri_lines_narrow")
    v_line1=$(_ri_line "$out_vnarrow" 1)

    printf 'vnarrow_line1_width\t%s\n' "$(_ri_visible_width "$v_line1")"
    printf 'vnarrow_line1_no_severed_escape\t%s\n' "$(_ri_no_severed_escape "$v_line1")"
    printf 'vnarrow_line1_styling_closed\t%s\n' "$(_ri_styling_closed "$v_line1")"

    local out_lines1 out_lines100
    out_lines1=$(_ri_render "$_ri_width_generous" 1)
    out_lines100=$(_ri_render "$_ri_width_generous" 100)

    printf 'lines_advisory_line_count_1\t%s\n' "$(printf '%s\n' "$out_lines1" | grep -c .)"
    printf 'lines_advisory_line_count_100\t%s\n' "$(printf '%s\n' "$out_lines100" | grep -c .)"

    local out_sentinel line6_sentinel
    out_sentinel=$(render_info "$_ri_width_generous" "$_ri_lines_generous" \
        "$_ri_name" "$_ri_session" "$_ri_window" "$_ri_pane" "$_ri_path" \
        "$_ri_title" "$_ri_state" "$_ri_duration_seconds" 'not available' \
        '' "$_ri_pid" "$_ri_command")
    line6_sentinel=$(_ri_line "$out_sentinel" 6)
    if printf '%s' "$line6_sentinel" | grep -qF -- 'not available'; then
        printf 'sentinel_present\t%s\n' 'yes'
    else
        printf 'sentinel_present\t%s\n' 'no'
    fi
}
