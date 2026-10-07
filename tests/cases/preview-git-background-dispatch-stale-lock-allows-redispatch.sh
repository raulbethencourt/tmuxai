#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-stale-lock-allows-redispatch.sh
# — RED-phase test for the not-yet-implemented background git dispatch (see
# preview-git-background-dispatch-pending-on-cold-cache.sh's header for the
# full starvation-bug account this feature fixes,
# specs/003-three-pane-layout/research.md R1).
#
# THE PROPERTY UNDER TEST: the sibling file
# preview-git-background-dispatch-no-duplicate-in-flight.sh proves a lock/
# in-flight marker must prevent a SECOND dispatch while a first is still
# genuinely outstanding. That lock must not be permanent, though: a worker
# that dies, is orphaned, or never reports back for any reason must not
# wedge preview.sh into "pending" forever for that directory. This file
# proves the other half of that same property: once the marker is OLD
# enough (past whatever staleness ceiling the implementation settles on), a
# fresh call for the same directory must be allowed to dispatch again.
#
# THIS TASK'S OWN EXPLICIT ALLOWANCE (see its own description of this
# behaviour): "the exact mechanism is an implementation choice... if you
# need to control this, seed a marker file with an old timestamp using
# whatever mechanism proves necessary once the implementation exists; ...
# this test may need adjustment once the lock format is fixed by
# implementation." No lock file name, path or format exists yet to seed
# directly by name, so this file uses the least implementation-specific
# lever available: after the FIRST call creates whatever marker file(s) it
# creates (wherever they end up, inside $XDG_CACHE_HOME or elsewhere this
# test's own scratch tree), every file's own mtime is pushed far into the
# past (`touch -t`, year 2000) before the SECOND call — old enough to
# exceed any staleness ceiling a real implementation would plausibly choose
# (seconds to at most a few minutes, for a preview meant to recover within
# a handful of fzf `every(1)` ticks). If the real lock/marker turns out to
# live somewhere this backdating cannot reach, or to use a staleness signal
# other than mtime (a counter, a PID liveness check, an explicit deadline
# written into the file's own contents), this file's own backdating step
# will need to change to match — the OBSERVABLE property it exists to
# prove (a stale marker must not permanently block redispatch) does not.
#
# CURRENT (pre-implementation) BEHAVIOUR: scripts/preview.sh has no
# dispatch mechanism, and therefore no lock, at all today — every call
# dispatches nothing (counter stays 0 after any number of calls), so this
# test is expected to FAIL until the dispatch-with-staleness-ceiling
# behaviour is built.
#
# TMUX: identical counter-only, never-resolves `tmux` shim to the sibling
# preview-git-background-dispatch-no-duplicate-in-flight.sh file's own (not
# shared code — each test case file stands on its own). Never starts any
# real tmux process or server.
#
# ISOLATION: everything this case creates or touches lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual().
# $XDG_CACHE_HOME is overridden everywhere (never the real user cache
# directory); the dispatch counter file lives OUTSIDE $XDG_CACHE_HOME, in
# the scratch directory directly. No fixture value here is a real client
# name, project name or home path.

# _pgbds_make_fake_tmux DIR — identical shim shape to the sibling
# preview-git-background-dispatch-no-duplicate-in-flight.sh file's own; see
# that file's header for the never-resolves rationale. Never starts any
# real tmux process or server.
_pgbds_make_fake_tmux() {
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
        _pgbds_n=0
        if [ -f "$TMUXAI_TEST_DISPATCH_COUNTER" ]; then
            _pgbds_n=$(cat "$TMUXAI_TEST_DISPATCH_COUNTER")
        fi
        _pgbds_n=$((_pgbds_n + 1))
        printf '%s' "$_pgbds_n" >"$TMUXAI_TEST_DISPATCH_COUNTER"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pgbds_make_repo DIR BRANCH — a real, throwaway git repository at DIR,
# checked out to BRANCH. Identity is set repository-LOCAL only, never
# global or system config.
_pgbds_make_repo() {
    local dir="$1" branch="$2"
    git init -q "$dir"
    git -C "$dir" checkout -q -b "$branch"
    git -C "$dir" config user.email 'tmuxai-test@example.invalid'
    git -C "$dir" config user.name 'tmuxai test'
    printf 'content\n' >"$dir/file.txt"
    git -C "$dir" add file.txt
    git -C "$dir" -c user.email=test@example.com -c user.name=test \
        commit -q -m 'initial commit'
}

# _pgbds_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF COUNTER —
# identical shape to the sibling no-duplicate-in-flight file's own helper.
_pgbds_run() {
    local repo_root="$1" fake_bin="$2" target_path="$3" cache_dir="$4" \
        pane_ref="$5" counter="$6"

    mkdir -p "$cache_dir"

    (
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        TMUXAI_TEST_DISPATCH_COUNTER="$counter"
        NO_COLOR=1
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME \
            TMUXAI_TEST_DISPATCH_COUNTER NO_COLOR
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" "$pane_ref" 2>/dev/null
    )
}

expected() {
    printf 'dispatch_count_after_first_call\t%s\n' 1
    printf 'dispatch_count_after_stale_redispatch\t%s\n' 2
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo cache counter
    fake_bin="$scratch/fake-bin"
    repo="$scratch/stale-lock-repo"
    cache="$scratch/cache"
    counter="$scratch/dispatch-counter"
    mkdir -p "$fake_bin" "$cache"
    _pgbds_make_fake_tmux "$fake_bin"
    _pgbds_make_repo "$repo" 'meridian-southgale-stale'

    local count_after_first count_after_second

    _pgbds_run "$repo_root" "$fake_bin" "$repo" "$cache" '%1' \
        "$counter" >/dev/null
    if [ -f "$counter" ]; then
        count_after_first=$(cat "$counter")
    else
        count_after_first=0
    fi
    printf 'dispatch_count_after_first_call\t%s\n' "$count_after_first"

    # Push every file's mtime this first call could plausibly have created
    # or touched — under $XDG_CACHE_HOME and under the counter's own
    # directory — far into the past, so whatever staleness signal the real
    # implementation checks (assumed here to be file mtime; see this file's
    # own header for why, and what to change if that assumption turns out
    # wrong) reads as long expired.
    find "$cache" -type f -exec touch -t 200001010000 {} + 2>/dev/null
    find "$scratch" -maxdepth 1 -type f -exec touch -t 200001010000 {} + \
        2>/dev/null

    _pgbds_run "$repo_root" "$fake_bin" "$repo" "$cache" '%1' \
        "$counter" >/dev/null
    if [ -f "$counter" ]; then
        count_after_second=$(cat "$counter")
    else
        count_after_second=0
    fi
    printf 'dispatch_count_after_stale_redispatch\t%s\n' "$count_after_second"
}
