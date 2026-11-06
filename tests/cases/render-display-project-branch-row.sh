#!/usr/bin/env bash
# RED test: the sidebar row format "<glyph> <project> [<branch>]".
#
#   - The tmux session name never appears in the row.
#   - The main (undimmed) label is the project: git root basename when the
#     pane path is inside a git repository, else the path's own last component.
#   - Inside a git repository the current branch follows, dimmed with the same
#     SGR the project label used before this change (_tmuxai_status_sgr[done]).
#     A detached HEAD shows a short commit hash instead. Outside git there is
#     no branch part.
#   - Width: the glyph is reserved first, then the project (elide_end down to
#     nothing), the branch only gets what is left after the project, a
#     separating space, and is elided at its end (ellipsis per locale) or
#     dropped when there is no room. The visible width is exact at every width.
#   - A hostile branch name never reaches the output raw (no escape bytes, no
#     command execution), and a repository whose HEAD file is garbage cannot
#     break the two-field, one-line, exact-width row shape.
#
# Everything is asserted through render_display. The repositories are real,
# live in one throwaway directory and are removed on exit, even on failure.
#
# Open design points this test assumes an answer for (see the hand-off
# report): a branch with room 1..3 cells is not asserted on (shown elided or
# dropped are both fine); an empty path yields a glyph-only row.

_pb_esc=$(printf '\033')
_pb_session='zz-hidden-session'

_pb_strip() { printf '%s' "$1" | sed "s/${_pb_esc}\[[0-9;]*m//g"; }
_pb_trim() { printf '%s' "$1" | sed 's/[[:space:]]*$//'; }

# _pb_disp WIDTH PATH — display field (column 2) for one working-state row.
_pb_disp() {
    printf '%%61\tworking\tclaude\t%s\t1:agent\t1\tsome title\t%s\n' "$_pb_session" "$2" |
        render_display "$1" | cut -f2
}

# _pb_plain WIDTH PATH — the display with SGR removed and trailing blanks trimmed.
_pb_plain() { _pb_trim "$(_pb_strip "$(_pb_disp "$1" "$2")")"; }

# _pb_vis WIDTH PATH — visible width (SGR removed, padding kept).
_pb_vis() {
    local s
    s=$(_pb_strip "$(_pb_disp "$1" "$2")")
    printf '%s' "${#s}"
}

_pb_mkrepo() { # DIR BRANCH
    mkdir -p -- "$1"
    git init -q -b "$2" -- "$1" >/dev/null 2>&1
    git -C "$1" -c user.name=t -c user.email=t@example.invalid \
        commit -q --allow-empty -m init >/dev/null 2>&1
}

# _pb_kv KEY CMD... — one "KEY<TAB>yes|no" line from CMD's exit status.
_pb_kv() {
    local key="$1"
    shift
    if "$@"; then printf '%s\tyes\n' "$key"; else printf '%s\tno\n' "$key"; fi
}

# _pb_props WIDTH PATH — "yes" when the output is exactly one line, two
# fields, pane_ref intact, exact visible width and no escape/C1 byte survives
# once complete SGR sequences are removed.
_pb_props() {
    local width="$1" out line stripped
    out=$(printf '%%61\tworking\tclaude\t%s\t1:agent\t1\ttitle\t%s\n' "$_pb_session" "$2" | render_display "$width")
    line=$(printf '%s\n' "$out" | head -n 1)
    stripped=$(_pb_strip "$(printf '%s' "$line" | cut -f2)")
    [ "$(printf '%s\n' "$out" | grep -c '')" = 1 ] || { printf 'lines'; return; }
    [ "$(printf '%s' "$line" | awk -F'\t' '{print NF}')" = 2 ] || { printf 'fields'; return; }
    [ "$(printf '%s' "$line" | cut -f1)" = '%61' ] || { printf 'ref'; return; }
    [ "${#stripped}" = "$width" ] || { printf 'width=%s' "${#stripped}"; return; }
    if printf '%s' "$stripped" | grep -qF -- "$_pb_esc"; then printf 'escape'; return; fi
    if printf '%s' "$stripped" | LC_ALL=C grep -q $'\x9b'; then printf 'c1'; return; fi
    printf yes
}

