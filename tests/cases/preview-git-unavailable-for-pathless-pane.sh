#!/usr/bin/env bash
# tests/cases/preview-git-unavailable-for-pathless-pane.sh — regression
# test for a defect in scripts/preview.sh's memoized git lookup (see that
# script's own "T020"/"Memoized Git Lookup" comment block, its
# `if [ "$_tmuxai_memo_path" != "$path" ]` gate, and the empty-path
# "DEFECT FIX (security audit, 2026-09-23)" branch beneath it that is meant
# to report the sentinel "not available" branch).
#
# THE DEFECT: this gate's own comparison, `$_tmuxai_memo_path != $path`, was
# changed from comparing pane references to comparing directory paths (see
# that DEFECT FIX comment, 2026-09-24) so that a pane changing directory
# correctly invalidates its memo. That fix did not account for one case: a
# pane kept on screen by tmux's remain-on-exit option after the program
# inside it has died reports an EMPTY #{pane_current_path} — a real,
# reachable case scripts/preview.sh's own empty-path branch already exists
# to handle (its comment: "MEASURED reachable: a pane kept around by tmux's
# remain-on-exit ... reports a non-empty session_name ... together with an
# empty pane_current_path"). On the FIRST invocation for such a pane, with
# no memo recorded yet, $_tmuxai_memo_path is ALSO the empty string (an
# absent or freshly-created memo file reads back as "", the same "no memo
# yet" the rest of this gate relies on elsewhere). Comparing two empty
# strings, `"" != ""`, is false — so the gate reads this as "memo already
# matches, nothing to do" and skips the entire if-block, including the
# empty-path else-branch that would otherwise set GIT_BRANCH to the "not
# available" sentinel. GIT_BRANCH and GIT_DIRTY are left exactly as the
# empty memo read them: both the empty string. render_info (scripts/lib.sh)
# only recognises the sentinel by exact string equality to "not available"
# (its own comment: "the 'not available' sentinel text as-is when
# GIT_BRANCH already carries it"); an empty GIT_BRANCH does not match that
# check, so render_info takes its normal branch/dirty rendering path
# instead — GIT_DIRTY empty is treated as falsy, which that path renders as
# the word "clean". The panel ends up showing a blank branch name
# immediately followed by "clean", asserting a directory was inspected and
# found clean when in fact no lookup happened at all — worse than showing
# nothing, since "clean" is a specific, false claim about a directory this
# script never examined.
#
# THIS TEST proves the user-visible symptom directly, by what
# scripts/preview.sh actually renders on its very first invocation for such
# a pane (a fresh, empty cache directory — no memo file exists yet, which
# is exactly the "no memo recorded yet" precondition the defect needs), not
# by inspecting its source text: the desired outcome is that the rendered
# git line states the lookup is unavailable, not that it is blank-and-
# clean.
#
# TMUX: as with tests/cases/preview-fsmonitor-hook-not-executed.sh (an
# existing test file, not modified by this one, whose PATH-shim idiom this
# case follows), no tmux server is ever started or reachable, isolated or
# otherwise — the project forbids both starting one that could reach the
# owner's live session and attaching to one. A throwaway, executable
# `tmux` shim is placed first on PATH for the duration of the invocation,
# standing in only for the slice of tmux behaviour scripts/preview.sh
# depends on: `display-message` for the seven-field pane metadata line,
# reporting a non-empty session (so the pane is not treated as gone) and an
# EMPTY working directory (modelling the remain-on-exit case this defect is
# about), and `capture-pane` for pane content (a fixed, harmless line — its
# content is irrelevant to this defect, it only needs to exist so
# scripts/preview.sh never treats the pane as gone). Never starts any real
# tmux process or server.
#
# ISOLATION: every path this case creates or touches — the fake `tmux`
# binary and the cache directory scripts/preview.sh writes into via
# $XDG_CACHE_HOME — lives under one mktemp -d scratch directory, removed
# via a RETURN trap inside actual(), the same pattern tests/cases/preview-
# fsmonitor-hook-not-executed.sh and tests/cases/write-cache-atomic.sh
# already use, so cleanup happens even if an assertion fails. $XDG_CACHE_HOME
# is overridden (not the real user cache directory) so this case never
# reads or writes anything under the user's actual $HOME/.cache. No fixture
# value here is a real client name, project name or home path.

# _pgu_make_fake_tmux DIR — writes an executable `tmux` shim into DIR:
# `display-message` answers the seven-field pane metadata line with a
# non-empty session but an EMPTY #{pane_current_path} (modelling a
# remain-on-exit pane whose program has died), and `capture-pane` answers
# one fixed, harmless line of pane content. Never starts any real tmux
# process or server.
_pgu_make_fake_tmux() {
    local dir="$1"
    cat >"$dir/tmux" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
    display-message)
        fmt="${*: -1}"
        if [ "$fmt" = '#{pane_height}' ]; then
            printf '%s\n' 24
        else
            printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \
                'sess' '0:win' '0' '' 'title' 'bash' '12345'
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

expected() {
    printf 'git_line_states_unavailable\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin cache_dir
    fake_bin="$scratch/fake-bin"
    cache_dir="$scratch/cache"
    mkdir -p "$fake_bin" "$cache_dir"
    _pgu_make_fake_tmux "$fake_bin"

    # No git-status.tsv is pre-seeded: $cache_dir is freshly created, so
    # this is the "no memo recorded yet" precondition the defect needs.
    local full_output git_line
    full_output=$(
        PATH="$fake_bin:$PATH"
        XDG_CACHE_HOME="$cache_dir"
        NO_COLOR=1
        export PATH XDG_CACHE_HOME NO_COLOR
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" '%1' 2>/dev/null
    )

    # render_info's line 6 is the only line carrying the "git" label
    # (scripts/lib.sh's render_info comment, line ordering) — isolate it
    # rather than grepping the whole stream, so a coincidental match
    # elsewhere in the information area could never count as evidence.
    git_line=$(printf '%s\n' "$full_output" | grep '^git')

    if printf '%s\n' "$git_line" | grep -qF 'not available' \
        && ! printf '%s\n' "$git_line" | grep -qF 'clean'
    then
        printf 'git_line_states_unavailable\t%s\n' 'yes'
    else
        printf 'git_line_states_unavailable\t%s\n' 'no'
    fi
}
