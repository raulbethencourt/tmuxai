#!/usr/bin/env bash
# tests/cases/parse-git-status.sh — T013 (tasks.md, User Story 3): RED-phase
# test for `parse_git_status`, which does not exist yet in scripts/lib.sh
# (contracts/interfaces.md section 3, R7). Written before the implementation
# (T016); expected to FAIL until that task lands.
#
# `parse_git_status` reads `git status --porcelain --branch`'s raw text on
# standard input and writes `branch\tdirty`: dirty is "1" when any line
# beyond the first "## ..." header is present, "0" otherwise; empty or
# unparseable input (covering both "not a repository" and "git is not
# installed" uniformly, since both produce indistinguishable empty output,
# FR-010) writes the fixed "not available" sentinel for branch with dirty
# left empty. It never invokes `git` itself — it only parses recorded text,
# which is what keeps it testable with no git binary reachable (research.md
# R7) — asserted directly below via a PATH-shimmed fake `git` that would
# leave a trace if it were ever invoked.
#
# BRANCH PARSING is this test's own reasonable, testable choice for how the
# "## <branch>...<upstream>" header (the exact form these two new fixtures
# use, per tasks.md T013) is reduced to a bare branch name: everything after
# "## " up to (but not including) the first "..." upstream separator, e.g.
# "## main...origin/main" -> "main". This is not pinned by the spec itself,
# only the two-field output shape and the dirty/sentinel rules are.
#
# Two new fixture files this task creates (tasks.md T013): a clean sample
# (header only, no changed-path lines) and a dirty sample (header plus at
# least one "XY <path>" change line) — never touching any of the three
# existing fixtures (pane-active.txt, pane-quiet.txt, panes-mixed.txt).
#
# Reads only these two recorded fixture files on disk; never invokes tmux,
# fzf or a real git subprocess, per research.md R7/R10/R11.

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/../.." && pwd)

_pgs_clean_fixture="$repo_root/tests/fixtures/git-status-clean.txt"
_pgs_dirty_fixture="$repo_root/tests/fixtures/git-status-dirty.txt"

# _pgs_no_git_invoked FIXTURE — 'yes' when running `parse_git_status` against
# FIXTURE's content never invokes a `git` binary, 'no' otherwise. Proven by
# prepending a throwaway directory holding a fake, executable `git` (which
# only records that it ran, then exits non-zero) to PATH for the one call
# under test, in a subshell so the PATH change never leaks to the rest of
# this test file or to any later case.
_pgs_no_git_invoked() {
    local fixture="$1"
    local fake_dir marker

    fake_dir=$(mktemp -d)
    marker="$fake_dir/invoked.marker"

    cat >"$fake_dir/git" <<EOF
#!/usr/bin/env bash
touch '$marker'
exit 1
EOF
    chmod +x "$fake_dir/git"

    (
        PATH="$fake_dir:$PATH"
        parse_git_status <"$fixture" >/dev/null 2>&1
    )

    if [ -e "$marker" ]; then
        printf 'no'
    else
        printf 'yes'
    fi

    rm -rf -- "$fake_dir"
}

expected() {
    printf 'clean_field_count\t%s\n' 2
    printf 'clean_branch\t%s\n' 'main'
    printf 'clean_dirty\t%s\n' '0'
    printf 'clean_no_git_invoked\t%s\n' 'yes'

    printf 'dirty_field_count\t%s\n' 2
    printf 'dirty_branch\t%s\n' 'main'
    printf 'dirty_dirty\t%s\n' '1'
    printf 'dirty_no_git_invoked\t%s\n' 'yes'

    printf 'empty_ok\t%s\n' 'yes'
    printf 'empty_branch\t%s\n' 'not available'
    printf 'empty_dirty\t%s\n' ''
    printf 'empty_no_git_invoked\t%s\n' 'yes'
}

actual() {
    local out_clean out_dirty out_empty rc

    out_clean=$(parse_git_status <"$_pgs_clean_fixture")
    printf 'clean_field_count\t%s\n' "$(printf '%s' "$out_clean" | awk -F'\t' '{print NF}')"
    printf 'clean_branch\t%s\n' "$(printf '%s' "$out_clean" | awk -F'\t' '{print $1}')"
    printf 'clean_dirty\t%s\n' "$(printf '%s' "$out_clean" | awk -F'\t' '{print $2}')"
    printf 'clean_no_git_invoked\t%s\n' "$(_pgs_no_git_invoked "$_pgs_clean_fixture")"

    out_dirty=$(parse_git_status <"$_pgs_dirty_fixture")
    printf 'dirty_field_count\t%s\n' "$(printf '%s' "$out_dirty" | awk -F'\t' '{print NF}')"
    printf 'dirty_branch\t%s\n' "$(printf '%s' "$out_dirty" | awk -F'\t' '{print $1}')"
    printf 'dirty_dirty\t%s\n' "$(printf '%s' "$out_dirty" | awk -F'\t' '{print $2}')"
    printf 'dirty_no_git_invoked\t%s\n' "$(_pgs_no_git_invoked "$_pgs_dirty_fixture")"

    out_empty=$(printf '' | parse_git_status)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        printf 'empty_ok\t%s\n' 'yes'
    else
        printf 'empty_ok\t%s\n' 'no'
    fi
    printf 'empty_branch\t%s\n' "$(printf '%s' "$out_empty" | awk -F'\t' '{print $1}')"
    printf 'empty_dirty\t%s\n' "$(printf '%s' "$out_empty" | awk -F'\t' '{print $2}')"

    local empty_fixture
    empty_fixture=$(mktemp)
    printf 'empty_no_git_invoked\t%s\n' "$(_pgs_no_git_invoked "$empty_fixture")"
    rm -f -- "$empty_fixture"
}
