#!/usr/bin/env bash
# tests/cases/preview-git-filter-detection-subtree-scope-bypass.sh —
# regression test for a now-fixed bypass of the content-filter defence in
# scripts/preview.sh's git-inspection path (see that script's
# `_tmuxai_git_has_clean_filter` function, near its "T020"/"Memoized Git
# Lookup" block, and tests/cases/preview-git-clean-filter-not-executed.sh,
# the sibling case covering the route this defence otherwise closes).
#
# THE DEFECT: `_tmuxai_git_has_clean_filter` detects a filter assignment by
# running `git -C "$path" ls-files -z | git -C "$path" check-attr --stdin -z
# filter`. When $path is a SUBDIRECTORY of a repository, `ls-files` run from
# that subdirectory lists only the paths reachable under that subtree
# (MEASURED, separately from this test) — it never lists a tracked path
# living at the repository root, or in a sibling directory, unless that path
# also happens to sit under the same subtree. The status comparison a few
# lines below, by contrast, is `git -C "$path" status --porcelain --branch`
# — an ordinary `status` call, which always refreshes and compares the
# WHOLE index, not merely the subtree $path happens to name. A repository
# can therefore assign a content filter to a tracked path OUTSIDE the pane's
# own subtree — at the repository root, or in a directory that is a sibling
# of the pane's directory rather than an ancestor or descendant of it — and
# detection, scoped only to what `ls-files` can see from $path, reports no
# filter, while the status comparison still touches (and runs the filter
# for) every tracked path in the repository, including the one outside the
# subtree that was never inspected.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: a repository with a
# nested subdirectory, a filter assigned to a tracked path at the repository
# ROOT (respectively, in a SIBLING directory of that nested subdirectory),
# whose LOCAL filter.<name>.clean names a script that leaves a marker and
# passes its input through unchanged, had that marker created by the
# identical `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C <path>
# status --porcelain --branch` invocation scripts/preview.sh makes, run with
# <path> set to the NESTED SUBDIRECTORY — even though
# `_tmuxai_git_has_clean_filter` run against that same subdirectory sees no
# filter assignment at all, for either fixture.
#
# THE FIX (implemented, scripts/preview.sh's
# _tmuxai_git_filter_scope_root): detection now covers the same scope the
# status comparison it is gating actually touches — the whole repository,
# not merely the subtree reachable from the pane's own directory. `ls-files`
# and `check-attr` are scoped from the repository's own toplevel, resolved
# via `rev-parse --show-toplevel`, rather than from $path directly. Its
# user-visible effect matches the already-fixed sibling route exactly: the
# status comparison does not run when ANY tracked path in the repository
# carries a filter assignment, regardless of where that path sits relative
# to the pane's own directory, and the rendered output still shows the
# branch while claiming neither "clean" nor "uncommitted". THIS TEST is now
# a regression guard for that fix, not a RED case awaiting it.
#
# THIS TEST proves both the absence of execution and the absence of a false
# clean claim by OBSERVABLE EFFECT, never by inspecting scripts/preview.sh's
# or scripts/lib.sh's source text: one hostile repository is built fresh in
# a scratch directory this test owns, containing a nested subdirectory (the
# pane's own reported location throughout this file), a tracked file at the
# repository ROOT, and a tracked file in a SIBLING directory of the pane's
# own subdirectory — covering both fixtures required — with the filter
# assignment moved from the root fixture to the sibling fixture between the
# two runs (a fresh commit each time, so each run's own detection call sees
# only the fixture under test), and scripts/preview.sh is then run for real,
# unmodified, against a pane whose reported working directory is the nested
# subdirectory throughout.
#
# TMUX: as with tests/cases/preview-git-clean-filter-not-executed.sh (whose
# idiom this case follows), no tmux server — not even a throwaway, isolated
# one — is ever started or reachable. A throwaway executable `tmux` shim is
# placed first on PATH for the duration of each invocation, standing in for
# the same small slice of tmux behaviour that sibling case depends on, so
# scripts/preview.sh's real, unmodified git-inspection path runs against a
# real, unmodified `git` binary and a real hostile repository.
#
# ISOLATION: every path this case creates or touches — the repository, the
# filter marker script, the marker file itself, and every cache directory
# scripts/preview.sh writes into via $XDG_CACHE_HOME (a fresh one per
# invocation) — lives under one mktemp -d scratch directory, removed via a
# RETURN trap inside actual(), the same pattern the sibling case uses, so
# cleanup happens even when an assertion fails. $XDG_CACHE_HOME is
# overridden everywhere (never the real user cache directory), and git
# identity/filter configuration is set repository-LOCAL only, never global
# or system config. No fixture value here is a real client name, project
# name or home path; the branch name is chosen not to contain the words
# "clean" or "uncommitted" themselves, so a substring check can never be
# satisfied by the wrong text.

# _pfds_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# identical in shape to the sibling case's own (each test case file stands
# on its own; this is not shared code). Never starts any real tmux process
# or server.
_pfds_make_fake_tmux() {
    local dir="$1"
    cat >"$dir/tmux" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
    display-message)
        fmt="${*: -1}"
        if [ "$fmt" = '#{pane_height}' ]; then
            printf '%s\n' 40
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

