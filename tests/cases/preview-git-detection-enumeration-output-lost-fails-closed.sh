#!/usr/bin/env bash
# tests/cases/preview-git-detection-enumeration-output-lost-fails-closed.sh —
# regression test for a narrower FAIL-OPEN gap (security audit, 2026-09-24)
# left in scripts/preview.sh's git-inspection path after the double-
# enumeration defect (guarded by the sibling case, preview-git-detection-
# step-failure-fails-closed.sh) was closed by moving to a SINGLE call to
# `_tmuxai_git_configured_filter_driver_names`.
#
# THE GAP (now fixed; this test guards the fix): once detection enumerates
# configured filter drivers only once, `_tmuxai_git_has_clean_filter` trusts
# that a reported "success" (exit status 0, "at least one non-empty name was
# found") is always paired with actual, usable name text on standard output.
# Nothing enforced that pairing at the call site itself. If the two ever
# came apart — the enumeration's own exit status says a driver exists, but
# the name text is empty, lost, or truncated by the time it is captured, for
# any reason including a defect elsewhere in this same file — the per-file
# `grep -f` match below would be handed a single EMPTY pattern, which can
# never exactly match any of `check-attr`'s own non-empty path/attribute/
# value records, so it would match nothing and conclude "no filter": the
# exact class of fail-open defect this whole detection path exists to close,
# reopened one layer further in than the sibling case already covers.
#
# (This exact shape was hit for real, not just theorised, immediately after
# the enumeration was narrowed to a single call: a PIPESTATUS-array read
# split across two separate assignment statements — the second of which is
# itself a plain command that resets PIPESTATUS to reflect only ITS OWN
# single-entry status — raised bash's own "unbound variable" diagnostic
# under this script's `set -u` on every call, which bash resolves in a
# non-interactive shell by exiting that call's own subshell outright,
# skipping every remaining `if`/`return` in the function and collapsing its
# result to a fixed, wrong status. This test's own SILENT_ENUMERATION mode —
# git config reporting success while printing nothing at all — reproduces
# the same "success claimed, no usable names delivered" shape by direct
# mocking, independent of which underlying cause produces it, and the
# stderr assertion below additionally pins down that specific diagnostic
# text directly, so a regression of that exact shell mistake fails this case
# even if some future change also happened to alter the detection outcome.)
#
# THE FIX (already implemented in the source this test runs against):
# `_tmuxai_git_has_clean_filter` no longer trusts a reported success at face
# value — after capturing the single enumeration call's own output, an EMPTY
# result is treated as ambiguous and resolves to "has a filter" (fail
# closed), exactly like any other enumeration inconsistency, never assumed
# safe merely because the exit status alone looked fine.
#
# THIS TEST proves the absence of execution by OBSERVABLE EFFECT, never by
# inspecting scripts/preview.sh's source text: an otherwise ORDINARY
# repository — no real filter assignment, no real submodule, and a real
# UNCOMMITTED edit to a tracked file, which an unguarded `status` would
# report as "uncommitted" — is inspected with the `config --get-regexp`
# step forced to exit 0 (success) while printing nothing. The assertion is
# threefold: the rendered output must show the branch without claiming
# "clean" or "uncommitted"; `git status` itself must never actually have
# been invoked at all, proven by a marker the fake `git` wrapper plants the
# instant it sees a `status` subcommand, entirely independent of the
# rendered text; and standard error must never contain a raw shell
# diagnostic naming PIPESTATUS or an unbound variable, which would mean this
# case's own regression reached the user's screen directly rather than
# being contained.
#
# TMUX: as with every sibling case in this directory, no tmux server — not
# even a throwaway, isolated one — is ever started or reachable. A
# throwaway executable `tmux` shim stands in for the small slice of tmux
# behaviour this feature depends on.
#
# GIT: a throwaway executable `git` shim is placed first on PATH for the
# duration of the scripts/preview.sh invocation only (repository setup
# earlier in actual() uses the real `git` from the ordinary environment
# PATH, unshadowed). It recognises exactly one narrow invocation shape —
# `config ... --get-regexp ...` — and exits 0 with no output for that one
# shape only; every other invocation (rev-parse, symbolic-ref, ls-files,
# check-attr, status) is forwarded unchanged to the REAL git binary, whose
# absolute path is captured once before PATH is ever shadowed, so the rest
# of scripts/preview.sh's real, unmodified behaviour is exercised
# faithfully — only the one targeted step's OUTPUT (never its exit status)
# is made to lie.
#
# ISOLATION: every path this case creates or touches — the repository, the
# fake-git marker file, and the cache directory scripts/preview.sh writes
# into via $XDG_CACHE_HOME (a fresh one for this invocation) — lives under
# one mktemp -d scratch directory, removed via a RETURN trap inside
# actual(), the same pattern every sibling case in this directory already
# uses. $XDG_CACHE_HOME is overridden (never the real user cache
# directory), and git identity/filter configuration is set repository-LOCAL
# only, never global or system config. The branch name is chosen not to
# contain the words "clean" or "uncommitted" themselves, so a substring
# check can never be satisfied by the wrong text.

