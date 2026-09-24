#!/usr/bin/env bash
# tests/cases/preview-git-memo-stale-across-directory-change.sh —
# regression test for a now-fixed defect in scripts/preview.sh's memoized
# git lookup (see that script's own "T020"/"Memoized Git Lookup" comment
# block, and its current `if [ "$_tmuxai_memo_path" != "$path" ]` gate).
#
# THE DEFECT (fixed; this file guards against its reintroduction): the memo
# file (git-status.tsv) holds exactly one line, and the gate that decides
# whether to re-run `git status` used to compare only the PANE REFERENCE
# ($pane_ref, e.g. "%1") the memo was last written for — held in a field
# this script's own comment used to call `$_tmuxai_memo_pane_ref` — against
# the pane reference of the current call. A pane reference does not
# identify a directory — the very same pane can report a different
# #{pane_current_path} across two invocations of this script simply
# because the program running inside it changed directory, and nothing in
# a pane-reference-keyed memo, or in a gate that reads it that way,
# distinguishes one directory from another. So a second invocation for the
# SAME pane, now sitting in a DIFFERENT directory, saw the stored pane
# reference equal the current one, skipped the git lookup entirely, and
# served the previous directory's branch and dirty state as though they
# belonged to the current one (scenario 1 below). The same pane-reference
# keying also meant a memo file left over from BEFORE this fix — written
# in that old shape, first field a pane reference rather than a path —
# could be read back and, under a gate that still compared pane references,
# wrongly treated as a match the moment the pane reference recurred, with
# nothing to invalidate it between one opening of the popup and the next
# (scenario 2 below).
#
# THE FIX (already applied, current source): the memo is now keyed on
# `$path` instead of `$pane_ref`. A directory change under an unchanged
# pane now correctly invalidates the memo (scenario 1), and a memo written
# by the pre-fix, pane-reference-keyed format is safely treated as "no memo
# yet" rather than misread as a match, since a pane reference like "%2" can
# never equal a real filesystem path (scenario 2) — exactly as
# scripts/preview.sh's own gate comment documents.
#
# THIS TEST proves the user-visible symptom directly, by what
# scripts/preview.sh actually renders, not by inspecting its source text.
# Two scenarios, both using the SAME pane reference throughout, so that a
# reintroduction of pane-reference keying — rather than merely "a different
# pane wasn't found in the memo yet" — is specifically what each would
# catch:
#
#   1. directory_change_shows_current_branch — two back-to-back
#      invocations for pane reference "%1", sharing the same cache
#      directory (so the second invocation can actually see the first
#      one's memo). The first invocation's reported path is a repository
#      on branch "topic-alpha"; the second, for the identical pane
#      reference, reports a DIFFERENT repository, on branch "topic-beta" —
#      modelling the same pane having `cd`d elsewhere between the two
#      openings of the preview. The correct branch for the second
#      invocation's own rendered output is "topic-beta"; a pane-reference-
#      keyed gate, blind to the directory itself, would instead reuse
#      "topic-alpha".
#
#   2. stale_session_memo_shows_current_branch — a single invocation for
#      pane reference "%2", against a fresh cache directory pre-seeded with
#      a git-status.tsv memo line in the OLD, pre-fix shape: first field a
#      PANE REFERENCE ("%2", matching this invocation's own pane_ref)
#      rather than a directory path, as if left behind by a popup session
#      that ran before the path-keying fix, back when the reported
#      repository was on branch "topic-alpha". The repository has since
#      moved on to branch "topic-gamma", the branch on disk right now. The
#      correct rendered branch is "topic-gamma", reached only because the
#      current path-keyed gate cannot match "%2" against a real directory
#      path and so correctly treats the legacy-shaped memo as no memo at
#      all; a pane-reference-keyed gate would instead match "%2" against
#      "%2" and wrongly surface the memo's stale "topic-alpha".
#
# Branch names are chosen pairwise non-overlapping (no one name is a
# substring of another), the same discipline
# tests/cases/render-info.sh (existing, unmodified by this file) already
# uses for its own field fixtures, so a plain substring check against the
# rendered output can never be satisfied by the wrong branch's text.
#
# TMUX: as with tests/cases/preview-fsmonitor-hook-not-executed.sh (an
# existing test file, not modified by this one, whose PATH-shim idiom this
# case follows), no tmux server is ever started or reachable, isolated or
# otherwise — the project forbids both starting one that could reach the
# owner's live session and attaching to one. A throwaway, executable
# `tmux` shim is placed first on PATH for the duration of each invocation,
# standing in only for the slice of tmux behaviour scripts/preview.sh
# depends on to reach its git call and render its output: `display-message`
# for the seven-field pane metadata line (path taken from
# $TMUXAI_TEST_PATH, read at call time) and for `#{pane_height}`, and
# `capture-pane` for pane content (a fixed, harmless line — its content is
# irrelevant to this defect, it only needs to exist so
# scripts/preview.sh never treats the pane as gone). This lets
# scripts/preview.sh's real, unmodified git-memo path, and its real,
# unmodified `git` invocation, run for real against real git repositories
# this case builds, with no tmux server started or reachable anywhere.
#
# ISOLATION: every path this case creates or touches — the fake `tmux`
# binary, both real git repositories, and both cache directories
# scripts/preview.sh writes into via $XDG_CACHE_HOME — lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual(),
# the same pattern tests/cases/preview-fsmonitor-hook-not-executed.sh and
# tests/cases/write-cache-atomic.sh already use, so cleanup happens even if
# an assertion fails. $XDG_CACHE_HOME is overridden for every invocation
# (never the real user cache directory), and git identity is set
# repository-LOCAL only (never global or system config), so this case
# never reads or writes anything under the user's actual $HOME. No fixture
# value here is a real client name, project name or home path.

