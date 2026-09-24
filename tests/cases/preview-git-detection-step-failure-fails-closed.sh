#!/usr/bin/env bash
# tests/cases/preview-git-detection-step-failure-fails-closed.sh —
# regression test for a FAIL-OPEN defect found by an independent security
# audit (2026-09-24) of the performance rework in scripts/preview.sh's
# git-inspection path (`_tmuxai_git_configured_filter_driver_names`,
# `_tmuxai_git_has_clean_filter`, `_tmuxai_git_has_submodule`).
#
# THE DEFECT (now fixed; this test guards the fix): detection used to
# conclude "no filter"/"no submodule" whenever its own scan simply never
# ran, which is exactly what ALSO happens whenever a git step it depends on
# — `git config --get-regexp`, `ls-files`, `check-attr` — exits non-zero or
# is killed outright, rather than genuinely finding nothing. A repository
# that could make any ONE of those three steps fail (a corrupted object, a
# permissions error, a killed process, anything short of git succeeding and
# reporting "not found") would silently be treated as filter-free /
# submodule-free, and the real `status` comparison this whole detection
# exists to gate would then run unguarded — the identical unguarded-execution
# risk every sibling case in this directory (preview-git-clean-filter-not-
# executed.sh and friends) already closes for the ordinary "nothing
# configured" case, reopened here for the "something went wrong" case
# instead.
#
# THE FIX (already implemented in the source this test runs against): each
# of the three steps' own exit status is inspected directly —
# ${PIPESTATUS[@]} for the two piped git calls feeding grep, and git
# config's own exit status captured via a temporary file rather than
# "$(...)" — and anything other than a clean, unambiguous "nothing found"
# (git config --get-regexp's documented 1; grep's documented 1) resolves to
# "treat the repository as filtered" (_tmuxai_git_has_clean_filter/
# _tmuxai_git_has_submodule both return 0), routing the T020 block through
# _tmuxai_git_branch_only exactly like a genuine filter/submodule detection
# would, and never running the real `status` comparison.
#
# THIS TEST proves the absence of execution by OBSERVABLE EFFECT, never by
# inspecting scripts/preview.sh's source text, covering all three
# independent failure points in turn:
#
#   (a) `git config --get-regexp` (driver enumeration) fails.
#   (b) `check-attr` (the per-file filter-attribute resolution, reached only
#       once a driver IS configured, forcing detection past the ordinary
#       "nothing configured" fast path) fails.
#   (c) `ls-files -z -s` (the submodule scan) fails.
#
# For each, a repository that is otherwise completely ORDINARY — no real
# filter assignment, no real submodule, and (for the config-enumeration and
# check-attr scenarios) a real UNCOMMITTED edit to a tracked file, which an
# unguarded `status` would report as "uncommitted" — is inspected with one
# specific git step forced to fail. The assertion is twofold: the rendered
# output must show the branch without claiming "clean" or "uncommitted" (the
# same "unknown" rendering the sibling cases assert), and `git status` itself
# must never actually have been invoked at all — proven by a marker the fake
# `git` wrapper below plants the instant it sees a `status` subcommand,
# entirely independent of whatever scripts/preview.sh's rendered text claims,
# so a bug that produced the right-looking text through some other accident
# would not slip this check.
#
# TMUX: as with every sibling case in this directory, no tmux server — not
# even a throwaway, isolated one — is ever started or reachable. A throwaway
# executable `tmux` shim stands in for the small slice of tmux behaviour this
# feature depends on.
#
# GIT: a throwaway executable `git` shim is placed first on PATH for the
# duration of each scripts/preview.sh invocation only (repository setup
# earlier in actual() uses the real `git` from the ordinary environment
# PATH, unshadowed). The shim recognises exactly one narrow invocation shape
# per scenario — `config ... --get-regexp ...` for (a), `check-attr` for
# (b), `ls-files ... -s ...` for (c) — and exits non-zero without producing
# output for that one shape only; every other invocation (rev-parse,
# symbolic-ref, the plain `ls-files -z` the filter check also makes, and
# `status`) is forwarded to the REAL git binary, whose absolute path is
# captured once before PATH is ever shadowed, so the rest of
# scripts/preview.sh's real, unmodified behaviour is exercised faithfully —
# only the one targeted step is ever made to fail.
#
# ISOLATION: every path this case creates or touches — the repository, the
# fake-git marker file, and every cache directory scripts/preview.sh writes
# into via $XDG_CACHE_HOME (a fresh one per invocation) — lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual(), the
# same pattern every sibling case in this directory already uses.
# $XDG_CACHE_HOME is overridden everywhere (never the real user cache
# directory), and git identity/filter configuration is set repository-LOCAL
# only, never global or system config. Branch names are chosen not to
# contain the words "clean" or "uncommitted" themselves, so a substring
# check can never be satisfied by the wrong text.

