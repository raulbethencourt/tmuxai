#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-pending-on-cold-cache.sh —
# RED-phase test for a not-yet-implemented fix to the starvation bug
# documented in specs/003-three-pane-layout/research.md R1: fzf re-runs the
# `--preview` command, unconditionally, on every `every(1)` reload tick
# (roughly once a second), SIGKILLing whatever the previous invocation was
# doing. scripts/preview.sh's T020 git block today runs the git lookup
# INLINE, blocking the entire preview stream (including the information
# area's other six fields and the pane body below it) on however long that
# lookup takes — on a large or slow repository this can exceed the ~1s
# kill cadence, so the preview is repeatedly killed mid-lookup and NEVER
# gets to print anything at all for that pane.
#
# THE FIX UNDER TEST (not yet built): on a git-memo cache miss,
# scripts/preview.sh must dispatch the slow git lookup to a background
# worker (accepted design: `tmux run-shell -b`, confirmed by direct
# measurement, outside this file, to survive the client process being
# killed) instead of running it inline, and render a "pending"/"checking"
# placeholder for the git line immediately, without waiting for that
# worker — so the rest of the preview (information area, rule, body) still
# renders on every single tick, cold cache or not.
#
# THIS TEST covers the FIRST call against a cold (empty) cache: the
# rendered git line must show a clear "pending"/"checking" indicator, and
# must NOT show the real branch name or the words "clean"/"uncommitted" —
# whether or not the worker happens to finish before this call's own
# process exits (real backgrounded survival past a kill is independently
# established elsewhere per this task's own premise and is out of scope
# here; this file only proves the CALLER never blocks on, or renders based
# on, the outcome of its own dispatch within the same invocation).
#
# CURRENT (pre-implementation) BEHAVIOUR: scripts/preview.sh has no
# dispatch mechanism at all today — the T020 block calls `git status`
# directly, inline, and the very first call already renders the real
# branch and the real clean/uncommitted word. This test is therefore
# expected to FAIL until the dispatch/pending behaviour is built.
#
# TMUX: no tmux server, isolated or otherwise, is ever started or
# reachable. A throwaway executable `tmux` shim is placed first on PATH,
# in the same spirit as tests/cases/preview-git-clean-filter-not-
# executed.sh's own shim, extended with a `run-shell` case that actually
# EXECUTES whatever shell command it is given — SYNCHRONOUSLY, in the
# shim's own foreground — rather than truly backgrounding it. This is a
# deliberate test simplification for determinism (a real background
# process's completion time is not controllable from a test), not a claim
# that the real dispatch mechanism is synchronous: the property under test
# is that the CALLING invocation renders "pending" regardless of whether
# the dispatched work happens to finish before that invocation's own exit,
# which a synchronous-but-still-separately-invoked worker still exercises
# faithfully — the caller must decide what to render for THIS call's own
# git line before/independently of whatever the dispatch call returns, not
# by polling it.
#
# ISOLATION: every path this case creates or touches — the real throwaway
# git repository and the cache directory scripts/preview.sh writes into via
# $XDG_CACHE_HOME — lives under one mktemp -d scratch directory, removed
# via a RETURN trap inside actual(), the same pattern this suite's sibling
# git cases already use. $XDG_CACHE_HOME is overridden everywhere (never
# the real user cache directory), and git identity is set repository-LOCAL
# only. No fixture value here is a real client name, project name or home
# path; the branch name is chosen not to contain the words "clean" or
# "uncommitted" themselves, so a substring check can never be satisfied by
# the wrong text.

# _pgbdp_make_fake_tmux DIR — writes an executable `tmux` shim into DIR.
# `display-message`/`capture-pane` are identical in shape to this suite's
# existing git-case shims. `run-shell` accepts the real tmux syntax
# (`run-shell [-b] [-t target-pane] [-c start-directory] [-d delay]
# shell-command`, tmux(1)) generically — any flag that consumes its own
# argument is skipped along with that argument, `-b` is skipped alone, and
# whatever remains is treated as the shell command, executed via `bash -c`
# in the shim's own foreground. Never starts any real tmux process or
# server.
_pgbdp_make_fake_tmux() {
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
        _pgbdp_cmd=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -b) shift ;;
                -t | -c | -d) shift 2 ;;
                *) _pgbdp_cmd="$1"; shift ;;
            esac
        done
        bash -c "$_pgbdp_cmd"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pgbdp_make_repo DIR BRANCH — a real, throwaway git repository at DIR,
# checked out to BRANCH, with an UNCOMMITTED change on top of one commit,
# so a real (non-pending) lookup would report both a real branch name AND
# "uncommitted" — the two things a pending call must never show. Identity
# is set repository-LOCAL only, never global or system config.
_pgbdp_make_repo() {
    local dir="$1" branch="$2"
    git init -q "$dir"
    git -C "$dir" checkout -q -b "$branch"
    git -C "$dir" config user.email 'tmuxai-test@example.invalid'
    git -C "$dir" config user.name 'tmuxai test'
    printf 'content\n' >"$dir/file.txt"
    git -C "$dir" add file.txt
    git -C "$dir" -c user.email=test@example.com -c user.name=test \
        commit -q -m 'initial commit'
    printf 'more content\n' >>"$dir/file.txt"
}

# _pgbdp_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, and a scratch CACHE_DIR so nothing is written
# under the real user cache directory. Writes the rendered output to
# standard output.
_pgbdp_run() {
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
    printf 'first_call_has_pending_indicator\t%s\n' 'yes'
    printf 'first_call_no_real_branch\t%s\n' 'yes'
    printf 'first_call_no_clean\t%s\n' 'yes'
    printf 'first_call_no_uncommitted\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo
    fake_bin="$scratch/fake-bin"
    repo="$scratch/cold-cache-repo"
    mkdir -p "$fake_bin"
    _pgbdp_make_fake_tmux "$fake_bin"
    _pgbdp_make_repo "$repo" 'summit-quarrycrest-first'

    local out git_line
    out=$(_pgbdp_run "$repo_root" "$fake_bin" "$repo" "$scratch/cache" '%1')
    git_line=$(printf '%s\n' "$out" | grep -F 'git   ' | head -n1)

    if printf '%s' "$git_line" | grep -qiE 'pending|checking'; then
        printf 'first_call_has_pending_indicator\t%s\n' 'yes'
    else
        printf 'first_call_has_pending_indicator\t%s\n' 'no'
    fi

    if printf '%s' "$git_line" | grep -qF 'summit-quarrycrest-first'; then
        printf 'first_call_no_real_branch\t%s\n' 'no'
    else
        printf 'first_call_no_real_branch\t%s\n' 'yes'
    fi

    if printf '%s' "$git_line" | grep -qF 'clean'; then
        printf 'first_call_no_clean\t%s\n' 'no'
    else
        printf 'first_call_no_clean\t%s\n' 'yes'
    fi

    if printf '%s' "$git_line" | grep -qF 'uncommitted'; then
        printf 'first_call_no_uncommitted\t%s\n' 'no'
    else
        printf 'first_call_no_uncommitted\t%s\n' 'yes'
    fi
}