# _pgm_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# identical in shape to tests/cases/preview-fsmonitor-hook-not-executed.sh's
# own (not shared code — each test case file is sourced and must stand on
# its own — but the same idiom): `display-message` answers the seven-field
# pane metadata line (path from $TMUXAI_TEST_PATH) or `#{pane_height}`
# (a fixed, arbitrary value; this defect does not depend on it), and
# `capture-pane` answers one fixed, harmless line of pane content. Never
# starts any real tmux process or server.
_pgm_make_fake_tmux() {
    local dir="$1"
    cat >"$dir/tmux" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
    display-message)
        fmt="${*: -1}"
        if [ "$fmt" = '#{pane_height}' ]; then
            printf '%s\n' 24
        else
            printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \
                'sess' '0:win' '0' "$TMUXAI_TEST_PATH" 'title' 'bash' '12345'
        fi
        ;;
    capture-pane)
        printf '%s\n' 'sample pane output'
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pgm_make_repo DIR BRANCH — a real, throwaway git repository on DIR,
# checked out to BRANCH, with one commit so `git status --porcelain
# --branch`'s header reads plainly as "## BRANCH" (no "No commits yet on
# ..." phrasing, no upstream-tracking suffix). Identity is set
# repository-LOCAL only, never global or system config.
_pgm_make_repo() {
    local dir="$1" branch="$2"
    git init -q "$dir"
    git -C "$dir" checkout -q -b "$branch"
    git -C "$dir" config user.email 'tmuxai-test@example.invalid'
    git -C "$dir" config user.name 'tmuxai test'
    printf 'content\n' >"$dir/file.txt"
    git -C "$dir" add file.txt
    git -C "$dir" commit -q -m 'initial commit'
}

# _pgm_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, and CACHE_DIR as $XDG_CACHE_HOME. Writes the
# rendered output to standard output.
_pgm_run() {
    local repo_root="$1" fake_bin="$2" target_path="$3" cache_dir="$4" \
        pane_ref="$5"

    mkdir -p "$cache_dir"

    (
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" "$pane_ref" 2>/dev/null
    )
}

expected() {
    printf 'directory_change_shows_current_branch\t%s\n' 'yes'
    printf 'stale_session_memo_shows_current_branch\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin
    fake_bin="$scratch/fake-bin"
    mkdir -p "$fake_bin"
    _pgm_make_fake_tmux "$fake_bin"

    # --- Scenario 1: same pane reference, directory changes between two
    # openings of the popup. ---
    local repo_alpha repo_beta cache1 out1 out2 result1
    repo_alpha="$scratch/repo-alpha"
    repo_beta="$scratch/repo-beta"
    cache1="$scratch/cache-1"
    _pgm_make_repo "$repo_alpha" 'topic-alpha'
    _pgm_make_repo "$repo_beta" 'topic-beta'

    out1=$(_pgm_run "$repo_root" "$fake_bin" "$repo_alpha" "$cache1" '%1')
    out2=$(_pgm_run "$repo_root" "$fake_bin" "$repo_beta" "$cache1" '%1')

    if printf '%s\n' "$out2" | grep -qF 'topic-beta'; then
        result1='yes'
    else
        result1='no'
    fi
    printf 'directory_change_shows_current_branch\t%s\n' "$result1"

    # --- Scenario 2: a fresh open of the popup finds a memo file left
    # behind by a session that predates the path-keying fix, keyed the OLD
    # way (first field a pane reference, not a directory path). ---
    local repo_gamma cache2 memo_dir out3 result2
    repo_gamma="$scratch/repo-gamma"
    cache2="$scratch/cache-2"
    memo_dir="$cache2/tmuxai"
    mkdir -p "$memo_dir"

    # The repository as it exists NOW, on disk: branch "topic-gamma".
    _pgm_make_repo "$repo_gamma" 'topic-gamma'

    # A memo as if written by a PRE-FIX session (back when this same
    # repository was on branch "topic-alpha") in the OLD pane_ref\tbranch\t
    # dirty shape — "%2" in the first field, matching this scenario's own
    # pane_ref below, rather than a directory path. scripts/preview.sh
    # itself no longer ever writes this shape (it writes $path\tbranch\t
    # dirty now); this line models one left over from before the fix.
    printf '%%2\ttopic-alpha\t0\n' >"$memo_dir/git-status.tsv"

    out3=$(_pgm_run "$repo_root" "$fake_bin" "$repo_gamma" "$cache2" '%2')

    if printf '%s\n' "$out3" | grep -qF 'topic-gamma'; then
        result2='yes'
    else
        result2='no'
    fi
    printf 'stale_session_memo_shows_current_branch\t%s\n' "$result2"
}
