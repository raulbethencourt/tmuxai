#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-resolves-on-next-tick.sh —
# RED-phase test for the not-yet-implemented background git dispatch
# described in this task's own premise (see the sibling file
# preview-git-background-dispatch-pending-on-cold-cache.sh's header for the
# full starvation-bug account, specs/003-three-pane-layout/research.md R1).
#
# THIS TEST covers the SECOND call for the same pane/path, sharing the same
# cache directory as the first — modelling fzf's own once-a-second
# `every(1)` reload tick (research.md R1) re-invoking this same preview
# command for the still-selected row. Once the background worker dispatched
# by the FIRST call has actually completed and published its result to the
# git-status memo cache, this SECOND, later call must show the real,
# correct branch name and the real, correct clean/uncommitted state — not
# the pending placeholder forever.
#
# CURRENT (pre-implementation) BEHAVIOUR: scripts/preview.sh has no
# dispatch mechanism at all today — every call already runs the lookup
# inline and shows the real branch/state on the very first call, which
# would make this test's own assertions about the SECOND call trivially
# true today for the wrong reason (nothing about the FIRST call was ever
# deferred). Combined with the sibling
# preview-git-background-dispatch-pending-on-cold-cache.sh file (which
# fails today specifically because the FIRST call is not deferred), the two
# files together pin down the full required behaviour: first call pending,
# second call resolved — this file alone cannot distinguish "correctly
# resolved on tick two" from "never deferred in the first place," which is
# exactly why that sibling file exists and must be read as this file's own
# paired RED-phase evidence, not a redundant case.
#
# TMUX: identical fake `tmux` shim to the sibling
# preview-git-background-dispatch-pending-on-cold-cache.sh file (not shared
# code — each test case file stands on its own): `run-shell` executes the
# dispatched shell command synchronously, in the shim's own foreground, so
# that by the time the FIRST call's own process exits, whatever it
# dispatched has already run and (if the feature is implemented) already
# published its result to the git-status memo cache — exactly the
# condition needed for a SECOND, separate call to read it back.
#
# ISOLATION: identical scheme to the sibling file — everything lives under
# one mktemp -d scratch directory, removed via a RETURN trap inside
# actual(). $XDG_CACHE_HOME is overridden everywhere, git identity is
# repository-LOCAL only, and the branch name is distinctive and does not
# contain the words "clean"/"uncommitted", so a substring check can never
# be satisfied by the wrong text.

# _pgbdr_make_fake_tmux DIR — identical shim shape to the sibling
# preview-git-background-dispatch-pending-on-cold-cache.sh file's own; see
# that file's header for the run-shell argument-parsing rationale. Never
# starts any real tmux process or server.
_pgbdr_make_fake_tmux() {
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
    run-shell)
        shift
        _pgbdr_cmd=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -b) shift ;;
                -t | -c | -d) shift 2 ;;
                *) _pgbdr_cmd="$1"; shift ;;
            esac
        done
        bash -c "$_pgbdr_cmd"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pgbdr_make_repo DIR BRANCH DIRTY — a real, throwaway git repository at
# DIR, checked out to BRANCH, left CLEAN when DIRTY=0 or with an
# uncommitted change on top when DIRTY=1. Identity is set repository-LOCAL
# only, never global or system config.
_pgbdr_make_repo() {
    local dir="$1" branch="$2" dirty="$3"
    git init -q "$dir"
    git -C "$dir" checkout -q -b "$branch"
    git -C "$dir" config user.email 'tmuxai-test@example.invalid'
    git -C "$dir" config user.name 'tmuxai test'
    printf 'content\n' >"$dir/file.txt"
    git -C "$dir" add file.txt
    git -C "$dir" -c user.email=test@example.com -c user.name=test \
        commit -q -m 'initial commit'
    if [ "$dirty" = '1' ]; then
        printf 'more content\n' >>"$dir/file.txt"
    fi
}

# _pgbdr_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), identical shape to the sibling
# file's own helper.
_pgbdr_run() {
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
    printf 'second_call_shows_real_branch\t%s\n' 'yes'
    printf 'second_call_shows_uncommitted\t%s\n' 'yes'
    printf 'second_call_no_pending_indicator\t%s\n' 'yes'

    printf 'clean_repo_second_call_shows_branch\t%s\n' 'yes'
    printf 'clean_repo_second_call_shows_clean\t%s\n' 'yes'
    printf 'clean_repo_second_call_no_uncommitted\t%s\n' 'yes'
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
    _pgbdr_make_fake_tmux "$fake_bin"

    # --- Scenario 1: dirty repository. ---
    local repo_dirty cache_dirty out1 out2 git_line2
    repo_dirty="$scratch/dirty-repo"
    cache_dirty="$scratch/cache-dirty"
    _pgbdr_make_repo "$repo_dirty" 'harborlight-vesperfield-tick' 1

    out1=$(_pgbdr_run "$repo_root" "$fake_bin" "$repo_dirty" "$cache_dirty" \
        '%1')
    out2=$(_pgbdr_run "$repo_root" "$fake_bin" "$repo_dirty" "$cache_dirty" \
        '%1')
    git_line2=$(printf '%s\n' "$out2" | grep -F 'git   ' | head -n1)

    if printf '%s' "$git_line2" | grep -qF 'harborlight-vesperfield-tick'
    then
        printf 'second_call_shows_real_branch\t%s\n' 'yes'
    else
        printf 'second_call_shows_real_branch\t%s\n' 'no'
    fi

    if printf '%s' "$git_line2" | grep -qF 'uncommitted'; then
        printf 'second_call_shows_uncommitted\t%s\n' 'yes'
    else
        printf 'second_call_shows_uncommitted\t%s\n' 'no'
    fi

    if printf '%s' "$git_line2" | grep -qiE 'pending|checking'; then
        printf 'second_call_no_pending_indicator\t%s\n' 'no'
    else
        printf 'second_call_no_pending_indicator\t%s\n' 'yes'
    fi

    # --- Scenario 2: clean repository (own cache dir, own branch, own
    # pane_ref -- independent of scenario 1). ---
    local repo_clean cache_clean out3 out4 git_line4
    repo_clean="$scratch/clean-repo"
    cache_clean="$scratch/cache-clean"
    _pgbdr_make_repo "$repo_clean" 'lighthouse-driftmoor-tick' 0

    out3=$(_pgbdr_run "$repo_root" "$fake_bin" "$repo_clean" "$cache_clean" \
        '%2')
    out4=$(_pgbdr_run "$repo_root" "$fake_bin" "$repo_clean" "$cache_clean" \
        '%2')
    git_line4=$(printf '%s\n' "$out4" | grep -F 'git   ' | head -n1)

    if printf '%s' "$git_line4" | grep -qF 'lighthouse-driftmoor-tick'; then
        printf 'clean_repo_second_call_shows_branch\t%s\n' 'yes'
    else
        printf 'clean_repo_second_call_shows_branch\t%s\n' 'no'
    fi

    if printf '%s' "$git_line4" | grep -qF 'clean'; then
        printf 'clean_repo_second_call_shows_clean\t%s\n' 'yes'
    else
        printf 'clean_repo_second_call_shows_clean\t%s\n' 'no'
    fi

    if printf '%s' "$git_line4" | grep -qF 'uncommitted'; then
        printf 'clean_repo_second_call_no_uncommitted\t%s\n' 'no'
    else
        printf 'clean_repo_second_call_no_uncommitted\t%s\n' 'yes'
    fi
}
