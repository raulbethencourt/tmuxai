#!/usr/bin/env bash
# tests/cases/preview-fsmonitor-hook-not-executed.sh — regression test for a
# defect in scripts/preview.sh's git-inspection path (see that script's git
# invocation near its "T020"/"Memoized Git Lookup" block:
# `git -C "$path" status --porcelain --branch`).
#
# THE DEFECT: git supports a repository-LOCAL setting, core.fsmonitor, that
# names an external command git runs itself, as the invoking user, as part
# of ordinary status reporting — with no prompt. Because it lives inside
# the repository's own `.git/config`, a hostile repository's owner controls
# it, not this plugin. scripts/preview.sh runs `git -C "$path" status
# --porcelain --branch` against whatever directory the highlighted pane
# happens to be sitting in, the instant the popup's preview region first
# draws for that pane, with no chance for the user to inspect the
# repository first.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: a repository with
# core.fsmonitor set to a script that creates a marker file did create that
# marker under the identical `git -C <path> status --porcelain --branch`
# call scripts/preview.sh makes, and did so from a nested subdirectory of
# the hostile tree as well, not only the repository root. Two changes that
# look like fixes but were also measured NOT to stop this: passing
# `--no-optional-locks`, and pointing the global/system git config at an
# empty file — neither overrides repository-local config. The measured fix
# is passing `-c core.fsmonitor=` (or equivalent) on git's own command
# line: repository-local config cannot override a value git was given on
# the command line invoking it.
#
# THIS TEST proves the absence of execution by observable effect, not by
# inspecting scripts/preview.sh's source text: a hostile repository is built
# fresh in a scratch directory this test owns, configured to run a hook
# that touches a marker file readable only by this test, and
# scripts/preview.sh is then run for real, unmodified, against a pane whose
# reported working directory is inside that hostile tree — covering both
# the repository root and a nested subdirectory, since the defect reproduces
# from both. The assertion is simply whether the marker file exists
# afterwards.
#
# TMUX: scripts/preview.sh gathers pane metadata (session, path, title,
# command, pid, pane height) and pane content via several `tmux` calls
# before it ever reaches the git invocation under test; none of that
# metadata gathering is what this defect is about. Rather than starting any
# tmux server — even a throwaway, isolated one — this case does not need
# tmux at all: a throwaway, executable `tmux` shim is placed first on PATH
# for the duration of each invocation, in the same spirit as
# tests/cases/parse-git-status.sh's fake `git` (which proves an ABSENCE of
# invocation via a PATH shim); here the shim instead stands in for tmux so
# that scripts/preview.sh's real, unmodified git-inspection path can run
# against a real, unmodified `git` binary and a real hostile repository.
# This is the smallest honest way to exercise that path: no tmux server is
# started or reachable, isolated or otherwise, and the real user's tmux
# environment (if any) is never touched.
#
# ISOLATION: every path this case creates or touches — the hostile
# repository, its hook script, the marker file, and both cache directories
# scripts/preview.sh writes into via $XDG_CACHE_HOME — lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual(),
# the same pattern tests/cases/cache-roundtrip.sh and
# tests/cases/write-cache-atomic.sh already use, so cleanup happens even if
# an assertion fails. $XDG_CACHE_HOME is overridden (not the real user
# cache directory) so this case never reads or writes anything under the
# user's actual $HOME/.cache. No fixture value here is a real client name,
# project name or home path.

# _pfh_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# standing in for the small slice of tmux behaviour scripts/preview.sh
# depends on to reach its git call: `display-message` for the seven-field
# pane metadata line (path taken from $TMUXAI_TEST_PATH, read at call time)
# and for `#{pane_height}`, and `capture-pane` for pane content (a fixed,
# harmless line — its content is irrelevant to this defect, it only needs
# to exist so scripts/preview.sh does not treat the pane as gone). Never
# starts any real tmux process or server.
_pfh_make_fake_tmux() {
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

# _pfh_run_case REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF MARKER —
# runs scripts/preview.sh for real (unmodified), with FAKE_BIN first on
# PATH so no real tmux is ever invoked, TARGET_PATH reported as the
# highlighted pane's working directory, and a scratch CACHE_DIR so nothing
# is written under the real user cache directory. Writes 'yes' to standard
# output when MARKER was NOT created by this run (the hostile hook did not
# fire) and 'no' when it was (the defect reproduced).
_pfh_run_case() {
    local repo_root="$1" fake_bin="$2" target_path="$3" cache_dir="$4"
    local pane_ref="$5" marker="$6"

    rm -f -- "$marker"
    mkdir -p "$cache_dir"

    (
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" "$pane_ref" >/dev/null 2>&1
    )

    if [ -e "$marker" ]; then
        printf 'no'
    else
        printf 'yes'
    fi
}

expected() {
    printf 'repo_root_hook_not_executed\t%s\n' 'yes'
    printf 'nested_subdir_hook_not_executed\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local hostile_repo marker hook fake_bin
    hostile_repo="$scratch/hostile-repo"
    marker="$scratch/hook-fired.marker"
    hook="$scratch/hook.sh"
    fake_bin="$scratch/fake-bin"

    git init -q "$hostile_repo"
    mkdir -p "$hostile_repo/sub/dir"

    cat >"$hook" <<EOF
#!/usr/bin/env bash
touch '$marker'
printf '%s\n' '{"version":1}'
exit 0
EOF
    chmod +x "$hook"

    # Repository-LOCAL config only — never global or system config, since
    # this defect is specifically about a repository owner's own setting,
    # not the user's.
    git -C "$hostile_repo" config core.fsmonitor "$hook"

    mkdir -p "$fake_bin"
    _pfh_make_fake_tmux "$fake_bin"

    local result_root result_nested
    result_root=$(_pfh_run_case "$repo_root" "$fake_bin" "$hostile_repo" \
        "$scratch/cache-root" '%1' "$marker")
    printf 'repo_root_hook_not_executed\t%s\n' "$result_root"

    result_nested=$(_pfh_run_case "$repo_root" "$fake_bin" \
        "$hostile_repo/sub/dir" "$scratch/cache-nested" '%2' "$marker")
    printf 'nested_subdir_hook_not_executed\t%s\n' "$result_nested"
}
