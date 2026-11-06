#!/usr/bin/env bash
# RED test: render_display shows the PROJECT as the row's main label.
# Derivation: git repository root name containing the path; else the last
# component of the path (trailing slash tolerated). The session name is never
# shown, even when it equals the project name; an empty path yields a
# glyph-only row. Asserted through render_display only. Uses a throwaway git
# repo and a throwaway plain dir (both removed on exit, even on failure).
# Never touches tmux or fzf.
#
# 2026-11 (owner-approved edit, sidebar row format change): previously the
# project was a dimmed label AFTER the session name and omitted when equal to
# it. Now it replaces the session name. The derivation rules (repo root from
# a subdirectory, own name outside git, trailing slash, no full path or title
# in the row) are unchanged; the repo lives on an explicit branch so the
# (dimmed) branch text that now follows the project cannot be mistaken for it.

_pld_strip() {
    local esc
    esc=$(printf '\033')
    printf '%s' "$1" | sed "s/${esc}\[[0-9;]*m//g"
}

# _pld_vis SESSION PATH — stripped display field, width 60.
_pld_vis() {
    local row out
    row=$(printf '%%60\tworking\tclaude\t%s\t1:agent\t1\tsome title\t%s\n' "$1" "$2")
    out=$(printf '%s\n' "$row" | NO_COLOR='' render_display 60)
    _pld_strip "$(printf '%s' "$out" | awk -F'\t' '{print $2}')"
}

# _pld_has TEXT WORD — yes when WORD occurs in TEXT.
_pld_has() {
    case "$1" in *"$2"*) printf 'yes' ;; *) printf 'no' ;; esac
}

expected() {
    printf 'git_root_from_subdir\t%s\n' yes
    printf 'git_root_from_root\t%s\n' yes
    printf 'git_subdir_name_not_used\t%s\n' no
    printf 'plain_dir_basename\t%s\n' yes
    printf 'plain_dir_trailing_slash\t%s\n' yes
    printf 'session_not_shown_git\t%s\n' no
    printf 'session_not_shown_plain\t%s\n' no
    printf 'empty_path_glyph_only\t%s\n' yes
    printf 'project_equal_session_shown_once_git\t%s\n' 1
    printf 'project_equal_session_shown_once_plain\t%s\n' 1
    printf 'full_path_not_shown\t%s\n' yes
    printf 'title_not_shown\t%s\n' yes
}

actual() {
    unset NO_COLOR
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    local repo plain out glyph
    _pld_tmp=$(mktemp -d) || return 1
    trap 'rm -rf "$_pld_tmp"' EXIT
    local tmp=$_pld_tmp
    repo="$tmp/gitproj-label"
    plain="$tmp/plainproj-label"
    mkdir -p "$repo/src/zq-leafdir" "$plain/sub"
    git init -q -b trunk-x "$repo" >/dev/null 2>&1
    glyph=$(_tmuxai_status_glyph_plain working)

    out=$(_pld_vis sess-one "$repo/src/zq-leafdir")
    printf 'git_root_from_subdir\t%s\n' "$(_pld_has "$out" gitproj-label)"
    out=$(_pld_vis sess-one "$repo")
    printf 'git_root_from_root\t%s\n' "$(_pld_has "$out" gitproj-label)"
    out=$(_pld_vis sess-one "$repo/src/zq-leafdir")
    printf 'git_subdir_name_not_used\t%s\n' "$(_pld_has "$out" zq-leafdir)"

    out=$(_pld_vis sess-one "$plain")
    printf 'plain_dir_basename\t%s\n' "$(_pld_has "$out" plainproj-label)"
    out=$(_pld_vis sess-one "$plain/")
    printf 'plain_dir_trailing_slash\t%s\n' "$(_pld_has "$out" plainproj-label)"

    out=$(_pld_vis sess-one "$repo")
    printf 'session_not_shown_git\t%s\n' "$(_pld_has "$out" sess-one)"
    out=$(_pld_vis sess-one "$plain")
    printf 'session_not_shown_plain\t%s\n' "$(_pld_has "$out" sess-one)"

    out=$(_pld_vis sess-one "")
    if [ "$(printf '%s' "$out" | sed 's/[[:space:]]*$//')" = "$glyph" ]; then
        printf 'empty_path_glyph_only\t%s\n' yes
    else
        printf 'empty_path_glyph_only\t%s\n' "no ($out)"
    fi

    # Project equal to the session name: still shown, exactly once.
    out=$(_pld_vis gitproj-label "$repo/src")
    printf 'project_equal_session_shown_once_git\t%s\n' "$(printf '%s' "$out" | grep -o 'gitproj-label' | wc -l)"
    out=$(_pld_vis plainproj-label "$plain")
    printf 'project_equal_session_shown_once_plain\t%s\n' "$(printf '%s' "$out" | grep -o 'plainproj-label' | wc -l)"

    out=$(_pld_vis sess-one "$repo/src/zq-leafdir")
    case "$out" in *"$tmp"* | */src/*) printf 'full_path_not_shown\tno\n' ;; *) printf 'full_path_not_shown\tyes\n' ;; esac
    case "$out" in *"some title"*) printf 'title_not_shown\tno\n' ;; *) printf 'title_not_shown\tyes\n' ;; esac
}
