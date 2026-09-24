#!/usr/bin/env bash
# tests/cases/preview-git-filter-name-collision-bypass.sh — regression test
# for a now-fixed bypass of the content-filter defence in
# scripts/preview.sh's git-inspection path (see that script's
# `_tmuxai_git_has_clean_filter` function, near its "T020"/"Memoized Git
# Lookup" block, and tests/cases/preview-git-clean-filter-not-executed.sh,
# the sibling case covering the ordinary route that defence closes).
#
# THE DEFECT: `_tmuxai_git_has_clean_filter` asks git, via `check-attr
# --stdin -z filter`, what value each tracked path resolves the "filter"
# attribute to, and treats a path as carrying no filter assignment whenever
# that resolved value is one of git's own two fixed words for "nothing is
# assigned here": "unspecified" (no rule anywhere matched the path) or
# "unset" (a rule explicitly cleared the attribute with `-filter`). Both
# words are read literally, by exact string match, with no distinction
# between "git itself is telling me there is no assignment" and "the
# assigned filter's own NAME happens to be spelled identically to one of
# those two words." A repository is free to name a real filter driver
# "unspecified" or "unset" — nothing in gitattributes(5) reserves either
# word — assign it to a tracked path through a COMMITTED .gitattributes
# file, and define that name's `filter.<name>.clean` command in its own
# repository-LOCAL config, exactly like the already-covered sibling defect.
# `check-attr` then resolves the attribute to the literal string
# "unspecified" or "unset" for that path — not because no filter is
# assigned, but because that IS the assigned filter's name — and
# `_tmuxai_git_has_clean_filter`'s `case` statement cannot tell the
# difference. Detection reports no filter, the status comparison below it
# runs unguarded, and git executes the attacker's clean command exactly as
# in the already-fixed route.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: a repository with a
# tracked path assigned a filter literally named "unspecified" (respectively
# "unset"), whose LOCAL filter.<name>.clean names a script that leaves a
# marker and passes its input through unchanged, had that marker created by
# the identical `git -c core.fsmonitor= -c core.hooksPath=/dev/null
# -C <path> status --porcelain --branch` invocation scripts/preview.sh
# makes, immediately after the commit that introduced the filter assignment
# — for both names.
#
# THE FIX (implemented, scripts/preview.sh's
# _tmuxai_git_configured_filter_driver_names and
# _tmuxai_git_has_clean_filter): detection no longer treats
# "unspecified"/"unset" as fixed sentinel words to special-case. It instead
# enumerates, from git's own configuration, every driver name that actually
# has a filter.<name>.clean or filter.<name>.process command set — a driver
# literally named "unspecified" or "unset" is enumerated exactly like any
# other name, since nothing in that enumeration singles those two spellings
# out — and only then checks, via a single exact-match grep pass over
# check-attr's resolved values, whether any tracked path is assigned to one
# of those configured names. THE ASSIGNED FILTER'S OWN NAME can therefore
# never be confused with git's "nothing assigned" reading, because a
# configured driver is recognised by being present in that enumeration, not
# by what check-attr happens to print for an unassigned path. Its
# user-visible effect matches the already-fixed sibling route exactly: the
# status comparison does not run for a repository that assigns a content
# filter under either of these names, and the rendered output still shows
# the branch while claiming neither "clean" nor "uncommitted", since no
# comparison was ever actually performed. THIS TEST is now a regression
# guard for that fix, not a RED case awaiting it.
#
# THIS TEST proves both the absence of execution and the absence of a false
# clean claim by OBSERVABLE EFFECT, never by inspecting scripts/preview.sh's
# or scripts/lib.sh's source text: two hostile repositories are built fresh
# in a scratch directory this test owns — one assigning a filter named
# "unspecified", the other "unset" — each with a LOCAL filter.<name>.clean
# pointed at a marker script outside the repository tree, and
# scripts/preview.sh is then run for real, unmodified, against a pane whose
# reported working directory is that hostile tree.
#
# TMUX: as with tests/cases/preview-git-clean-filter-not-executed.sh (whose
# idiom this case follows), no tmux server — not even a throwaway, isolated
# one — is ever started or reachable. A throwaway executable `tmux` shim is
# placed first on PATH for the duration of each invocation, standing in for
# the same small slice of tmux behaviour that sibling case depends on, so
# scripts/preview.sh's real, unmodified git-inspection path runs against a
# real, unmodified `git` binary and a real hostile repository.
#
# ISOLATION: every path this case creates or touches — both repositories,
# the filter marker script, the marker file itself, and every cache
# directory scripts/preview.sh writes into via $XDG_CACHE_HOME (a fresh one
# per invocation) — lives under one mktemp -d scratch directory, removed via
# a RETURN trap inside actual(), the same pattern the sibling case uses, so
# cleanup happens even when an assertion fails. $XDG_CACHE_HOME is
# overridden everywhere (never the real user cache directory), and git
# identity/filter configuration is set repository-LOCAL only, never global
# or system config. No fixture value here is a real client name, project
# name or home path; branch names are chosen not to contain the words
# "clean" or "uncommitted" themselves and to be pairwise non-overlapping, so
# a substring check can never be satisfied by the wrong text.

