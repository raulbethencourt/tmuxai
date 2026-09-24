#!/usr/bin/env bash
# tests/cases/preview-git-clean-filter-not-executed.sh — regression test
# for a now-fixed defect in scripts/preview.sh's git-inspection path (see
# that script's git invocation near its "T020"/"Memoized Git Lookup" block:
# `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$path" status
# --porcelain --branch`).
#
# THE DEFECT: git supports a repository-LOCAL setting, filter.<name>.clean,
# that names an external command git runs itself, as the invoking user,
# during ordinary `status` — whenever a tracked path is assigned that
# filter. The name of the filter a path uses is chosen through a
# COMMITTED .gitattributes file, but the command that name actually runs
# lives only in the repository's own local `.git/config`, so a hostile
# repository's owner controls both halves without needing anything from
# this plugin's user. This is a THIRD, independent execution route through
# the identical `git -C <path> status --porcelain --branch` call
# scripts/preview.sh makes — different from core.fsmonitor
# (preview-fsmonitor-hook-not-executed.sh) and from the
# post-index-change/core.hooksPath hooks
# (preview-post-index-change-hook-not-executed.sh), both already closed on
# git's own command line in the current source. Unlike those two, NO
# command-line override closes this route: the filter's NAME is chosen by
# the attacker's own .gitattributes, so there is no fixed config key this
# plugin could blank out in advance the way `-c core.fsmonitor=` or
# `-c core.hooksPath=/dev/null` blank out a route with a fixed name.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: a repository with a
# tracked path assigned a filter (via committed .gitattributes) whose
# LOCAL filter.<name>.clean names a script that leaves a marker and then
# passes its input through unchanged (so the working tree is not disturbed
# by the act of measuring) — that marker was created by the identical
# `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C <path> status
# --porcelain --branch` invocation scripts/preview.sh makes, at every one
# of: the first status immediately after the commit that introduced the
# filter assignment; a later status once a tracked file's mtime changed
# with its content unchanged; and a status after the file's content was
# edited to a DIFFERENT value of the SAME byte length (firing several
# times within that one call). It did NOT fire after an edit that changed
# the file's size — noted here for completeness, not asserted below, since
# the owner's decision (next paragraph) does not distinguish edit shapes.
#
# THE FIX (owner decision, implemented in current source): when the
# inspected repository assigns a content filter to any tracked path,
# scripts/preview.sh does not run the status comparison for that repository
# at all. It still shows the branch name, but claims neither "clean" nor
# "uncommitted" for that repository, since it never determined either.
# Repositories that assign no filter keep behaving exactly as before this
# fix, including still correctly reporting an uncommitted change — losing
# that for ordinary repositories was the cost the owner explicitly
# rejected, so this file also carries a positive control against an
# ordinary, filter-free repository with a real uncommitted edit, asserting
# "uncommitted" is still reported. That control passes both before and
# after the fix; the hostile-repository assertions pass now that the fix
# has landed.
#
# THIS TEST proves both the absence of execution and the absence of a
# false clean/dirty claim by OBSERVABLE EFFECT, never by inspecting
# scripts/preview.sh's or scripts/lib.sh's source text: a hostile
# repository is built fresh in a scratch directory this test owns, with a
# filter assigned to a tracked path through a COMMITTED .gitattributes
# file and a LOCAL filter.<name>.clean pointed at a marker script outside
# the repository tree, and scripts/preview.sh is then run for real,
# unmodified, against a pane whose reported working directory is that
# hostile tree — at each of the three trigger points measured above. The
# rendered output of the very first of those runs (the post-commit
# trigger, the same call whose absence-of-firing is also being asserted)
# is what the branch/clean/uncommitted assertion reads, so it is checking
# the actual call under attack, not a separate, unrelated invocation.
#
# TMUX: as with the two sibling cases named above, no tmux server — not
# even a throwaway, isolated one — is ever started or reachable. A
# throwaway executable `tmux` shim is placed first on PATH for the
# duration of each invocation, standing in for the same small slice of
# tmux behaviour those siblings depend on (display-message for pane
# metadata and pane_height, capture-pane for harmless pane content), so
# scripts/preview.sh's real, unmodified git-inspection path runs against a
# real, unmodified `git` binary and a real hostile repository.
#
# ISOLATION: every path this case creates or touches — both repositories,
# the filter marker script, the marker file itself, and every cache
# directory scripts/preview.sh writes into via $XDG_CACHE_HOME (a fresh
# one per invocation, so an earlier call's memo can never mask a later
# trigger point) — lives under one mktemp -d scratch directory, removed
# via a RETURN trap inside actual(), the same pattern the two sibling
# cases and tests/cases/cache-roundtrip.sh already use, so cleanup happens
# even when an assertion fails. $XDG_CACHE_HOME is overridden everywhere
# (never the real user cache directory), and git identity/filter
# configuration is set repository-LOCAL only, never global or system
# config. No fixture value here is a real client name, project name or
# home path; branch names are chosen not to contain the words "clean" or
# "uncommitted" themselves, so a substring check against those words can
# never be satisfied by the branch name text.

