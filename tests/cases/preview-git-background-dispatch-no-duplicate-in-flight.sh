#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-no-duplicate-in-flight.sh —
# RED-phase test for the not-yet-implemented background git dispatch (see
# preview-git-background-dispatch-pending-on-cold-cache.sh's header for the
# full starvation-bug account this feature fixes,
# specs/003-three-pane-layout/research.md R1).
#
# THE PROPERTY UNDER TEST: fzf re-invokes scripts/preview.sh roughly once a
# second regardless of selection (research.md R1). While a background
# worker dispatched for a given directory is still in flight, a SECOND,
# SUBSEQUENT invocation for the SAME directory (the next `every(1)` tick,
# selection unchanged, memo still not yet populated) must NOT dispatch a
# second, redundant worker for the identical lookup — a lock/in-flight
# marker must prevent that — and BOTH calls must still render the pending
# state correctly (never blank, never wrong data), since neither has a
# completed result to show yet.
#
# CURRENT (pre-implementation) BEHAVIOUR: scripts/preview.sh has no
# dispatch mechanism, and therefore no lock, at all today — every call runs
# the lookup inline and to completion, so "dispatch count" as this file
# defines it (increments of a counter file inside the fake tmux shim's own
# `run-shell` case) is 0 after any number of calls, never 1. This test is
# expected to FAIL until the dispatch-with-lock behaviour is built.
#
# TMUX: a throwaway executable `tmux` shim, `display-message`/
# `capture-pane` identical in shape to this suite's other git-case shims.
# Its `run-shell` case is DELIBERATELY different from the sibling
# pending/resolves-on-next-tick files' own: it accepts (and discards) the
# dispatched shell command WITHOUT EVER RUNNING IT, incrementing only a
# separate counter file this test reads back directly — so the "in flight"
# condition persists across both calls in this file (the lookup never
# resolves), which is exactly the condition needed to prove no SECOND
# dispatch happens while a first is still outstanding. Never starts any
# real tmux process or server.
#
# ISOLATION: everything this case creates or touches lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual(),
# the same pattern this suite's other git cases already use. $XDG_CACHE_HOME
# is overridden everywhere (never the real user cache directory); the
# dispatch counter file lives OUTSIDE $XDG_CACHE_HOME, in the scratch
# directory directly, so this test can read it without any assumption about
# where or how the real implementation's own lock file is named or shaped.
# No fixture value here is a real client name, project name or home path.

# _pgbdd_make_fake_tmux DIR COUNTER_ENV_VALUE — writes an executable `tmux`
# shim into DIR whose `run-shell` case increments the counter file named by
# $TMUXAI_TEST_DISPATCH_COUNTER (read from the environment at call time, not
# baked into the shim) and otherwise discards the dispatched command
# entirely — the lookup this shim stands in for never resolves. Never
# starts any real tmux process or server.
_pgbdd_make_fake_tmux() {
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
        # Deliberately never executes the dispatched command: the
        # "lookup still in flight" state must persist across every call in
        # this test file.
        _pgbdd_n=0
        if [ -f "$TMUXAI_TEST_DISPATCH_COUNTER" ]; then
            _pgbdd_n=$(cat "$TMUXAI_TEST_DISPATCH_COUNTER")
        fi
        _pgbdd_n=$((_pgbdd_n + 1))
        printf '%s' "$_pgbdd_n" >"$TMUXAI_TEST_DISPATCH_COUNTER"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pgbdd_make_repo DIR BRANCH — a real, throwaway git repository at DIR,
# checked out to BRANCH. Identity is set repository-LOCAL only, never
# global or system config.
_pgbdd_make_repo() {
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

# _pgbdd_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF COUNTER —
# runs scripts/preview.sh for real (unmodified), with FAKE_BIN first on
# PATH so no real tmux is ever invoked, TARGET_PATH reported as the
# highlighted pane's working directory, a scratch CACHE_DIR, and COUNTER
# exported as $TMUXAI_TEST_DISPATCH_COUNTER for the shim's own run-shell
# case to increment. Writes the rendered output to standard output.
_pgbdd_run() {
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
    printf 'dispatch_count_after_two_calls\t%s\n' 1
    printf 'first_call_pending_not_blank\t%s\n' 'yes'
    printf 'first_call_no_real_branch\t%s\n' 'yes'
    printf 'second_call_pending_not_blank\t%s\n' 'yes'
    printf 'second_call_no_real_branch\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo cache counter
    fake_bin="$scratch/fake-bin"
    repo="$scratch/in-flight-repo"
    cache="$scratch/cache"
    counter="$scratch/dispatch-counter"
    mkdir -p "$fake_bin"
    _pgbdd_make_fake_tmux "$fake_bin"
    _pgbdd_make_repo "$repo" 'palisade-northcairn-inflight'

    local out1 out2 git_line1 git_line2 final_count

    out1=$(_pgbdd_run "$repo_root" "$fake_bin" "$repo" "$cache" '%1' \
        "$counter")
    out2=$(_pgbdd_run "$repo_root" "$fake_bin" "$repo" "$cache" '%1' \
        "$counter")

    if [ -f "$counter" ]; then
        final_count=$(cat "$counter")
    else
        final_count=0
    fi
    printf 'dispatch_count_after_two_calls\t%s\n' "$final_count"

    git_line1=$(printf '%s\n' "$out1" | grep -F 'git   ' | head -n1)
    if [ -n "$git_line1" ]; then
        printf 'first_call_pending_not_blank\t%s\n' 'yes'
    else
        printf 'first_call_pending_not_blank\t%s\n' 'no'
    fi
    if printf '%s' "$git_line1" | grep -qF 'palisade-northcairn-inflight'
    then
        printf 'first_call_no_real_branch\t%s\n' 'no'
    else
        printf 'first_call_no_real_branch\t%s\n' 'yes'
    fi

    git_line2=$(printf '%s\n' "$out2" | grep -F 'git   ' | head -n1)
    if [ -n "$git_line2" ]; then
        printf 'second_call_pending_not_blank\t%s\n' 'yes'
    else
        printf 'second_call_pending_not_blank\t%s\n' 'no'
    fi
    if printf '%s' "$git_line2" | grep -qF 'palisade-northcairn-inflight'
    then
        printf 'second_call_no_real_branch\t%s\n' 'no'
    else
        printf 'second_call_no_real_branch\t%s\n' 'yes'
    fi
}