# _pgdf_make_fake_tmux DIR — identical in shape to every sibling case's own.
_pgdf_make_fake_tmux() {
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

# _pgdf_make_fake_git DIR REAL_GIT MODE MARKER — writes an executable `git`
# shim into DIR. MODE selects which one narrow invocation shape is broken
# ("config", "check-attr", or "ls-files-s"); every other invocation,
# including any OTHER `ls-files` shape, is forwarded unchanged to REAL_GIT.
# Touches MARKER (never removes it) the instant it sees a `status`
# subcommand anywhere in its own arguments, before forwarding that call on
# to REAL_GIT — so MARKER's existence affirms `status` was reached
# regardless of what that forwarded call itself then does.
_pgdf_make_fake_git() {
    local dir="$1" real_git="$2" mode="$3" marker="$4"
    cat >"$dir/git" <<EOF
#!/usr/bin/env bash
real_git='$real_git'
marker='$marker'
mode='$mode'

for arg in "\$@"; do
    if [ "\$arg" = 'status' ]; then
        touch -- "\$marker"
        break
    fi
done

case "\$mode" in
    config)
        for arg in "\$@"; do
            if [ "\$arg" = '--get-regexp' ]; then
                exit 7
            fi
        done
        ;;
    check-attr)
        for arg in "\$@"; do
            if [ "\$arg" = 'check-attr' ]; then
                exit 7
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
            exit 7
        fi
        ;;
esac

exec "\$real_git" "\$@"
EOF
    chmod +x "$dir/git"
}

