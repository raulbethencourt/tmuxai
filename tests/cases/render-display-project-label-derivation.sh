#!/usr/bin/env bash
# RED test: render_display appends a dimmed project label (eighth row field).
# Derivation: git repository root name containing the path; else the last
# component of the path (trailing slash tolerated); empty path = no label;
# label omitted when equal to the session name. Asserted through
# render_display only. Uses a throwaway git repo and a throwaway plain dir
# (both removed on exit, even on failure). Never touches tmux or fzf.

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

# _pld_has TEXT WORD — yes when WORD occurs in TEXT after the session name.
_pld_after_session_has() {
    local text="$1" session="$2" word="$3" rest
    rest="${text#*"$session"}"
    case "$rest" in *"$word"*) printf 'yes' ;; *) printf 'no' ;; esac
}

expected() {
    printf 'git_root_from_subdir\t%s\n' yes
    printf 'git_root_from_root\t%s\n' yes
    printf 'git_subdir_name_not_used\t%s\n' no
    printf 'plain_dir_basename\t%s\n' yes
    printf 'plain_dir_trailing_slash\t%s\n' yes
    printf 'empty_path_no_label\t%s\n' yes
    printf 'label_equal_session_omitted_git\t%s\n' 1
    printf 'label_equal_session_omitted_plain\t%s\n' 1
    printf 'full_path_not_shown\t%s\n' yes
    printf 'title_not_shown\t%s\n' yes
}

actual() {
    unset NO_COLOR
    local repo plain out
    _pld_tmp=$(mktemp -d) || return 1
    trap 'rm -rf "$_pld_tmp"' EXIT
    local tmp=$_pld_tmp
    repo="$tmp/gitproj-label"
    plain="$tmp/plainproj-label"
    mkdir -p "$repo/src/deep/er" "$plain/sub"
    GIT_CONFIG_GLOBAL=/dev/null git init -q "$repo" >/dev/null 2>&1

    out=$(_pld_vis sess-one "$repo/src/deep/er")
    printf 'git_root_from_subdir\t%s\n' "$(_pld_after_session_has "$out" sess-one gitproj-label)"
    out=$(_pld_vis sess-one "$repo")
    printf 'git_root_from_root\t%s\n' "$(_pld_after_session_has "$out" sess-one gitproj-label)"
    out=$(_pld_vis sess-one "$repo/src/deep/er")
    printf 'git_subdir_name_not_used\t%s\n' "$(_pld_after_session_has "$out" sess-one er)"

    out=$(_pld_vis sess-one "$plain")
    printf 'plain_dir_basename\t%s\n' "$(_pld_after_session_has "$out" sess-one plainproj-label)"
    out=$(_pld_vis sess-one "$plain/")
    printf 'plain_dir_trailing_slash\t%s\n' "$(_pld_after_session_has "$out" sess-one plainproj-label)"

    out=$(_pld_vis sess-one "")
    if [ "$(printf '%s' "$out" | sed 's/[[:space:]]*$//')" = "$(printf '%s' "$out" | sed 's/[[:space:]]*$//' | cut -c1-$((2 + 8)))" ] \
        && [ "$(printf '%s' "$out" | sed 's/[[:space:]]*$//' | wc -m)" -eq 10 ]; then
        printf 'empty_path_no_label\t%s\n' yes
    else
        printf 'empty_path_no_label\t%s\n' no
    fi

    # Label equal to the session name: the name appears exactly once.
    out=$(_pld_vis gitproj-label "$repo/src")
    printf 'label_equal_session_omitted_git\t%s\n' "$(printf '%s' "$out" | grep -o 'gitproj-label' | wc -l)"
    out=$(_pld_vis plainproj-label "$plain")
    printf 'label_equal_session_omitted_plain\t%s\n' "$(printf '%s' "$out" | grep -o 'plainproj-label' | wc -l)"

    out=$(_pld_vis sess-one "$repo/src/deep/er")
    case "$out" in *"$tmp"* | */src/deep*) printf 'full_path_not_shown\tno\n' ;; *) printf 'full_path_not_shown\tyes\n' ;; esac
    case "$out" in *"some title"*) printf 'title_not_shown\tno\n' ;; *) printf 'title_not_shown\tyes\n' ;; esac
}
