#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-fallback-when-run-shell-unavailable.sh
# — regression/forward-guard test for the not-yet-implemented background
# git dispatch (see preview-git-background-dispatch-pending-on-cold-cache.sh's
# header for the full starvation-bug account this feature fixes,
# specs/003-three-pane-layout/research.md R1).
#
# THE PROPERTY UNDER TEST: if the dispatch mechanism itself is completely
# broken or unavailable (`tmux run-shell` rejected/unsupported — this file's
# own fake `tmux` shim implements ONLY `display-message`/`capture-pane`,
# exiting 1 for anything else, byte-for-byte the same shim shape this
# suite's four EXISTING, PROTECTED git-case files already use:
# tests/cases/preview-git-filter-name-collision-bypass.sh,
# tests/cases/preview-git-memo-stale-across-directory-change.sh,
# tests/cases/preview-git-memo-tab-embedded-path-no-false-branch.sh and
# tests/cases/preview-git-submodule-filter-executed.sh), scripts/preview.sh
# must still render a correct, immediate git status line in exactly ONE
# synchronous call — the same behaviour those four files already prove
# scripts/preview.sh has TODAY, unconditionally. This file's job, once the
# background-dispatch feature exists, is to guard that a dispatch attempt
# that fails outright degrades back to that same synchronous path rather
# than leaving the git line permanently stuck on "pending" or blank.
#
# HONESTLY NOTED, PER THIS TASK'S OWN RED-PHASE REQUIREMENT: this specific
# property is ALREADY TRUE TODAY, and this file is measured (immediately
# below, before being handed off) to PASS against the current,
# pre-implementation scripts/preview.sh — not a RED case in the strict
# sense the rest of this task's new files are. The reason is structural,
# not a test bug: today's scripts/preview.sh has no dispatch attempt to
# fall BACK FROM at all — every call already runs the git lookup inline,
# synchronously, in one call, which is exactly what this file checks for.
# There is currently nothing this shim's run-shell-rejecting behaviour
# could break, since scripts/preview.sh never calls run-shell in the first
# place. This file is written now, alongside the other new RED-phase files
# in this task, precisely so it is IN PLACE, unmodified, the moment the
# background-dispatch feature lands — at which point it starts doing real
# work: guarding that the new dispatch code path, when it cannot dispatch
# at all, still degrades to the correct synchronous behaviour these four
# protected tests, and this one, already pin down. It is a forward-looking
# safety net, following exactly the same shape the four PROTECTED files
# above already use for their own already-fixed defects (their own header
# comments: "THIS TEST is now a regression guard... not a RED case").
#
# THIS FILE DOES NOT MODIFY, AND IS NOT ONE OF, THE FOUR PROTECTED FILES
# NAMED ABOVE. It is a new, fifth file with the identical shim idiom,
# written specifically for the not-yet-built dispatch feature's own
# fallback contract.
#
# ISOLATION: identical scheme to this suite's other git cases — everything
# lives under one mktemp -d scratch directory, removed via a RETURN trap
# inside actual(). $XDG_CACHE_HOME is overridden everywhere, git identity
# is repository-LOCAL only, and the branch name is distinctive and neither
# "clean" nor "uncommitted".

# _pgbfb_make_fake_tmux DIR — byte-for-byte the same shim shape as this
# suite's four protected git-case files' own: only `display-message` and
# `capture-pane` are implemented; anything else, including any attempt at
# `run-shell`, exits 1 — the "dispatch mechanism completely
# broken/unavailable" condition this file exists to prove a correct
# fallback against. Never starts any real tmux process or server.
_pgbfb_make_fake_tmux() {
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

# _pgbfb_make_repo DIR BRANCH — a real, throwaway git repository at DIR,
# checked out to BRANCH, with an uncommitted change on top of one commit.
# Identity is set repository-LOCAL only, never global or system config.
_pgbfb_make_repo() {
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

# _pgbfb_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), identical shape to this
# suite's other git-case helpers.
_pgbfb_run() {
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
    printf 'single_call_shows_real_branch\t%s\n' 'yes'
    printf 'single_call_shows_uncommitted\t%s\n' 'yes'
    printf 'single_call_no_pending_indicator\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo
    fake_bin="$scratch/fake-bin"
    repo="$scratch/fallback-repo"
    mkdir -p "$fake_bin"
    _pgbfb_make_fake_tmux "$fake_bin"
    _pgbfb_make_repo "$repo" 'wayfarer-copperbrook-fallback'

    local out git_line
    out=$(_pgbfb_run "$repo_root" "$fake_bin" "$repo" "$scratch/cache" '%1')
    git_line=$(printf '%s\n' "$out" | grep -F 'git   ' | head -n1)

    if printf '%s' "$git_line" | grep -qF 'wayfarer-copperbrook-fallback'
    then
        printf 'single_call_shows_real_branch\t%s\n' 'yes'
    else
        printf 'single_call_shows_real_branch\t%s\n' 'no'
    fi

    if printf '%s' "$git_line" | grep -qF 'uncommitted'; then
        printf 'single_call_shows_uncommitted\t%s\n' 'yes'
    else
        printf 'single_call_shows_uncommitted\t%s\n' 'no'
    fi

    if printf '%s' "$git_line" | grep -qiE 'pending|checking'; then
        printf 'single_call_no_pending_indicator\t%s\n' 'no'
    else
        printf 'single_call_no_pending_indicator\t%s\n' 'yes'
    fi
}
