#!/usr/bin/env bash
# tests/cases/preview-git-memo-tab-embedded-path-no-false-branch.sh —
# regression test for a now-fixed display defect in scripts/preview.sh's
# memoized git lookup (see that script's own "T020"/"Memoized Git Lookup"
# comment block: the memo file, git-status.tsv, holds exactly one line,
# `path\tbranch\tdirty`, tab-separated with the directory path as the FIRST
# field, read back via
#   IFS= read -r _tmuxai_git_memo <"$_tmuxai_git_cache_file"
#   IFS=$'\x1f' read -r _tmuxai_memo_path git_branch git_dirty \
#       <<<"${_tmuxai_git_memo//$'\t'/$'\x1f'}"
# ).
#
# THE DEFECT: a directory name may legally contain a literal tab byte on
# this platform (the same fact this codebase's own defect-fix comments
# already record for #{pane_current_path} elsewhere in scripts/preview.sh).
# When the PANE'S OWN directory name itself contains an embedded tab, the
# memo line this script writes for it — `printf '%s\t%s\t%s\n' "$path"
# "$git_branch" "$git_dirty"` — carries MORE than the two tabs the format
# string's own three placeholders account for: the extra tab(s) already
# inside $path shift where the read-back split actually lands. Converting
# every literal tab to 0x1F and splitting into exactly three variables means
# only the text up to the FIRST embedded tab in $path is ever read back into
# `_tmuxai_memo_path`; everything after it — including the rest of the
# original path, the real branch and the real dirty flag — spills into
# `git_branch` and `git_dirty` instead. A directory deliberately named as
# "<some other real directory's exact path>" followed by a tab, an
# attacker-chosen branch string, another tab and a dirty flag therefore
# writes a memo line whose read-back FIRST FIELD is byte-identical to that
# OTHER, unrelated directory's own real path — even though the memo was
# actually written while inspecting the tab-named directory, never the
# other one. The gate immediately below,
# `[ "$_tmuxai_memo_path" != "$path" ]`, compares that corrupted first field
# against whatever directory is inspected NEXT; when the next pane's real,
# ordinary (no-tab) path happens to equal that first field, the gate reads
# this as "memo already matches this directory, nothing to do" and skips
# the git lookup entirely — so the OTHER directory is rendered with the
# attacker-chosen branch text taken from the tab-named directory's own name,
# a claim about a repository this script never actually inspected on that
# invocation.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: two REAL, unrelated git
# repositories sharing one parent directory — one named literally
# "<parent>/victim" (an ordinary name, no tabs), the other named literally
# "<parent>/victim<TAB>FAKE-BRANCH<TAB>0" (a real, on-disk directory name
# carrying two embedded tab bytes) — inspected in that order, sharing one
# cache directory. The first invocation (the tab-named directory) writes its
# own correct branch to the memo, exactly as any ordinary directory would.
# The SECOND invocation, for the entirely separate "victim" directory (a
# real repository of its own, on a different branch, never before
# inspected), rendered the ATTACKER-CHOSEN text "FAKE-BRANCH" — taken
# verbatim from the first directory's own crafted name — instead of
# "victim"'s own real, on-disk branch.
#
# THE FIX (implemented, scripts/preview.sh's T020 memo block): the memo
# write/read round trip no longer treats $path as one of several
# tab-separated fields. Its header line now holds $path's own byte length
# instead, alongside branch and dirty, followed by $path's own raw bytes,
# read back by EXACT BYTE COUNT (tail -c/head -c) rather than by splitting
# on a separator byte $path's own content could collide with — so one
# directory's own reported git state can never be attributed to a DIFFERENT
# directory, regardless of what bytes any directory name involved contains.
# This file's own first scenario proves that property directly, by what
# scripts/preview.sh actually renders for the SECOND, unrelated directory,
# not by inspecting source text. THIS TEST is now a regression guard for
# that fix, not a RED case awaiting it.
#
# A RELATED, ALREADY-CORRECT PROPERTY this file also protects going
# forward: a directory whose OWN path contains an embedded tab must still
# be able to see its OWN correct git information reflected back to it,
# across repeated invocations for that same path, sharing the same cache —
# this file's second scenario. This is not expected to require the fix
# above (the corrupted round trip happens to produce a memo_path that can
# never equal that directory's own full path again, so the gate always
# treats it as stale and re-runs the lookup, which is safe though
# incidental), but it is exercised here regardless per this task's own
# instruction to prove it, and to guard the property against a future fix
# that narrows the gate in some way that stops re-triggering correctly for
# this case.
#
# THIS TEST proves the user-visible symptom directly, by what
# scripts/preview.sh actually renders, not by inspecting scripts/preview.sh's
# or scripts/lib.sh's source text: two real, throwaway git repositories are
# built fresh in a scratch directory this test owns, one of them named with
# embedded literal tab bytes exactly as described above, and
# scripts/preview.sh is run for real, unmodified, against panes reporting
# each directory's real, full path in turn, sharing one cache directory so
# the second invocation can actually see the first one's memo.
#
# TMUX: as with tests/cases/preview-git-clean-filter-not-executed.sh (whose
# idiom this case follows), no tmux server — not even a throwaway, isolated
# one — is ever started or reachable. A throwaway executable `tmux` shim is
# placed first on PATH for the duration of each invocation, reporting
# $TMUXAI_TEST_PATH (read at call time) as #{pane_current_path} verbatim,
# including any embedded tab bytes it holds — tmux itself only rejects a
# control byte in a SESSION name, a WINDOW name or a PANE TITLE, never in a
# reported working directory, which is exactly the asymmetry this defect
# depends on (scripts/preview.sh's own comment, T018 block, already records
# this for #{pane_current_path} generally).
#
# ISOLATION: every path this case creates or touches — both repositories
# (including the tab-embedded directory name itself) and the cache
# directory scripts/preview.sh writes into via $XDG_CACHE_HOME — lives under
# one mktemp -d scratch directory, removed via a RETURN trap inside
# actual(), the same pattern the sibling case uses, so cleanup happens even
# when an assertion fails. $XDG_CACHE_HOME is overridden everywhere (never
# the real user cache directory), and git identity is set repository-LOCAL
# only, never global or system config. No fixture value here is a real
# client name, project name or home path; branch names are chosen pairwise
# non-overlapping and never containing the literal text "FAKE-BRANCH" they
# are checked against, so a substring check can never be satisfied by the
# wrong text.

