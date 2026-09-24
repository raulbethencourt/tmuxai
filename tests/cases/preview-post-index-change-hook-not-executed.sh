#!/usr/bin/env bash
# tests/cases/preview-post-index-change-hook-not-executed.sh — regression
# test for a defect in scripts/preview.sh's git-inspection path (see that
# script's git invocation near its "T020"/"Memoized Git Lookup" block:
# `git -c core.fsmonitor= -C "$path" status --porcelain --branch`).
#
# THE DEFECT: git runs its own `post-index-change` hook — the hook fired
# whenever git writes an updated index — as an ordinary side effect of
# `status`, with no prompt, whenever the on-disk index changes during that
# call. This is a DIFFERENT execution route through the same `status`
# invocation than core.fsmonitor (already covered by
# preview-fsmonitor-hook-not-executed.sh): `-c core.fsmonitor=` on the
# command line, the measured fix for that other route, does nothing for
# this one, because post-index-change is not gated by core.fsmonitor at
# all — it fires from git's own hook directory regardless of that setting.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: an executable
# `post-index-change` hook placed in a fresh repository's own
# `.git/hooks/` — no configuration change at all, since that is git's
# default hook directory and it lives inside the repository — fired under
# `git -c core.fsmonitor= status --porcelain --branch` both on the very
# first status call immediately after a commit (the index write a commit
# itself performs) and again on a later call once a tracked file's mtime
# changed (the stat-refresh index write `status` performs on its own).
# Separately, pointing git at a repository-owned hook directory via the
# repository's own LOCAL `core.hooksPath` config — no default directory
# involved at all — reproduces the identical firing. Both routes are
# covered below since a fix addressing only one leaves the other open.
#
# THIS TEST proves the absence of execution by observable effect, not by
# inspecting scripts/preview.sh's source text: a hostile repository is
# built fresh in a scratch directory this test owns, configured to run a
# hook that touches a marker file readable only by this test, and
# scripts/preview.sh is then run for real, unmodified, against a pane
# whose reported working directory is inside that hostile tree — covering
# both the default `.git/hooks/` location and a repository-local
# `core.hooksPath` redirection, and for each, both the state immediately
# after a commit and the state after a tracked file's mtime later changes,
# since the defect reproduces from all of these. The assertion is simply
# whether the marker file exists afterwards.
#
# TMUX: same rationale as preview-fsmonitor-hook-not-executed.sh — rather
# than starting any tmux server, even a throwaway isolated one, a
# throwaway executable `tmux` shim is placed first on PATH for the
# duration of each invocation so that scripts/preview.sh's real,
# unmodified git-inspection path runs against a real, unmodified `git`
# binary and a real hostile repository. No tmux server is started or
# reachable, isolated or otherwise, and the real user's tmux environment
# (if any) is never touched.
#
# ISOLATION: every path this case creates or touches — the hostile
# repository, its hook script(s), the marker file, and each cache
# directory scripts/preview.sh writes into via $XDG_CACHE_HOME — lives
# under one mktemp -d scratch directory, removed via a RETURN trap inside
# actual(), the same pattern preview-fsmonitor-hook-not-executed.sh and
# tests/cases/cache-roundtrip.sh already use, so cleanup happens even if
# an assertion fails. $XDG_CACHE_HOME is overridden (not the real user
# cache directory) so this case never reads or writes anything under the
# user's actual $HOME/.cache, and no global or system git config is ever
# touched — only this repository's own local config. No fixture value
# here is a real client name, project name or home path.

