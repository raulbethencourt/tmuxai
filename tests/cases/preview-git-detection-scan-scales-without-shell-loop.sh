#!/usr/bin/env bash
# tests/cases/preview-git-detection-scan-scales-without-shell-loop.sh —
# regression test for a PERFORMANCE defect (owner-reported, 2026-09-24) in
# scripts/preview.sh's git-inspection path
# (_tmuxai_git_has_clean_filter/_tmuxai_git_has_submodule, near its
# "T020"/"Memoized Git Lookup" block).
#
# THE DEFECT (now fixed; this test guards the fix): both functions used to
# walk every one of a repository's tracked paths in a bash
# `while read -r -d ''` loop, once as a security-audit hardening measure
# against a hostile filter/submodule execution route. MEASURED directly
# against a real 159,258-tracked-file repository, outside of this test file:
# the two git calls feeding each loop together took roughly 0.2-0.3s, but
# the bash loops walking their output took roughly 5.2s EACH — ~10.4s total
# for one single preview render — even though the memo (T020) holds only one
# directory, so this cost repeated on every highlighted-pane change between
# two different directories, not merely on the first one. The information
# area rendered nothing until this finished.
#
# THE FIX (already implemented in the source this test runs against): the
# filter check now enumerates configured drivers cheaply from git's own
# CONFIGURATION first (no per-file cost at all) and skips the per-file scan
# entirely when nothing is configured — the ordinary case. When something is
# configured, and always for the submodule check (which has no equivalent
# config-side shortcut), the per-file question is answered by a single grep
# pass — a compiled tool — over the git output, never by a bash loop walking
# it one record at a time.
#
# PROPORTIONATE MEASUREMENT (this task's own explicit requirement: "it must
# not need a huge repository to run quickly, so find a proportionate way to
# make the slow path observable"): reproducing the original measurement
# directly would mean committing hundreds of thousands of real tracked files
# into a scratch repository — slow to set up and disk-heavy, the same
# "huge repository" problem this suite must not reintroduce just to prove a
# timing bound. Instead, a throwaway `git` shim (the same technique the
# fail-closed sibling case, preview-git-detection-step-failure-fails-closed.
# sh, and every other git-shimming case in this directory already use)
# intercepts only the two invocation shapes that feed the per-file scan —
# `check-attr --stdin -z filter` and `ls-files -z -s` — and fabricates
# 200,000 synthetic NUL-delimited records instantly via one `awk` BEGIN
# loop, all deliberately chosen to be worst-case non-matches (no configured
# driver name, no gitlink mode), forcing a full scan of every fabricated
# record with none short-circuiting early. Every OTHER invocation
# (rev-parse, symbolic-ref, config, the plain `ls-files -z` feeding
# check-attr, status) is forwarded unchanged to the real git binary, so the
# rest of scripts/preview.sh's real, unmodified logic runs against a
# genuinely tiny repository (a handful of real tracked files) — this exists
# purely so the fabricated volume can be dialled to the exact scale that
# makes a REINTRODUCED per-record shell loop unmistakably slow (a naive
# bash loop at the measured ~30 microseconds/iteration would take upwards of
# six seconds for 200,000 records — comfortably over this test's three
# second budget — while a single compiled-tool pass over the same volume
# finishes in well under a second), without this test file itself needing
# to run slowly or touch a large amount of disk.
#
# Two scenarios are covered, matching the two independent scan sites: the
# filter check (with a real driver configured, so its own cheap
# config-side skip cannot short the scan away — otherwise this would prove
# nothing about the scan's own speed) and the submodule check (always
# scanned, no equivalent skip). Both assert wall-clock duration, measured
# with bash's own $EPOCHREALTIME (no external `date`/`time` parsing
# needed), stays under a fixed, generous budget.
#
# TMUX: no tmux server — not even a throwaway, isolated one — is ever
# started or reachable, identical to every sibling case in this directory.