# _pfds_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, and a scratch CACHE_DIR so nothing is written
# under the real user cache directory. Writes the rendered output to
# standard output (stderr discarded, matching the sibling case).
_pfds_run() {
    local repo_root="$1" fake_bin="$2" target_path="$3" cache_dir="$4" \
        pane_ref="$5"

    mkdir -p "$cache_dir"

    (
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        NO_COLOR=1
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME NO_COLOR
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" "$pane_ref" 2>/dev/null
    )
}

expected() {
    printf 'root_filtered_file_not_executed_from_subdir_pane\t%s\n' 'yes'
    printf 'root_filtered_shows_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
    printf 'sibling_filtered_file_not_executed_from_subdir_pane\t%s\n' 'yes'
    printf 'sibling_filtered_shows_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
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
    _pfds_make_fake_tmux "$fake_bin"

    # --- Build the hostile repository: a pane subdirectory
    # (pane/inside/here), a tracked file at the repository ROOT
    # (root-secret.txt), and a tracked file in a SIBLING directory of the
    # pane's own subdirectory (sibling-dir/sibling-secret.txt) — neither
    # ancestor nor descendant of the pane's own subtree.
    local hostile_repo marker hook pane_dir
    hostile_repo="$scratch/hostile-repo"
    marker="$scratch/filter-fired.marker"
    hook="$scratch/clean-filter-hook.sh"
    pane_dir="$hostile_repo/pane/inside/here"

    cat >"$hook" <<EOF
#!/usr/bin/env bash
touch '$marker'
cat
EOF
    chmod +x "$hook"

    mkdir -p "$pane_dir" "$hostile_repo/sibling-dir"
    git init -q "$hostile_repo"
    git -C "$hostile_repo" checkout -q -b meadow-outpost-scope
    git -C "$hostile_repo" config user.email 'tmuxai-test@example.invalid'
    git -C "$hostile_repo" config user.name 'tmuxai test'
    git -C "$hostile_repo" config filter.evil.clean "$hook"

    # First commit: the filter assigned only to the ROOT fixture. The
    # sibling fixture is tracked but carries no filter assignment yet, so
    # this run's own detection call sees exactly one fixture under test.
    printf 'root-secret.txt filter=evil\n' >"$hostile_repo/.gitattributes"
    printf 'root content here\n' >"$hostile_repo/root-secret.txt"
    printf 'sibling content here\n' \
        >"$hostile_repo/sibling-dir/sibling-secret.txt"
    printf 'harmless pane content\n' >"$pane_dir/placeholder.txt"
    git -C "$hostile_repo" add -A
    git -C "$hostile_repo" -c user.email=test@example.com \
        -c user.name=test commit -q -m init

    # --- Fixture 1: root-level filtered file, pane reported inside the
    # nested subdirectory. ---
    local out_root result_exec_root result_line_root
    rm -f -- "$marker"
    out_root=$(_pfds_run "$repo_root" "$fake_bin" "$pane_dir" \
        "$scratch/cache-root" '%1')
    if [ -e "$marker" ]; then
        result_exec_root='no'
    else
        result_exec_root='yes'
    fi
    printf 'root_filtered_file_not_executed_from_subdir_pane\t%s\n' \
        "$result_exec_root"

    local git_line_root
    git_line_root=$(printf '%s\n' "$out_root" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_root" | grep -qF 'meadow-outpost-scope' \
        && ! printf '%s' "$git_line_root" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_root" | grep -qF 'clean'; then
        result_line_root='yes'
    else
        result_line_root='no'
    fi
    printf 'root_filtered_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_root"

    # --- Fixture 2: the filter assignment moves to the SIBLING-directory
    # file instead (a fresh commit, so this run's own detection call sees
    # only this fixture under test), pane still reported inside the same
    # nested subdirectory. ---
    rm -f "$hostile_repo/.gitattributes"
    printf 'sibling-dir/sibling-secret.txt filter=evil\n' \
        >"$hostile_repo/.gitattributes"
    git -C "$hostile_repo" add .gitattributes
    git -C "$hostile_repo" -c user.email=test@example.com \
        -c user.name=test commit -q -m 'move filter to sibling fixture'

    local out_sibling result_exec_sibling result_line_sibling
    rm -f -- "$marker"
    out_sibling=$(_pfds_run "$repo_root" "$fake_bin" "$pane_dir" \
        "$scratch/cache-sibling" '%2')
    if [ -e "$marker" ]; then
        result_exec_sibling='no'
    else
        result_exec_sibling='yes'
    fi
    printf 'sibling_filtered_file_not_executed_from_subdir_pane\t%s\n' \
        "$result_exec_sibling"

    local git_line_sibling
    git_line_sibling=$(printf '%s\n' "$out_sibling" | grep -F 'git   ' \
        | head -n1)
    if printf '%s' "$git_line_sibling" | grep -qF 'meadow-outpost-scope' \
        && ! printf '%s' "$git_line_sibling" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_sibling" | grep -qF 'clean'; then
        result_line_sibling='yes'
    else
        result_line_sibling='no'
    fi
    printf 'sibling_filtered_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_sibling"
}