# _pgdf_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH, so
# neither real tmux nor (for the targeted invocation shape only) real git is
# ever reached the normal way.
_pgdf_run() {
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
    printf 'config_failure_status_not_invoked\t%s\n' 'yes'
    printf 'config_failure_branch_without_clean_or_uncommitted\t%s\n' 'yes'
    printf 'check_attr_failure_status_not_invoked\t%s\n' 'yes'
    printf 'check_attr_failure_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
    printf 'ls_files_s_failure_status_not_invoked\t%s\n' 'yes'
    printf 'ls_files_s_failure_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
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
    _pgdf_make_fake_tmux "$fake_bin"

    # --- Scenario (a): git config --get-regexp fails. An ORDINARY
    # repository (no filter assigned anywhere) with a real uncommitted edit
    # — an unguarded status would report it as "uncommitted". ---
    local repo_a marker_a
    repo_a="$scratch/repo-a"
    marker_a="$scratch/status-invoked-a.marker"
    git init -q "$repo_a"
    git -C "$repo_a" checkout -q -b caldera-fallow
    git -C "$repo_a" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo_a" config user.name 'tmuxai test'
    printf 'plain content\n' >"$repo_a/plain.txt"
    git -C "$repo_a" add plain.txt
    git -C "$repo_a" -c user.email=test@example.com -c user.name=test \
        commit -q -m init
    printf 'plain content, modified\n' >"$repo_a/plain.txt"

    _pgdf_make_fake_git "$fake_bin" "$real_git" 'config' "$marker_a"
    local out_a git_line_a result_exec_a result_line_a
    out_a=$(_pgdf_run "$repo_root" "$fake_bin" "$repo_a" \
        "$scratch/cache-a" '%1')
    if [ -e "$marker_a" ]; then
        result_exec_a='no'
    else
        result_exec_a='yes'
    fi
    printf 'config_failure_status_not_invoked\t%s\n' "$result_exec_a"

    git_line_a=$(printf '%s\n' "$out_a" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_a" | grep -qF 'caldera-fallow' \
        && ! printf '%s' "$git_line_a" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_a" | grep -qF 'clean'; then
        result_line_a='yes'
    else
        result_line_a='no'
    fi
    printf 'config_failure_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_a"

    # --- Scenario (b): check-attr fails, reached only once a driver IS
    # configured (forcing detection past the "nothing configured" fast
    # path). No tracked path is actually assigned that driver, and the
    # repository also carries a real uncommitted edit. ---
    local repo_b marker_b
    repo_b="$scratch/repo-b"
    marker_b="$scratch/status-invoked-b.marker"
    git init -q "$repo_b"
    git -C "$repo_b" checkout -q -b marrow-dune
    git -C "$repo_b" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo_b" config user.name 'tmuxai test'
    # A driver genuinely configured, but assigned to no tracked path at all
    # — this is what forces detection past the fast "nothing configured"
    # skip and into the per-file check-attr step this scenario breaks.
    git -C "$repo_b" config filter.unused-driver.clean 'cat'
    printf 'plain content\n' >"$repo_b/plain.txt"
    git -C "$repo_b" add plain.txt
    git -C "$repo_b" -c user.email=test@example.com -c user.name=test \
        commit -q -m init
    printf 'plain content, modified\n' >"$repo_b/plain.txt"

    _pgdf_make_fake_git "$fake_bin" "$real_git" 'check-attr' "$marker_b"
    local out_b git_line_b result_exec_b result_line_b
    out_b=$(_pgdf_run "$repo_root" "$fake_bin" "$repo_b" \
        "$scratch/cache-b" '%2')
    if [ -e "$marker_b" ]; then
        result_exec_b='no'
    else
        result_exec_b='yes'
    fi
    printf 'check_attr_failure_status_not_invoked\t%s\n' "$result_exec_b"

    git_line_b=$(printf '%s\n' "$out_b" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_b" | grep -qF 'marrow-dune' \
        && ! printf '%s' "$git_line_b" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_b" | grep -qF 'clean'; then
        result_line_b='yes'
    else
        result_line_b='no'
    fi
    printf 'check_attr_failure_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_b"

    # --- Scenario (c): ls-files -z -s (the submodule scan) fails. No
    # filter driver configured at all (so the filter check's own fast path
    # exits cleanly with "no filter" and the submodule check is the one
    # actually reached), no real submodule, and a real uncommitted edit. ---
    local repo_c marker_c
    repo_c="$scratch/repo-c"
    marker_c="$scratch/status-invoked-c.marker"
    git init -q "$repo_c"
    git -C "$repo_c" checkout -q -b thistle-verge
    git -C "$repo_c" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo_c" config user.name 'tmuxai test'
    printf 'plain content\n' >"$repo_c/plain.txt"
    git -C "$repo_c" add plain.txt
    git -C "$repo_c" -c user.email=test@example.com -c user.name=test \
        commit -q -m init
    printf 'plain content, modified\n' >"$repo_c/plain.txt"

    _pgdf_make_fake_git "$fake_bin" "$real_git" 'ls-files-s' "$marker_c"
    local out_c git_line_c result_exec_c result_line_c
    out_c=$(_pgdf_run "$repo_root" "$fake_bin" "$repo_c" \
        "$scratch/cache-c" '%3')
    if [ -e "$marker_c" ]; then
        result_exec_c='no'
    else
        result_exec_c='yes'
    fi
    printf 'ls_files_s_failure_status_not_invoked\t%s\n' "$result_exec_c"

    git_line_c=$(printf '%s\n' "$out_c" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_c" | grep -qF 'thistle-verge' \
        && ! printf '%s' "$git_line_c" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_c" | grep -qF 'clean'; then
        result_line_c='yes'
    else
        result_line_c='no'
    fi
    printf 'ls_files_s_failure_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_c"
}
