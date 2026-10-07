#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-superseded-worker-no-overwrite.sh
# — RED-phase test for the not-yet-implemented background git dispatch (see
# preview-git-background-dispatch-pending-on-cold-cache.sh's header for the
# full starvation-bug account this feature fixes,
# specs/003-three-pane-layout/research.md R1).
#
# THE PROPERTY UNDER TEST (the "self-abandon" correctness property): a
# worker dispatched for one directory (A) may still be running when a LATER
# dispatch, for a different directory (B), starts and becomes the one whose
# result the user actually cares about next. If A's worker eventually
# completes AFTER B's own worker has already published B's correct result,
# A's late completion must NOT clobber B's fresher, currently-relevant
# result in the shared git-status memo cache — it must recognise it has
# been superseded (via a token comparison against whatever lock/marker the
# implementation uses) and abandon silently, writing nothing. The task's
# own instruction is explicit that the exact mechanism (what the token is,
# where it lives) is an implementation choice; what must hold, and is
# tested here, is the purely OBSERVABLE guarantee: once B's worker has
# written B's own real data, a late, superseded completion of A's worker
# must never cause the cache to show A's branch where B's is expected.
#
# CURRENT (pre-implementation) BEHAVIOUR: scripts/preview.sh has no
# dispatch mechanism, and therefore no token/self-abandon check, at all
# today — the git-status memo cache is written unconditionally, synchronously,
# by whichever invocation last ran the T020 block, with no notion of being
# "superseded." This test drives that existing unconditional-write behaviour
# through a scripted late-completion race (see TMUX below) and is expected
# to FAIL until self-abandon is built: today, A's forced-late write
# unconditionally overwrites whatever B's own worker already wrote.
#
# TMUX: a throwaway executable `tmux` shim whose `run-shell` case, unlike
# the sibling pending/resolves-on-next-tick files' own (which execute the
# dispatched command immediately) and unlike the no-duplicate-in-flight/
# stale-lock files' own (which discard it), instead SAVES the dispatched
# shell command verbatim to its own file under a job queue directory
# ($TMUXAI_TEST_JOB_DIR, one file per dispatch, read from the environment at
# call time) WITHOUT running it. This lets this test file control, itself,
# exactly when — and in what order — each dispatched "worker" actually
# executes, by running the saved job files back with `bash` at whatever
# point in the scenario this test chooses, which is the only way to force a
# specific, otherwise-timing-dependent completion order (A's worker
# finishing strictly AFTER B's) deterministically from a test. Never starts
# any real tmux process or server.
#
# ISOLATION: everything this case creates or touches lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual().
# $XDG_CACHE_HOME is overridden everywhere (never the real user cache
# directory); the job queue directory lives OUTSIDE $XDG_CACHE_HOME, in the
# scratch directory directly. Branch names for A and B are pairwise
# non-overlapping (no one name is a substring of the other) and neither
# contains "clean"/"uncommitted", so a substring check can never be
# satisfied by the wrong text. No fixture value here is a real client name,
# project name or home path.

# _pgbso_make_fake_tmux DIR — writes an executable `tmux` shim into DIR
# whose `run-shell` case saves the dispatched shell command to its own file
# under $TMUXAI_TEST_JOB_DIR instead of running it. `display-message`/
# `capture-pane` are identical in shape to this suite's other git-case
# shims. Never starts any real tmux process or server.
_pgbso_make_fake_tmux() {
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
        _pgbso_cmd=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -b) shift ;;
                -t | -c | -d) shift 2 ;;
                *) _pgbso_cmd="$1"; shift ;;
            esac
        done
        mkdir -p "$TMUXAI_TEST_JOB_DIR"
        printf '%s\n' "$_pgbso_cmd" \
            >"$TMUXAI_TEST_JOB_DIR/job-$$-$RANDOM.sh"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pgbso_make_repo DIR BRANCH — a real, throwaway git repository at DIR,