expected() {
    local w
    printf 'named_row_exact\tyes\n'
    printf 'named_row_from_repo_root\tyes\n'
    printf 'named_branch_dimmed_project_plain\tyes\n'
    printf 'named_session_absent\tyes\n'
    printf 'no_color_exact\tyes\n'
    printf 'no_color_no_escape\tyes\n'
    printf 'detached_hash_shown\tyes\n'
    printf 'detached_no_head_word\tyes\n'
    printf 'detached_dimmed\tyes\n'
    printf 'nongit_exact\tyes\n'
    printf 'nongit_no_dim\tyes\n'
    printf 'nongit_session_absent\tyes\n'
    printf 'empty_path_glyph_only\tyes\n'
    for w in $(seq 1 30); do printf 'width_%s\tok\n' "$w"; done
    printf 'c_locale_width_21\tok\n'
    printf 'c_locale_width_30\tok\n'
    printf 'very_long_branch_width_40\tyes\n'
    printf 'very_long_branch_ends_elided\tyes\n'
    printf 'nasty_branch_literal\tyes\n'
    printf 'nasty_branch_no_command_run\tyes\n'
    printf 'nasty_branch_props\tyes\n'
    printf 'c1_branch_c_locale_props\tyes\n'
    printf 'garbage_head_props_wide\tyes\n'
    printf 'garbage_head_props_narrow\tyes\n'
    printf 'garbage_head_project_shown\tyes\n'
}