# _pgmt_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# identical in shape to the sibling case's own (each test case file stands
# on its own; this is not shared code), except that $TMUXAI_TEST_PATH is
# reported completely unmodified — including any embedded tab bytes it
# holds — since this defect depends specifically on tmux itself never
# rejecting such a byte in a reported pane path. Never starts any real tmux
# process or server.
_pgmt_make_fake_tmux() {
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

# _pgmt_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH (which may itself contain
# embedded tab bytes) reported as the highlighted pane's working directory,
# and a scratch CACHE_DIR so nothing is written under the real user cache
# directory. Writes the rendered output to standard output (stderr
# discarded, matching the sibling case).
_pgmt_run() {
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

# _pgmt_make_repo DIR BRANCH — a real, throwaway git repository at DIR,
# checked out to BRANCH, with one commit so `git status --porcelain
# --branch`'s header reads plainly as "## BRANCH". Identity is set
# repository-LOCAL only, never global or system config.
_pgmt_make_repo() {
    local dir="$1" branch="$2"
    mkdir -p "$dir"
    git init -q "$dir"
    git -C "$dir" checkout -q -b "$branch"
    git -C "$dir" config user.email 'tmuxai-test@example.invalid'
    git -C "$dir" config user.name 'tmuxai test'
    printf 'content\n' >"$dir/file.txt"
    git -C "$dir" add file.txt
    git -C "$dir" -c user.email=test@example.com -c user.name=test \
        commit -q -m 'initial commit'
}

expected() {
    printf 'unrelated_directory_never_shows_injected_branch\t%s\n' 'yes'
    printf 'unrelated_directory_shows_its_own_real_branch\t%s\n' 'yes'
    printf 'tab_named_directory_shows_correct_branch_first_time\t%s\n' 'yes'
    printf 'tab_named_directory_shows_correct_branch_second_time\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local fake_bin
    fake_bin="$scratch/fake-bin"
    mkdir -p "$fake_bin"
    _pgmt_make_fake_tmux "$fake_bin"

    local tab
    tab=$(printf '\t')

    # --- Scenario 1: an unrelated, ordinary-named directory must never show
    # a branch injected via a DIFFERENT directory's own crafted, tab-bearing
    # name. ---
    #
    # "victim" is an ordinary, real repository, inspected SECOND, never
    # before seen by this cache. Its crafted sibling is named exactly
    # "victim" + TAB + "FAKE-BRANCH" + TAB + "0" — a single, real directory
    # name carrying two embedded tab bytes, inspected FIRST — chosen so its
    # own memo write's first field (its own full path) begins with exactly
    # "victim"'s own full path, the collision this defect depends on.
    local parent1 victim crafted cache1
    parent1="$scratch/scenario1"
    mkdir -p "$parent1"
    victim="$parent1/victim"
    crafted="$parent1/victim${tab}FAKE-BRANCH${tab}0"
    cache1="$scratch/cache-1"

    _pgmt_make_repo "$crafted" 'quarry-northwind-crafted'
    _pgmt_make_repo "$victim" 'quarry-southwind-victim'

    # First invocation: the crafted, tab-bearing directory — writes its own
    # (correct, for itself) memo line, which is what carries the extra
    # embedded tabs into the memo file's own first field.
    _pgmt_run "$repo_root" "$fake_bin" "$crafted" "$cache1" '%1' >/dev/null

    # Second invocation: the entirely separate "victim" directory, sharing
    # the same cache, never before inspected.
    local out_victim victim_git_line result1 result1b
    out_victim=$(_pgmt_run "$repo_root" "$fake_bin" "$victim" "$cache1" '%2')
    victim_git_line=$(printf '%s\n' "$out_victim" | grep -F 'git   ' \
        | head -n1)

    if ! printf '%s' "$victim_git_line" | grep -qF 'FAKE-BRANCH'; then
        result1='yes'
    else
        result1='no'
    fi
    printf 'unrelated_directory_never_shows_injected_branch\t%s\n' "$result1"

    if printf '%s' "$victim_git_line" | grep -qF 'quarry-southwind-victim'
    then
        result1b='yes'
    else
        result1b='no'
    fi
    printf 'unrelated_directory_shows_its_own_real_branch\t%s\n' "$result1b"

    # --- Scenario 2: a directory whose OWN path contains an embedded tab
    # must still see its OWN correct git information, across two
    # invocations for that same path sharing one cache. ---
    local parent2 tab_repo cache2
    parent2="$scratch/scenario2"
    mkdir -p "$parent2"
    tab_repo="$parent2/project${tab}notes"
    cache2="$scratch/cache-2"

    _pgmt_make_repo "$tab_repo" 'palisade-eastgate-tabbed'

    local out_first out_second git_line_first git_line_second \
        result2 result3

    out_first=$(_pgmt_run "$repo_root" "$fake_bin" "$tab_repo" "$cache2" \
        '%3')
    git_line_first=$(printf '%s\n' "$out_first" | grep -F 'git   ' \
        | head -n1)
    if printf '%s' "$git_line_first" | grep -qF 'palisade-eastgate-tabbed'
    then
        result2='yes'
    else
        result2='no'
    fi
    printf 'tab_named_directory_shows_correct_branch_first_time\t%s\n' \
        "$result2"

    out_second=$(_pgmt_run "$repo_root" "$fake_bin" "$tab_repo" "$cache2" \
        '%3')
    git_line_second=$(printf '%s\n' "$out_second" | grep -F 'git   ' \
        | head -n1)
    if printf '%s' "$git_line_second" | grep -qF 'palisade-eastgate-tabbed'
    then
        result3='yes'
    else
        result3='no'
    fi
    printf 'tab_named_directory_shows_correct_branch_second_time\t%s\n' \
        "$result3"
}