_pgss_make_fake_tmux() {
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

# _pgss_make_fake_git DIR REAL_GIT MODE COUNT — writes an executable `git`
# shim into DIR. MODE selects which one invocation shape is fabricated
# ("check-attr" or "ls-files-s"); every other invocation, including the
# plain `ls-files -z` shape the filter check also makes, is forwarded
# unchanged to REAL_GIT. The fabricated stream is generated by a single awk
# BEGIN loop — a compiled tool, not this shim's own shell — so producing
# COUNT records costs the shim itself only milliseconds regardless of size.
_pgss_make_fake_git() {
    local dir="$1" real_git="$2" mode="$3" count="$4"
    cat >"$dir/git" <<EOF
#!/usr/bin/env bash
real_git='$real_git'
mode='$mode'
count='$count'

case "\$mode" in
    check-attr)
        for arg in "\$@"; do
            if [ "\$arg" = 'check-attr' ]; then
                # path\0filter\0none\0 repeated COUNT times — "none" never
                # matches any real configured driver name, forcing a full
                # worst-case scan of every fabricated record.
                exec awk -v n="\$count" 'BEGIN {
                    for (i = 0; i < n; i++) {
                        printf "synthetic-path-%d%cfilter%cnone%c", \\
                            i, 0, 0, 0
                    }
                }'
            fi
        done
        ;;
    ls-files-s)
        have_ls_files=0
        have_s=0
        for arg in "\$@"; do
            [ "\$arg" = 'ls-files' ] && have_ls_files=1
            [ "\$arg" = '-s' ] && have_s=1
        done
        if [ "\$have_ls_files" -eq 1 ] && [ "\$have_s" -eq 1 ]; then
            # An ordinary (non-gitlink) mode on every fabricated record, so
            # none short-circuits the scan early.
            exec awk -v n="\$count" 'BEGIN {
                for (i = 0; i < n; i++) {
                    printf "100644 0000000000000000000000000000000000000000 0\\tsynthetic-path-%d%c", \\
                        i, 0
                }
            }'
        fi
        ;;
esac

exec "\$real_git" "\$@"
EOF
    chmod +x "$dir/git"
}

_pgss_run() {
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
    printf 'filter_scan_with_driver_configured_under_budget\t%s\n' 'yes'
    printf 'submodule_scan_under_budget\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch real_git
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)
    real_git=$(command -v git)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin
    fake_bin="$scratch/fake-bin"
    mkdir -p "$fake_bin"
    _pgss_make_fake_tmux "$fake_bin"

    local budget_seconds=3
    local record_count=200000

    # --- Scenario 1: filter check, with a real driver configured so the
    # cheap config-side skip cannot short the per-file scan away — the
    # fabricated check-attr stream is what is actually walked. ---
    local repo1
    repo1="$scratch/repo-filter"
    git init -q "$repo1"
    git -C "$repo1" checkout -q -b furlong-basin
    git -C "$repo1" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo1" config user.name 'tmuxai test'
    git -C "$repo1" config filter.unused-driver.clean 'cat'
    printf 'plain content\n' >"$repo1/plain.txt"
    git -C "$repo1" add plain.txt
    git -C "$repo1" -c user.email=test@example.com -c user.name=test \
        commit -q -m init

    _pgss_make_fake_git "$fake_bin" "$real_git" 'check-attr' "$record_count"
    local start1 end1 result1
    start1=$EPOCHREALTIME
    _pgss_run "$repo_root" "$fake_bin" "$repo1" \
        "$scratch/cache-filter" '%1' >/dev/null
    end1=$EPOCHREALTIME
    if awk -v s="$start1" -v e="$end1" -v b="$budget_seconds" \
        'BEGIN { exit !((e - s) < b) }'; then
        result1='yes'
    else
        result1='no'
    fi
    printf 'filter_scan_with_driver_configured_under_budget\t%s\n' \
        "$result1"

    # --- Scenario 2: submodule check — no equivalent config-side skip
    # exists, so this is always a full scan of the fabricated stream. No
    # filter driver configured here, so the filter check's own fast path
    # exits without ever reaching a per-file scan, isolating this
    # measurement to the submodule scan alone. ---
    local repo2
    repo2="$scratch/repo-submodule"
    git init -q "$repo2"
    git -C "$repo2" checkout -q -b tanglewood-reach
    git -C "$repo2" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo2" config user.name 'tmuxai test'
    printf 'plain content\n' >"$repo2/plain.txt"
    git -C "$repo2" add plain.txt
    git -C "$repo2" -c user.email=test@example.com -c user.name=test \
        commit -q -m init

    _pgss_make_fake_git "$fake_bin" "$real_git" 'ls-files-s' "$record_count"
    local start2 end2 result2
    start2=$EPOCHREALTIME
    _pgss_run "$repo_root" "$fake_bin" "$repo2" \
        "$scratch/cache-submodule" '%2' >/dev/null
    end2=$EPOCHREALTIME
    if awk -v s="$start2" -v e="$end2" -v b="$budget_seconds" \
        'BEGIN { exit !((e - s) < b) }'; then
        result2='yes'
    else
        result2='no'
    fi
    printf 'submodule_scan_under_budget\t%s\n' "$result2"
}