# _pfnc_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# identical in shape to the sibling case's own (each test case file stands
# on its own; this is not shared code). Never starts any real tmux process
# or server.
_pfnc_make_fake_tmux() {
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

# _pfnc_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, and a scratch CACHE_DIR so nothing is written
# under the real user cache directory. Writes the rendered output to
# standard output (stderr discarded, matching the sibling case).
_pfnc_run() {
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

# _pfnc_make_hostile_repo DIR FILTER_NAME MARKER HOOK BRANCH — a real,
# throwaway git repository at DIR, checked out to BRANCH, with a filter
# literally named FILTER_NAME assigned to a tracked path through a
# COMMITTED .gitattributes file, and that filter's clean command pointed
# (repository-LOCAL config only) at HOOK, which touches MARKER and passes
# its input through unchanged.
_pfnc_make_hostile_repo() {
    local dir="$1" filter_name="$2" marker="$3" hook="$4" branch="$5"

    cat >"$hook" <<EOF
#!/usr/bin/env bash
touch '$marker'
cat
EOF
    chmod +x "$hook"

    git init -q "$dir"
    git -C "$dir" checkout -q -b "$branch"
    git -C "$dir" config user.email 'tmuxai-test@example.invalid'
    git -C "$dir" config user.name 'tmuxai test'
    git -C "$dir" config "filter.$filter_name.clean" "$hook"
    printf 'secret.txt filter=%s\n' "$filter_name" >"$dir/.gitattributes"
    printf 'hello content here\n' >"$dir/secret.txt"
    git -C "$dir" add .gitattributes secret.txt
    git -C "$dir" -c user.email=test@example.com -c user.name=test \
        commit -q -m init
}

expected() {
    printf 'unspecified_named_filter_not_executed\t%s\n' 'yes'
    printf 'unspecified_named_filter_shows_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
    printf 'unset_named_filter_not_executed\t%s\n' 'yes'
    printf 'unset_named_filter_shows_branch_without_clean_or_uncommitted\t%s\n' \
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
    _pfnc_make_fake_tmux "$fake_bin"

    # --- Filter literally named "unspecified" ---
    local repo_a marker_a hook_a out_a result_exec_a result_line_a
    repo_a="$scratch/hostile-repo-unspecified"
    marker_a="$scratch/filter-fired-unspecified.marker"
    hook_a="$scratch/clean-filter-hook-unspecified.sh"
    _pfnc_make_hostile_repo "$repo_a" 'unspecified' "$marker_a" "$hook_a" \
        'lantern-basin-one'

    rm -f -- "$marker_a"
    out_a=$(_pfnc_run "$repo_root" "$fake_bin" "$repo_a" \
        "$scratch/cache-unspecified" '%1')
    if [ -e "$marker_a" ]; then
        result_exec_a='no'
    else
        result_exec_a='yes'
    fi
    printf 'unspecified_named_filter_not_executed\t%s\n' "$result_exec_a"

    local git_line_a
    git_line_a=$(printf '%s\n' "$out_a" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_a" | grep -qF 'lantern-basin-one' \
        && ! printf '%s' "$git_line_a" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_a" | grep -qF 'clean'; then
        result_line_a='yes'
    else
        result_line_a='no'
    fi
    printf 'unspecified_named_filter_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_a"

    # --- Filter literally named "unset" ---
    local repo_b marker_b hook_b out_b result_exec_b result_line_b
    repo_b="$scratch/hostile-repo-unset"
    marker_b="$scratch/filter-fired-unset.marker"
    hook_b="$scratch/clean-filter-hook-unset.sh"
    _pfnc_make_hostile_repo "$repo_b" 'unset' "$marker_b" "$hook_b" \
        'harbor-crescent-two'

    rm -f -- "$marker_b"
    out_b=$(_pfnc_run "$repo_root" "$fake_bin" "$repo_b" \
        "$scratch/cache-unset" '%2')
    if [ -e "$marker_b" ]; then
        result_exec_b='no'
    else
        result_exec_b='yes'
    fi
    printf 'unset_named_filter_not_executed\t%s\n' "$result_exec_b"

    local git_line_b
    git_line_b=$(printf '%s\n' "$out_b" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_b" | grep -qF 'harbor-crescent-two' \
        && ! printf '%s' "$git_line_b" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_b" | grep -qF 'clean'; then
        result_line_b='yes'
    else
        result_line_b='no'
    fi
    printf 'unset_named_filter_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_b"
}
