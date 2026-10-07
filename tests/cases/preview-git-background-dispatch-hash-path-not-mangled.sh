#!/usr/bin/env bash
# tests/cases/preview-git-background-dispatch-hash-path-not-mangled.sh —
# regression test for a real bug in the background git dispatch (see
# preview-git-background-dispatch-pending-on-cold-cache.sh's header for the
# feature's own starvation-bug premise, specs/003-three-pane-layout/
# research.md R1), reproduced live against a real tmux 3.7b server during
# code review (2026-09-25) and fixed in the same pass this file lands in.
#
# THE BUG (already fixed by the time this file is added — this is a
# regression guard, not a RED-phase case): `tmux run-shell -b "<command
# string>"` passes its argument through tmux's own "#"-based FORMATS
# expansion BEFORE tmux ever executes it (tmux(1), run-shell) — a step that
# happens on the raw command string itself, independent of and blind to any
# shell quoting inside it. shell_quote (scripts/lib.sh) only defends against
# the SHELL that eventually parses the command; it does nothing against
# tmux's own format syntax. MEASURED directly: a directory path containing
# "#Home" was silently rewritten to "<hostname>ome" before the dispatched
# `--git-worker` process ever saw it — a doubled "#" ("a##b") collapsed to a
# single literal "#" ("a#b"), and a "#{...}" sequence ("x#{y}") was replaced
# entirely (became "x"). The worker's own lock-ownership check (comparing
# the path it was actually given against the lock file's recorded path)
# then correctly refused to publish a result for a path it was never really
# given, so that directory never resolved — stuck on "pending" forever,
# redispatching and failing identically on every tick.
#
# THE FIX UNDER TEST: the target directory path is no longer put on the
# `tmux run-shell -b` command line at all — the dispatcher writes it,
# length-prefixed, to the lock file BEFORE dispatch, and the `--git-worker`
# mode reads it back from that lock file instead of from argv. A path
# containing "#" therefore never passes through tmux's own format expansion
# in the first place, regardless of what that expansion would have done to
# it.
#
# TMUX: unlike this suite's sibling background-dispatch files (whose fake
# `tmux` shims execute the dispatched command completely unmodified), this
# file's own shim's `run-shell` case first runs the dispatched command
# string through a SIMPLIFIED simulation of tmux's own "#"-format expansion
# — modelling exactly the three shapes MEASURED above ("##" collapses to a
# literal single "#"; "#H" and "#{...}" are each replaced by a fixed dummy
# marker, standing in for tmux's real per-letter/per-variable specifiers) —
# before executing the (possibly now-mangled) result via `bash -c`,
# synchronously, in the shim's own foreground. This is the minimum
# simulation needed to give this test file genuine regression coverage: if
# the fix under test ever regressed back to putting the target path on the
# dispatched command line, a "#"-containing path would be mangled by this
# shim exactly as a real tmux server was MEASURED to mangle it, and the
# worker would receive the wrong directory — reproducing the original
# "stuck on pending forever" symptom inside this test, not just in a real
# tmux session. Never starts any real tmux process or server.
#
# ISOLATION: every path this case creates or touches lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual(),
# the same pattern this suite's sibling git cases already use.
# $XDG_CACHE_HOME is overridden everywhere (never the real user cache
# directory), and git identity is set repository-LOCAL only. The branch
# name does not contain the words "clean"/"uncommitted", so a substring
# check can never be satisfied by the wrong text; the repository's own
# directory name is the fixture under test and legitimately contains "#",
# "##" and "#{...}"-shaped substrings on purpose.

# _pghpm_tmux_format_expand — embedded, inside the shim script itself
# (heredoc below), as a small character-by-character simulation of tmux's
# own FORMATS expansion: "##" -> a literal single "#"; "#" followed by "H"
# -> a fixed dummy marker (standing in for a real short format specifier
# such as #{host_short}'s own single-letter alias); "#{...}" (balanced
# braces) -> a fixed dummy marker (standing in for a real long format
# specifier). Any other "#" is left as-is, matching tmux's own behaviour of
# leaving an unrecognised sequence untouched.