# _pgeo_make_fake_tmux DIR — identical in shape to every sibling case's own.
_pgeo_make_fake_tmux() {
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

# _pgeo_make_fake_git DIR REAL_GIT MARKER — writes an executable `git` shim
# into DIR. Exits 0 with no output for a `config ... --get-regexp ...`
# invocation (success claimed, names lost); every other invocation is
# forwarded unchanged to REAL_GIT. Touches MARKER (never removes it) the
# instant it sees a `status` subcommand anywhere in its own arguments,
# before forwarding that call on to REAL_GIT — so MARKER's existence
# affirms `status` was reached regardless of what that forwarded call
# itself then does.
_pgeo_make_fake_git() {
    local dir="$1" real_git="$2" marker="$3"
    cat >"$dir/git" <<EOF
#!/usr/bin/env bash
real_git='$real_git'
marker='$marker'

for arg in "\$@"; do
    if [ "\$arg" = 'status' ]; then
        touch -- "\$marker"
        break
    fi
done

have_config=0
have_get_regexp=0
for arg in "\$@"; do
    [ "\$arg" = 'config' ] && have_config=1
    [ "\$arg" = '--get-regexp' ] && have_get_regexp=1
done
if [ "\$have_config" -eq 1 ] && [ "\$have_get_regexp" -eq 1 ]; then
    exit 0
fi

exec "\$real_git" "\$@"
EOF
    chmod +x "$dir/git"
}

# _pgeo_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF STDERR_FILE —
# runs scripts/preview.sh for real (unmodified), with FAKE_BIN first on
# PATH, so neither real tmux nor the one targeted git shape is ever reached
# the normal way. Standard error is captured to STDERR_FILE rather than
# discarded, so this case can inspect it for a raw shell diagnostic.
_pgeo_run() {
    local repo_root="$1" fake_bin="$2" target_path="$3" cache_dir="$4" \
        pane_ref="$5" stderr_file="$6"

    mkdir -p "$cache_dir"

    (
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" "$pane_ref" 2>"$stderr_file"
    )
}

expected() {
    printf 'status_not_invoked\t%s\n' 'yes'
    printf 'branch_without_clean_or_uncommitted\t%s\n' 'yes'
    printf 'no_shell_diagnostic_on_stderr\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch real_git
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)
    real_git=$(command -v git)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo marker stderr_file
    fake_bin="$scratch/fake-bin"
    repo="$scratch/repo"
    marker="$scratch/status-invoked.marker"
    stderr_file="$scratch/stderr.txt"
    mkdir -p "$fake_bin"
    _pgeo_make_fake_tmux "$fake_bin"

    # An ORDINARY repository (no filter assigned anywhere, no submodule)
    # with a real uncommitted edit — an unguarded status would report it as
    # "uncommitted", which is exactly what must not leak through if
    # detection fails closed correctly.
    git init -q "$repo"
    git -C "$repo" checkout -q -b windmere-shoal
    git -C "$repo" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo" config user.name 'tmuxai test'
    printf 'plain content\n' >"$repo/plain.txt"
    git -C "$repo" add plain.txt
    git -C "$repo" -c user.email=test@example.com -c user.name=test \
        commit -q -m init
    printf 'plain content, modified\n' >"$repo/plain.txt"

    _pgeo_make_fake_git "$fake_bin" "$real_git" "$marker"
    local out
    out=$(_pgeo_run "$repo_root" "$fake_bin" "$repo" "$scratch/cache" \
        '%1' "$stderr_file")

    local result_exec
    if [ -e "$marker" ]; then
        result_exec='no'
    else
        result_exec='yes'
    fi
    printf 'status_not_invoked\t%s\n' "$result_exec"

    local git_line result_line
    git_line=$(printf '%s\n' "$out" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line" | grep -qF 'windmere-shoal' \
        && ! printf '%s' "$git_line" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line" | grep -qF 'clean'; then
        result_line='yes'
    else
        result_line='no'
    fi
    printf 'branch_without_clean_or_uncommitted\t%s\n' "$result_line"

    local result_stderr
    if grep -qiE 'unbound variable|PIPESTATUS' "$stderr_file" 2>/dev/null; then
        result_stderr='no'
    else
        result_stderr='yes'
    fi
    printf 'no_shell_diagnostic_on_stderr\t%s\n' "$result_stderr"
}