# _pgcf_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# identical in shape and rationale to the sibling cases' own (each test
# case file stands on its own; this is not shared code). Never starts any
# real tmux process or server.
_pgcf_make_fake_tmux() {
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

# _pgcf_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, and a scratch CACHE_DIR so nothing is written
# under the real user cache directory. Writes the rendered output to
# standard output (stderr discarded, matching the sibling cases).
_pgcf_run() {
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
    printf 'filter_not_executed_after_commit\t%s\n' 'yes'
    printf 'filter_not_executed_after_mtime_change\t%s\n' 'yes'
    printf 'filter_not_executed_after_same_length_edit\t%s\n' 'yes'
    printf 'hostile_repo_shows_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
    printf 'ordinary_repo_reports_uncommitted\t%s\n' 'yes'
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
    _pgcf_make_fake_tmux "$fake_bin"

    # --- Build the hostile repository: a tracked path assigned a content
    # filter through a COMMITTED .gitattributes file, with the filter's
    # clean command itself named only in this repository's own LOCAL
    # config, pointed at a marker script living OUTSIDE the repository
    # tree. The marker script is an identity filter (it `cat`s its input
    # through unchanged after leaving evidence), so measuring its firing
    # never itself disturbs the working tree it is watching.
    local hostile_repo marker hook
    hostile_repo="$scratch/hostile-repo"
    marker="$scratch/filter-fired.marker"
    hook="$scratch/clean-filter-hook.sh"

    cat >"$hook" <<EOF
#!/usr/bin/env bash
touch '$marker'
cat
EOF
    chmod +x "$hook"

    git init -q "$hostile_repo"
    git -C "$hostile_repo" checkout -q -b ridge-lookout
    git -C "$hostile_repo" config user.email 'tmuxai-test@example.invalid'
    git -C "$hostile_repo" config user.name 'tmuxai test'
    # Repository-LOCAL config only, never global or system config, since
    # this defect is specifically about a repository owner's own setting.
    git -C "$hostile_repo" config filter.evil.clean "$hook"
    printf 'secret.txt filter=evil\n' >"$hostile_repo/.gitattributes"
    printf 'hello content here\n' >"$hostile_repo/secret.txt"
    git -C "$hostile_repo" add .gitattributes secret.txt
    git -C "$hostile_repo" -c user.email=test@example.com \
        -c user.name=test commit -q -m init

    # --- Trigger 1: the first status immediately after the commit that
    # introduced the filter assignment. This SAME call's rendered output
    # is reused below for the branch/clean/uncommitted assertion, so that
    # assertion is checking the actual attacked call, not a separate one.
    rm -f -- "$marker"
    local out_commit result_commit
    out_commit=$(_pgcf_run "$repo_root" "$fake_bin" "$hostile_repo" \
        "$scratch/cache-commit" '%1')
    if [ -e "$marker" ]; then
        result_commit='no'
    else
        result_commit='yes'
    fi
    printf 'filter_not_executed_after_commit\t%s\n' "$result_commit"

    # --- Trigger 2: a tracked file's mtime changes with its content left
    # unchanged (status's own stat-refresh touches the index).
    rm -f -- "$marker"
    sleep 1
    touch "$hostile_repo/secret.txt"
    local result_mtime
    _pgcf_run "$repo_root" "$fake_bin" "$hostile_repo" \
        "$scratch/cache-mtime" '%2' >/dev/null
    if [ -e "$marker" ]; then
        result_mtime='no'
    else
        result_mtime='yes'
    fi
    printf 'filter_not_executed_after_mtime_change\t%s\n' "$result_mtime"

    # --- Trigger 3: the file's content is edited to a DIFFERENT value of
    # the SAME byte length as before (measured to fire several times
    # within one status call — a single existence check is enough to
    # prove at least one of those firings happened).
    rm -f -- "$marker"
    printf 'HELLO CONTENT HERE\n' >"$hostile_repo/secret.txt"
    local result_edit
    _pgcf_run "$repo_root" "$fake_bin" "$hostile_repo" \
        "$scratch/cache-edit" '%3' >/dev/null
    if [ -e "$marker" ]; then
        result_edit='no'
    else
        result_edit='yes'
    fi
    printf 'filter_not_executed_after_same_length_edit\t%s\n' "$result_edit"

    # --- Same hostile repository, same post-commit call (out_commit):
    # the rendered git line must still show the branch, and must claim
    # neither "clean" nor "uncommitted" — render_info (scripts/lib.sh)
    # labels that line with a fixed 'git   ' prefix; isolate that line so
    # an unrelated line (e.g. the path line) could never satisfy this
    # check by accident.
    local git_line result_line
    git_line=$(printf '%s\n' "$out_commit" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line" | grep -qF 'ridge-lookout' \
        && ! printf '%s' "$git_line" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line" | grep -qF 'clean'; then
        result_line='yes'
    else
        result_line='no'
    fi
    printf 'hostile_repo_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line"

    # --- Positive control: an ORDINARY repository, no filter assigned at
    # all, with a real uncommitted edit, must still be reported as
    # "uncommitted". This guards against a fix that blinds the feature for
    # every repository rather than only ones that assign a filter — it is
    # expected to PASS both before and after the fix.
    local ordinary_repo out_ordinary result_ordinary
    ordinary_repo="$scratch/ordinary-repo"
    git init -q "$ordinary_repo"
    git -C "$ordinary_repo" checkout -q -b harbor-signal
    git -C "$ordinary_repo" config user.email 'tmuxai-test@example.invalid'
    git -C "$ordinary_repo" config user.name 'tmuxai test'
    printf 'plain content\n' >"$ordinary_repo/plain.txt"
    git -C "$ordinary_repo" add plain.txt
    git -C "$ordinary_repo" -c user.email=test@example.com \
        -c user.name=test commit -q -m init
    printf 'plain content, modified\n' >"$ordinary_repo/plain.txt"

    out_ordinary=$(_pgcf_run "$repo_root" "$fake_bin" "$ordinary_repo" \
        "$scratch/cache-ordinary" '%4')
    if printf '%s\n' "$out_ordinary" | grep -qF 'uncommitted'; then
        result_ordinary='yes'
    else
        result_ordinary='no'
    fi
    printf 'ordinary_repo_reports_uncommitted\t%s\n' "$result_ordinary"
}