# _pghpm_make_fake_tmux DIR — writes an executable `tmux` shim into DIR.
# `display-message`/`capture-pane` are identical in shape to this suite's
# existing git-case shims; `run-shell` is this file's own (see header).
# Never starts any real tmux process or server.
_pghpm_make_fake_tmux() {
    local dir="$1"
    cat >"$dir/tmux" <<'EOF'
#!/usr/bin/env bash

_pghpm_tmux_format_expand() {
    local s="$1" out="" i=0 c c2 j depth cj
    local n=${#s}
    while [ "$i" -lt "$n" ]; do
        c="${s:$i:1}"
        if [ "$c" != '#' ]; then
            out+="$c"
            i=$((i + 1))
            continue
        fi
        c2="${s:$((i + 1)):1}"
        case "$c2" in
            '#')
                out+='#'
                i=$((i + 2))
                ;;
            'H')
                out+='MANGLED-SHORT'
                i=$((i + 2))
                ;;
            '{')
                j=$((i + 2))
                depth=1
                while [ "$j" -lt "$n" ] && [ "$depth" -gt 0 ]; do
                    cj="${s:$j:1}"
                    if [ "$cj" = '{' ]; then depth=$((depth + 1)); fi
                    if [ "$cj" = '}' ]; then depth=$((depth - 1)); fi
                    j=$((j + 1))
                done
                out+='MANGLED-LONG'
                i=$j
                ;;
            *)
                out+="$c"
                i=$((i + 1))
                ;;
        esac
    done
    printf '%s' "$out"
}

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
        _pghpm_cmd=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -b) shift ;;
                -t | -c | -d) shift 2 ;;
                *) _pghpm_cmd="$1"; shift ;;
            esac
        done
        _pghpm_mangled=$(_pghpm_tmux_format_expand "$_pghpm_cmd")
        bash -c "$_pghpm_mangled"
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

# _pghpm_make_repo DIR BRANCH — a real, throwaway git repository at DIR
# (DIR's own basename deliberately contains "#", "##" and "#{...}"-shaped
# substrings — the exact three shapes this file's shim mangles), checked
# out to BRANCH. Identity is set repository-LOCAL only, never global or
# system config.
_pghpm_make_repo() {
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

# _pghpm_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), identical shape to this
# suite's sibling background-dispatch helpers.
_pghpm_run() {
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
    printf 'second_call_shows_real_branch\t%s\n' 'yes'
    printf 'second_call_no_pending_indicator\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin repo
    fake_bin="$scratch/fake-bin"
    repo="$scratch/repo-#Home-a##b-x#{y}z-hashguard"
    mkdir -p "$fake_bin"
    _pghpm_make_fake_tmux "$fake_bin"
    _pghpm_make_repo "$repo" 'hashguard-brightfell-mark'

    local out1 out2 git_line1 git_line2

    out1=$(_pghpm_run "$repo_root" "$fake_bin" "$repo" "$scratch/cache" '%1')
    git_line1=$(printf '%s\n' "$out1" | grep -F 'git   ' | head -n1)

    if printf '%s' "$git_line1" | grep -qiE 'pending|checking'; then
        printf 'first_call_has_pending_indicator\t%s\n' 'yes'
    else
        printf 'first_call_has_pending_indicator\t%s\n' 'no'
    fi

    out2=$(_pghpm_run "$repo_root" "$fake_bin" "$repo" "$scratch/cache" '%1')
    git_line2=$(printf '%s\n' "$out2" | grep -F 'git   ' | head -n1)

    if printf '%s' "$git_line2" | grep -qF 'hashguard-brightfell-mark'; then
        printf 'second_call_shows_real_branch\t%s\n' 'yes'
    else
        printf 'second_call_shows_real_branch\t%s\n' 'no'
    fi

    if printf '%s' "$git_line2" | grep -qiE 'pending|checking'; then
        printf 'second_call_no_pending_indicator\t%s\n' 'no'
    else
        printf 'second_call_no_pending_indicator\t%s\n' 'yes'
    fi
}