# checked out to BRANCH. Identity is set repository-LOCAL only, never
# global or system config.
_pgbso_make_repo() {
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

# _pgbso_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF JOB_DIR — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, a scratch CACHE_DIR, and JOB_DIR exported as
# $TMUXAI_TEST_JOB_DIR for the shim's own run-shell case to save dispatched
# commands into. Writes the rendered output to standard output.
_pgbso_run() {
    local repo_root="$1" fake_bin="$2" target_path="$3" cache_dir="$4" \
        pane_ref="$5" job_dir="$6"

    mkdir -p "$cache_dir"

    (
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        TMUXAI_TEST_JOB_DIR="$job_dir"
        NO_COLOR=1
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME TMUXAI_TEST_JOB_DIR \
            NO_COLOR
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" "$pane_ref" 2>/dev/null
    )
}

# _pgbso_run_newest_job JOB_DIR — runs the most-recently-created job file
# under JOB_DIR (there may be more than one queued by this point in the
# scenario; "newest" picks out whichever dispatch this call site means to
# force-complete). No-op if JOB_DIR holds no job file yet.
_pgbso_run_newest_job() {
    local job_dir="$1" newest
    newest=$(ls -t -- "$job_dir"/job-*.sh 2>/dev/null | head -n1)
    if [ -n "$newest" ]; then
        bash "$newest" >/dev/null 2>&1
    fi
}

expected() {
    printf 'dispatch_a_queued_via_run_shell\t%s\n' 'yes'
    printf 'dispatch_b_queued_via_run_shell\t%s\n' 'yes'
    printf 'cache_never_contains_stale_branch_after_late_completion\t%s\n' \
        'yes'
    printf 'cache_still_shows_fresh_branch_after_late_completion\t%s\n' \
        'yes'
    printf 'followup_call_for_fresh_path_shows_fresh_branch\t%s\n' 'yes'
    printf 'followup_call_for_fresh_path_no_stale_branch\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo_a repo_b cache job_dir
    fake_bin="$scratch/fake-bin"
    repo_a="$scratch/repo-a-stale"
    repo_b="$scratch/repo-b-fresh"
    cache="$scratch/cache"
    job_dir="$scratch/jobs"
    mkdir -p "$fake_bin"
    _pgbso_make_fake_tmux "$fake_bin"
    _pgbso_make_repo "$repo_a" 'quicksilver-embervale-stale'
    _pgbso_make_repo "$repo_b" 'coralspire-thistledown-fresh'

    # Dispatch A: cache miss for repo_a, queues (but does not run) A's own
    # worker job.
    _pgbso_run "$repo_root" "$fake_bin" "$repo_a" "$cache" '%1' "$job_dir" \
        >/dev/null

    # PRECONDITION: this whole scenario only exercises the "self-abandon"
    # race it is meant to when preview.sh actually dispatched A's lookup
    # through tmux run-shell (i.e. a job file now exists) rather than
    # running it inline and synchronously the way today's pre-feature
    # implementation does. Checked explicitly, as its own assertion, so a
    # RED result here is unambiguously attributable to "no dispatch
    # mechanism exists yet" rather than silently making every assertion
    # below it vacuously true.
    local jobs_after_a
    jobs_after_a=$(ls -1 -- "$job_dir"/job-*.sh 2>/dev/null | wc -l)
    if [ "$jobs_after_a" -ge 1 ]; then
        printf 'dispatch_a_queued_via_run_shell\t%s\n' 'yes'
    else
        printf 'dispatch_a_queued_via_run_shell\t%s\n' 'no'
    fi

    # Dispatch B: cache miss for repo_b (a DIFFERENT directory — the
    # "cursor moved to a different, currently-relevant pane" scenario this
    # task's own description names), sharing the same cache. Queues (but
    # does not run) B's own worker job, superseding whatever "currently in
    # flight" state A's own dispatch left behind.
    _pgbso_run "$repo_root" "$fake_bin" "$repo_b" "$cache" '%2' "$job_dir" \
        >/dev/null

    local jobs_after_b
    jobs_after_b=$(ls -1 -- "$job_dir"/job-*.sh 2>/dev/null | wc -l)
    if [ "$jobs_after_b" -ge 2 ]; then
        printf 'dispatch_b_queued_via_run_shell\t%s\n' 'yes'
    else
        printf 'dispatch_b_queued_via_run_shell\t%s\n' 'no'
    fi

    # B's worker completes FIRST — the fresher, currently-relevant result
    # is published to the shared cache.
    _pgbso_run_newest_job "$job_dir"
    # (the job just run was B's own, since it was queued most recently)

    # A's worker, superseded, is now force-completed LATE.
    local jobs_before jobs_after oldest_remaining
    # Re-derive A's own remaining job file directly: exactly two job files
    # were ever queued (A, then B); B's was just consumed above, so
    # whatever is left is A's.
    oldest_remaining=$(ls -t -- "$job_dir"/job-*.sh 2>/dev/null | tail -n1)
    if [ -n "$oldest_remaining" ]; then
        bash "$oldest_remaining" >/dev/null 2>&1
    fi

    # The cache file's raw bytes are the most format-agnostic observable
    # available: whatever internal shape the memo/lock ends up taking, a
    # published branch name's own text must appear in it verbatim (this is
    # already true of the current, pre-feature memo format — a
    # length-prefixed record still carries the branch text unobfuscated —
    # and is not expected to change under this feature, which only adds a
    # dispatch/lock layer in front of the same publish step).
    if grep -rqF 'quicksilver-embervale-stale' "$cache" 2>/dev/null; then
        printf 'cache_never_contains_stale_branch_after_late_completion\t%s\n' \
            'no'
    else
        printf 'cache_never_contains_stale_branch_after_late_completion\t%s\n' \
            'yes'
    fi

    if grep -rqF 'coralspire-thistledown-fresh' "$cache" 2>/dev/null; then
        printf 'cache_still_shows_fresh_branch_after_late_completion\t%s\n' \
            'yes'
    else
        printf 'cache_still_shows_fresh_branch_after_late_completion\t%s\n' \
            'no'
    fi

    # Corroborating, user-visible check: a follow-up call for repo_b (same
    # cache; a fresh job queue directory this time, since this call's own
    # dispatch — if it still needs one — must not interfere with the
    # already-exercised scenario above) must render repo_b's own branch,
    # never repo_a's, regardless of whether the memo already held B's
    # result or this call ends up dispatching (and, via this test's
    # synchronous-execution shim reused via a second, independent fake
    # tmux binary, resolving) a fresh lookup for it.
    local fake_bin2 out_followup git_line_followup
    fake_bin2="$scratch/fake-bin-followup"
    mkdir -p "$fake_bin2"
    cat >"$fake_bin2/tmux" <<'EOF'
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
        _cmd=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -b) shift ;;
                -t | -c | -d) shift 2 ;;
                *) _cmd="$1"; shift ;;
            esac
        done
        bash -c "$_cmd"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$fake_bin2/tmux"

    out_followup=$(_pgbso_run "$repo_root" "$fake_bin2" "$repo_b" "$cache" \
        '%2' "$scratch/jobs-followup")
    git_line_followup=$(printf '%s\n' "$out_followup" | grep -F 'git   ' \
        | head -n1)

    if printf '%s' "$git_line_followup" \
        | grep -qF 'coralspire-thistledown-fresh'; then
        printf 'followup_call_for_fresh_path_shows_fresh_branch\t%s\n' 'yes'
    else
        printf 'followup_call_for_fresh_path_shows_fresh_branch\t%s\n' 'no'
    fi

    if printf '%s' "$git_line_followup" \
        | grep -qF 'quicksilver-embervale-stale'; then
        printf 'followup_call_for_fresh_path_no_stale_branch\t%s\n' 'no'
    else
        printf 'followup_call_for_fresh_path_no_stale_branch\t%s\n' 'yes'
    fi
}
