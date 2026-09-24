#!/usr/bin/env bash
# tests/cases/preview-git-detection-temp-files-not-leaked-on-kill.sh —
# regression test for a temporary-file LEAK (security audit, 2026-09-24) in
# scripts/preview.sh's git-inspection path
# (_tmuxai_git_configured_filter_driver_names /
# _tmuxai_git_has_clean_filter, near its "T020"/"Memoized Git Lookup"
# block).
#
# THE DEFECT (now fixed; this test guards the fix): both functions used to
# create a file with `mktemp`, read it back, and remove it with `rm -f` at
# every one of their own return points. The finder driving this preview
# command (fzf) kills and restarts it on every highlight change, so a kill
# landing between a function's own `mktemp` and its later `rm -f` — reached
# on every single invocation that does any real detection work, not a rare
# race — left that file behind under $TMPDIR. Over a long popup session,
# with the highlight moving repeatedly across panes whose working
# directories have a content filter configured, these accumulated without
# bound.
#
# THE FIX (already implemented in the source this test runs against):
# neither function creates a file any more. The first function streams
# git's own NUL-delimited config output directly into the loop that parses
# it via a plain shell pipe, never a file; the second function passes the
# first function's own output straight to `grep -f` via process
# substitution, also never a file. Nothing is created under $TMPDIR by this
# code path at all any more, so there is nothing left to leak.
#
# THIS TEST proves the absence of a leak by OBSERVABLE EFFECT, never by
# inspecting scripts/preview.sh's source text for the word "mktemp": a real
# repository with a real filter driver configured (so detection actually
# runs its enumeration step, not the "nothing configured" fast path) is
# inspected by scripts/preview.sh with $TMPDIR pointed at a scratch
# directory this test owns and watches. A throwaway `git` shim makes the
# `config --get-regexp` step — the exact step whose surrounding
# mktemp/rm-f pair used to bracket the leak window — sleep for a short,
# fixed delay before forwarding to the real git binary, giving this test a
# deterministic window in which to send SIGKILL to the running
# scripts/preview.sh process while it is provably still inside detection.
# SIGKILL is used deliberately: it is the one signal no script can trap or
# run cleanup code in response to, so a pass here demonstrates the fix
# holds even in the strictly worse case than an ordinary TERM-based kill,
# not merely in a best-effort trap scenario. After the kill (and after
# waiting out the shim's own sleep, so the now-orphaned, still-sleeping
# shim process has had time to finish and exit on its own), the watched
# $TMPDIR is asserted to be completely empty.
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
# `config ... --get-regexp ...` — and sleeps before forwarding that one
# shape to the REAL git binary, whose absolute path is captured once
# before PATH is ever shadowed; every other invocation is forwarded
# immediately, unslowed, so the rest of scripts/preview.sh's real,
# unmodified behaviour is exercised faithfully.
#
# ISOLATION: every path this case creates or touches — the repository, the
# watched TMPDIR, and every cache directory scripts/preview.sh writes into
# via $XDG_CACHE_HOME (a fresh one per invocation) — lives under one
# mktemp -d scratch directory owned by THIS TEST FILE (not by
# scripts/preview.sh, which never calls mktemp any more), removed via a
# RETURN trap inside actual(), the same pattern every sibling case in this
# directory already uses. $XDG_CACHE_HOME and $TMPDIR are overridden
# everywhere (never the real user cache or temp directory), and git
# identity/filter configuration is set repository-LOCAL only, never global
# or system config.

# _pgtl_make_fake_tmux DIR — identical in shape to every sibling case's own.
_pgtl_make_fake_tmux() {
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

# _pgtl_make_fake_git DIR REAL_GIT SLEEP_SECONDS — writes an executable
# `git` shim into DIR. Sleeps SLEEP_SECONDS before forwarding a
# `config ... --get-regexp ...` invocation to REAL_GIT; every other
# invocation is forwarded immediately, unslowed.
_pgtl_make_fake_git() {
    local dir="$1" real_git="$2" sleep_seconds="$3"
    cat >"$dir/git" <<EOF
#!/usr/bin/env bash
real_git='$real_git'
sleep_seconds='$sleep_seconds'

have_config=0
have_get_regexp=0
for arg in "\$@"; do
    [ "\$arg" = 'config' ] && have_config=1
    [ "\$arg" = '--get-regexp' ] && have_get_regexp=1
done
if [ "\$have_config" -eq 1 ] && [ "\$have_get_regexp" -eq 1 ]; then
    sleep "\$sleep_seconds"
fi

exec "\$real_git" "\$@"
EOF
    chmod +x "$dir/git"
}

expected() {
    printf 'tmpdir_empty_after_kill_during_detection\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch real_git
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)
    real_git=$(command -v git)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin watched_tmp repo cache_dir
    fake_bin="$scratch/fake-bin"
    watched_tmp="$scratch/watched-tmp"
    repo="$scratch/repo"
    cache_dir="$scratch/cache"
    mkdir -p "$fake_bin" "$watched_tmp" "$cache_dir"
    _pgtl_make_fake_tmux "$fake_bin"

    local sleep_seconds=2
    _pgtl_make_fake_git "$fake_bin" "$real_git" "$sleep_seconds"

    # An ordinary repository with a real filter driver configured, so
    # detection's own enumeration step (the slowed invocation shape) is
    # genuinely reached rather than short-circuited before it starts.
    git init -q "$repo"
    git -C "$repo" checkout -q -b millpond-thicket
    git -C "$repo" config user.email 'tmuxai-test@example.invalid'
    git -C "$repo" config user.name 'tmuxai test'
    git -C "$repo" config filter.some-driver.clean 'cat'
    printf 'plain content\n' >"$repo/plain.txt"
    git -C "$repo" add plain.txt
    git -C "$repo" -c user.email=test@example.com -c user.name=test \
        commit -q -m init

    (
        PATH="$fake_bin:$PATH"
        TMPDIR="$watched_tmp"
        TMUXAI_TEST_PATH="$repo"
        XDG_CACHE_HOME="$cache_dir"
        export PATH TMPDIR TMUXAI_TEST_PATH XDG_CACHE_HOME
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        exec "$repo_root/scripts/preview.sh" '%1' >/dev/null 2>/dev/null
    ) &
    local pid=$!

    # Well before the shim's own sleep_seconds elapses, so the kill lands
    # while scripts/preview.sh is provably still blocked inside the slowed
    # `git config --get-regexp` call — exactly the window a pre-fix
    # mktemp/rm-f pair used to bracket.
    sleep 0.3
    kill -KILL "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null

    # Give the now-orphaned, still-sleeping fake-git process time to finish
    # its own sleep and exit on its own, so its (harmless, file-free) exit
    # does not race the assertion below.
    sleep "$((sleep_seconds + 1))"

    local leftover_count result
    leftover_count=$(find "$watched_tmp" -mindepth 1 | wc -l)
    if [ "$leftover_count" -eq 0 ]; then
        result='yes'
    else
        result='no'
    fi
    printf 'tmpdir_empty_after_kill_during_detection\t%s\n' "$result"
}