actual() {
    unset NO_COLOR
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    local tmp glyph glyph_styled sgr disp raw rest hash w
    tmp=$(mktemp -d) || return 1
    # shellcheck disable=SC2064
    trap "rm -rf -- '$tmp'" EXIT

    glyph=$(_tmuxai_status_glyph_plain working)
    glyph_styled=$(status_render working)
    sgr="${_pb_esc}[${_tmuxai_status_sgr[done]}m"

    # --- named branch --------------------------------------------------------
    _pb_mkrepo "$tmp/projalpha" feature-x
    mkdir -p "$tmp/projalpha/src/deep"
    _pb_kv named_row_exact test "$(_pb_plain 80 "$tmp/projalpha/src/deep")" = "$glyph projalpha feature-x"
    _pb_kv named_row_from_repo_root test "$(_pb_plain 80 "$tmp/projalpha")" = "$glyph projalpha feature-x"

    raw=$(_pb_disp 80 "$tmp/projalpha")
    # project undimmed, branch wrapped by the dim SGR + reset; padding may sit
    # inside or outside the wrapper, so compare with blanks removed.
    rest="${raw#"$glyph_styled projalpha $sgr"}"
    if [ "$rest" != "$raw" ] && [ "${rest// /}" = "feature-x${_pb_esc}[0m" ]; then
        printf 'named_branch_dimmed_project_plain\tyes\n'
    else
        printf 'named_branch_dimmed_project_plain\tno\n'
    fi
    case "$(_pb_strip "$raw")" in *"$_pb_session"*) printf 'named_session_absent\tno\n' ;; *) printf 'named_session_absent\tyes\n' ;; esac

    disp=$(printf '%%61\tworking\tclaude\ts\t1:a\t1\tt\t%s\n' "$tmp/projalpha" | NO_COLOR=1 render_display 80 | cut -f2)
    _pb_kv no_color_exact test "$(_pb_trim "$disp")" = "$glyph projalpha feature-x"
    case "$disp" in *"$_pb_esc"*) printf 'no_color_no_escape\tno\n' ;; *) printf 'no_color_no_escape\tyes\n' ;; esac

    # --- detached HEAD -------------------------------------------------------
    _pb_mkrepo "$tmp/projdet" side
    git -C "$tmp/projdet" checkout -q --detach >/dev/null 2>&1
    hash=$(git -C "$tmp/projdet" rev-parse HEAD)
    raw=$(_pb_disp 80 "$tmp/projdet")
    disp=$(_pb_trim "$(_pb_strip "$raw")")
    rest="${disp#"$glyph projdet "}"
    if [ "$rest" != "$disp" ] && [ "${#rest}" -ge 7 ] && [ "${#rest}" -le 12 ] \
        && case "$hash" in "$rest"*) true ;; *) false ;; esac; then
        printf 'detached_hash_shown\tyes\n'
    else
        printf 'detached_hash_shown\tno (%s)\n' "$disp"
    fi
    case "$disp" in *HEAD* | *detached*) printf 'detached_no_head_word\tno\n' ;; *) printf 'detached_no_head_word\tyes\n' ;; esac
    case "$raw" in *"$sgr${rest}"*) printf 'detached_dimmed\tyes\n' ;; *) printf 'detached_dimmed\tno\n' ;; esac

    # --- not in git ----------------------------------------------------------
    mkdir -p "$tmp/plainproj"
    _pb_kv nongit_exact test "$(_pb_plain 80 "$tmp/plainproj")" = "$glyph plainproj"
    raw=$(_pb_disp 80 "$tmp/plainproj")
    rest="${raw#"$glyph_styled"}"
    case "$rest" in *"$_pb_esc"*) printf 'nongit_no_dim\tno\n' ;; *) printf 'nongit_no_dim\tyes\n' ;; esac
    case "$(_pb_strip "$raw")" in *"$_pb_session"*) printf 'nongit_session_absent\tno\n' ;; *) printf 'nongit_session_absent\tyes\n' ;; esac
    _pb_kv empty_path_glyph_only test "$(_pb_plain 40 "")" = "$glyph"

    # --- width fitting: project 8 cells, branch 19 cells ----------------------
    _pb_mkrepo "$tmp/projlong" feature-branch-long
    local proj=projlong branch=feature-branch-long proj_room branch_room want got ok
    for w in $(seq 1 30); do
        proj_room=$((w - 2))
        [ "$proj_room" -lt 0 ] && proj_room=0
        got=$(_pb_plain "$w" "$tmp/projlong")
        ok=ok
        [ "$(_pb_vis "$w" "$tmp/projlong")" = "$w" ] || ok="bad-visible-width"
        if [ "$proj_room" -lt "${#proj}" ]; then
            want="$glyph $(elide_end "$proj" "$proj_room")"
            want=$(_pb_trim "${want:0:w}")
            [ "$got" = "$want" ] || ok="bad-project-not-priority(got:$got)"
        else
            branch_room=$((proj_room - ${#proj} - 1))
            if [ "$branch_room" -le 0 ]; then
                [ "$got" = "$glyph $proj" ] || ok="bad-branch-not-dropped(got:$got)"
            elif [ "$branch_room" -ge 4 ]; then
                want="$glyph $proj $(elide_end "$branch" "$branch_room")"
                [ "$got" = "$want" ] || ok="bad-branch-fit(got:$got)"
            else
                case "$got" in "$glyph $proj" | "$glyph $proj "*) ;; *) ok="bad-prefix(got:$got)" ;; esac
            fi
        fi
        printf 'width_%s\t%s\n' "$w" "$ok"
    done

    # Non-UTF-8 locale: three-cell ellipsis, same fitting rules.
    for w in 21 30; do
        ok=ok
        got=$(export LC_ALL=C; _pb_plain "$w" "$tmp/projlong")
        want=$(export LC_ALL=C; printf '%s %s %s' "$(_tmuxai_status_glyph_plain working)" "$proj" "$(elide_end "$branch" $((w - 11)))")
        [ "$got" = "$want" ] || ok="bad(got:$got want:$want)"
        [ "$(export LC_ALL=C; _pb_vis "$w" "$tmp/projlong")" = "$w" ] || ok="bad-visible-width"
        printf 'c_locale_width_%s\t%s\n' "$w" "$ok"
    done

    # --- a very long branch name ------------------------------------------------
    local longb
    longb="b$(printf 'x%.0s' $(seq 1 200))"
    _pb_mkrepo "$tmp/projwide" "$longb"
    _pb_kv very_long_branch_width_40 test "$(_pb_vis 40 "$tmp/projwide")" = 40
    case "$(_pb_plain 40 "$tmp/projwide")" in *…) printf 'very_long_branch_ends_elided\tyes\n' ;; *) printf 'very_long_branch_ends_elided\tno\n' ;; esac

    # --- hostile branch names (valid for git) -----------------------------------
    local nasty
    nasty=$(printf 'ev31m$(touch${IFS}pwned);`id`\xe2\x80\xaerev')
    _pb_mkrepo "$tmp/projnasty" "$nasty"
    disp=$(_pb_plain 80 "$tmp/projnasty")
    case "$disp" in *'$(touch${IFS}pwned);`id`'*) printf 'nasty_branch_literal\tyes\n' ;; *) printf 'nasty_branch_literal\tno (%s)\n' "$disp" ;; esac
    if [ ! -e "$tmp/projnasty/pwned" ] && [ ! -e pwned ]; then
        printf 'nasty_branch_no_command_run\tyes\n'
    else
        printf 'nasty_branch_no_command_run\tno\n'
    fi
    printf 'nasty_branch_props\t%s\n' "$(_pb_props 80 "$tmp/projnasty")"
    _pb_mkrepo "$tmp/projc1" "$(printf 'ev\xc2\x9b31mil')"
    printf 'c1_branch_c_locale_props\t%s\n' "$(export LC_ALL=C; _pb_props 80 "$tmp/projc1")"

    # --- garbage HEAD (control bytes written straight into .git/HEAD) -----------
    _pb_mkrepo "$tmp/projcraft" main
    printf 'ref: refs/heads/evil\033[31mX\nmarker-line\tz\n' >"$tmp/projcraft/.git/HEAD"
    printf 'garbage_head_props_wide\t%s\n' "$(_pb_props 80 "$tmp/projcraft")"
    printf 'garbage_head_props_narrow\t%s\n' "$(_pb_props 14 "$tmp/projcraft")"
    case "$(_pb_plain 80 "$tmp/projcraft")" in *projcraft*) printf 'garbage_head_project_shown\tyes\n' ;; *) printf 'garbage_head_project_shown\tno\n' ;; esac

    rm -rf -- "$tmp"
    trap - EXIT
}