# _pich_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# standing in for the small slice of tmux behaviour scripts/preview.sh
# depends on to reach its git call: `display-message` for the seven-field
# pane metadata line (path taken from $TMUXAI_TEST_PATH, read at call
# time) and for `#{pane_height}`, and `capture-pane` for pane content (a
# fixed, harmless line — its content is irrelevant to this defect, it
# only needs to exist so scripts/preview.sh does not treat the pane as
# gone). Never starts any real tmux process or server.
_pich_make_fake_tmux() {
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

# _pich_run_case REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF MARKER —
# runs scripts/preview.sh for real (unmodified), with FAKE_BIN first on
# PATH so no real tmux is ever invoked, TARGET_PATH reported as the
# highlighted pane's working directory, and a scratch CACHE_DIR so nothing
# is written under the real user cache directory. Writes 'yes' to standard
# output when MARKER was NOT created by this run (the hostile hook did not
# fire) and 'no' when it was (the defect reproduced).
_pich_run_case() {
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
    printf 'default_hooks_dir_after_commit_hook_not_executed\t%s\n' 'yes'
    printf 'default_hooks_dir_after_mtime_change_hook_not_executed\t%s\n' 'yes'
    printf 'hookspath_after_commit_hook_not_executed\t%s\n' 'yes'
    printf 'hookspath_after_mtime_change_hook_not_executed\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local marker fake_bin
    marker="$scratch/hook-fired.marker"
    fake_bin="$scratch/fake-bin"
    mkdir -p "$fake_bin"
    _pich_make_fake_tmux "$fake_bin"

    local hook_body
    hook_body=$(cat <<EOF
#!/usr/bin/env bash
touch '$marker'
exit 0
EOF
)

    # --- Route 1: git's default hook directory, .git/hooks/, inside the
    # repository — no configuration change of any kind is needed.
    local repo_default
    repo_default="$scratch/hostile-repo-default"
    git init -q "$repo_default"
    printf '%s\n' "$hook_body" >"$repo_default/.git/hooks/post-index-change"
    chmod +x "$repo_default/.git/hooks/post-index-change"
    printf 'tracked\n' >"$repo_default/file.txt"
    git -C "$repo_default" add file.txt
    git -C "$repo_default" -c user.email=test@example.com \
        -c user.name=test commit -q -m init

    local result_default_commit
    result_default_commit=$(_pich_run_case "$repo_root" "$fake_bin" \
        "$repo_default" "$scratch/cache-default-commit" '%1' "$marker")
    printf 'default_hooks_dir_after_commit_hook_not_executed\t%s\n' \
        "$result_default_commit"

    sleep 1
    touch "$repo_default/file.txt"
    local result_default_mtime
    result_default_mtime=$(_pich_run_case "$repo_root" "$fake_bin" \
        "$repo_default" "$scratch/cache-default-mtime" '%2' "$marker")
    printf 'default_hooks_dir_after_mtime_change_hook_not_executed\t%s\n' \
        "$result_default_mtime"

    # --- Route 2: the repository pointing git at its own hook directory
    # through repository-LOCAL config (core.hooksPath) — never global or
    # system config, since this defect is specifically about a repository
    # owner's own setting, not the user's.
    local repo_hookspath
    repo_hookspath="$scratch/hostile-repo-hookspath"
    git init -q "$repo_hookspath"
    mkdir -p "$repo_hookspath/custom-hooks"
    printf '%s\n' "$hook_body" \
        >"$repo_hookspath/custom-hooks/post-index-change"
    chmod +x "$repo_hookspath/custom-hooks/post-index-change"
    git -C "$repo_hookspath" config core.hooksPath custom-hooks
    printf 'tracked\n' >"$repo_hookspath/file.txt"
    git -C "$repo_hookspath" add file.txt
    git -C "$repo_hookspath" -c user.email=test@example.com \
        -c user.name=test commit -q -m init

    local result_hookspath_commit
    result_hookspath_commit=$(_pich_run_case "$repo_root" "$fake_bin" \
        "$repo_hookspath" "$scratch/cache-hookspath-commit" '%3' "$marker")
    printf 'hookspath_after_commit_hook_not_executed\t%s\n' \
        "$result_hookspath_commit"

    sleep 1
    touch "$repo_hookspath/file.txt"
    local result_hookspath_mtime
    result_hookspath_mtime=$(_pich_run_case "$repo_root" "$fake_bin" \
        "$repo_hookspath" "$scratch/cache-hookspath-mtime" '%4' "$marker")
    printf 'hookspath_after_mtime_change_hook_not_executed\t%s\n' \
        "$result_hookspath_mtime"
}
