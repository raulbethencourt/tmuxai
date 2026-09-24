#!/usr/bin/env bash
# tests/cases/preview-git-submodule-filter-executed.sh — regression test for
# a now-fixed, newly-measured execution route through scripts/preview.sh's
# git-inspection path (see that script's git invocation near its
# "T020"/"Memoized Git Lookup" block: `git -c core.fsmonitor=
# -c core.hooksPath=/dev/null -C "$path" status --porcelain --branch`), not
# covered by any of the three already-fixed/already-tracked routes
# (core.fsmonitor, the post-index-change/core.hooksPath hooks, and the
# ordinary content-filter route tests/cases/preview-git-clean-filter-not-
# executed.sh covers).
#
# THE ROUTE: `git status` at a SUPERPROJECT's own root does not stop at the
# superproject's own tracked files — it also checks each of the
# superproject's submodules for their own dirty state, which involves git
# running INSIDE the submodule's own working tree and consulting the
# submodule's OWN attributes and OWN local configuration, exactly as it
# would for any ordinary repository. A submodule can therefore carry its own
# committed .gitattributes assigning a content filter to one of its own
# tracked paths, and its own repository-LOCAL filter.<name>.clean naming an
# external command — and nothing about being nested inside a superproject
# changes how git resolves or runs that command. `_tmuxai_git_has_clean_
# filter` (scripts/preview.sh) detects an assignment only via `git -C
# "$path" ls-files -z`, which — at the SUPERPROJECT's own root or any
# ordinary subdirectory of it — reports a submodule as a single opaque
# gitlink entry, never the submodule's own tracked file contents, so no
# resolvable "filter" attribute from inside the submodule is ever seen by
# that detection call. Detection reports no filter for the superproject, the
# status comparison below it runs unguarded, and that comparison's own
# submodule-status check runs the submodule's clean filter.
#
# MEASURED directly (not theorised) against this exact invocation shape,
# outside of this test file, before it was written: a superproject
# containing one submodule, that submodule carrying a filter assigned to one
# of its own tracked paths via its own COMMITTED .gitattributes with the
# clean command named only in the submodule's own LOCAL config (pointed at a
# marker script outside both repositories' trees), had that marker created
# by the identical `git -c core.fsmonitor= -c core.hooksPath=/dev/null -C
# <path> status --porcelain --branch` invocation scripts/preview.sh makes,
# run with <path> set to the SUPERPROJECT's own root, and again with <path>
# set to an ordinary subdirectory of the superproject that is not the
# submodule itself — even though `_tmuxai_git_has_clean_filter` run against
# either of those same paths sees no filter assignment at all. This is the
# route named in this task's own "not yet measured by anyone" instruction;
# it fires, so it is covered here, not skipped.
#
# THE FIX (implemented, scripts/preview.sh's _tmuxai_git_has_submodule and
# the status call's own --ignore-submodules=all): detection does NOT recurse
# into any submodule's own attributes or config — the owner's own explicit
# instruction was not to improvise that recursive check, which would just
# move `status`'s own recursion problem up one layer. The execution route is
# closed directly instead, on the status call's own command line, with
# `--ignore-submodules=all`, which stops `status` from ever entering a
# submodule's working tree at all, so it can never read a filtered path's
# content there or run that submodule's own clean filter, regardless of what
# any submodule assigns. Once submodule inspection is off wholesale, a
# comparison limited to the superproject's own tracked files can legitimately
# report "clean" while an entire submodule's worth of state was never
# examined — a true claim about the files actually compared, but a
# misleading one about the directory as a whole — so a separate,
# non-recursive check, _tmuxai_git_has_submodule, asks only whether the
# repository contains ANY submodule at all (a pure index fact, via the
# well-known gitlink mode in `ls-files -z -s`) and, if so, routes the whole
# call through the same branch-only rendering the content-filter route uses,
# regardless of whether that particular submodule assigns a filter. Its
# user-visible effect matches the already-fixed sibling route exactly: the
# status comparison does not run when a submodule the superproject would
# otherwise check assigns a content filter to any of its own tracked paths,
# and the rendered output still shows the superproject's own branch while
# claiming neither "clean" nor "uncommitted", since no full comparison was
# ever actually performed. THIS TEST is now a regression guard for that fix,
# not a RED case awaiting it.
#
# THIS TEST proves both the absence of execution and the absence of a false
# clean claim by OBSERVABLE EFFECT, never by inspecting scripts/preview.sh's
# or scripts/lib.sh's source text: a submodule repository is built fresh
# with a filter assigned to one of its own tracked paths, added as a real
# git submodule of a fresh superproject repository (both living under one
# scratch directory this test owns), and scripts/preview.sh is then run for
# real, unmodified, against a pane whose reported working directory is
# first the superproject's own root, then an ordinary subdirectory of the
# superproject that is not the submodule — covering both locations this
# task asks to be measured.
#
# TMUX: as with tests/cases/preview-git-clean-filter-not-executed.sh (whose
# idiom this case follows), no tmux server — not even a throwaway, isolated
# one — is ever started or reachable. A throwaway executable `tmux` shim is
# placed first on PATH for the duration of each invocation, standing in for
# the same small slice of tmux behaviour that sibling case depends on, so
# scripts/preview.sh's real, unmodified git-inspection path runs against a
# real, unmodified `git` binary and real hostile repositories.
#
# ISOLATION: every path this case creates or touches — the submodule
# repository, the superproject repository, the filter marker script, the
# marker file itself, and every cache directory scripts/preview.sh writes
# into via $XDG_CACHE_HOME (a fresh one per invocation) — lives under one
# mktemp -d scratch directory, removed via a RETURN trap inside actual(),
# the same pattern the sibling case uses, so cleanup happens even when an
# assertion fails. $XDG_CACHE_HOME is overridden everywhere (never the real
# user cache directory), and git identity/filter configuration is set
# repository-LOCAL only, never global or system config. `git submodule add`
# is given `-c protocol.file.allow=always` ON ITS OWN COMMAND LINE only —
# not written to any config file — purely so this test's own local-path
# submodule (a stand-in for a real remote, never itself a network fetch) is
# permitted under git's own default-deny policy for the file:// transport;
# no external network access occurs anywhere in this file. No fixture value
# here is a real client name, project name or home path; the branch name is
# chosen not to contain the words "clean" or "uncommitted" themselves, so a
# substring check can never be satisfied by the wrong text.

# _pgsf_make_fake_tmux DIR — writes an executable `tmux` shim into DIR,
# identical in shape to the sibling case's own (each test case file stands
# on its own; this is not shared code). Never starts any real tmux process
# or server.
_pgsf_make_fake_tmux() {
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

# _pgsf_run REPO_ROOT FAKE_BIN TARGET_PATH CACHE_DIR PANE_REF — runs
# scripts/preview.sh for real (unmodified), with FAKE_BIN first on PATH so
# no real tmux is ever invoked, TARGET_PATH reported as the highlighted
# pane's working directory, and a scratch CACHE_DIR so nothing is written
# under the real user cache directory. Writes the rendered output to
# standard output (stderr discarded, matching the sibling case).
_pgsf_run() {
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
    printf 'submodule_filter_not_executed_at_superproject_root\t%s\n' 'yes'
    printf 'superproject_root_shows_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
    printf 'submodule_filter_not_executed_at_superproject_subdir\t%s\n' 'yes'
    printf 'superproject_subdir_shows_branch_without_clean_or_uncommitted\t%s\n' \
        'yes'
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
    _pgsf_make_fake_tmux "$fake_bin"

    local marker hook
    marker="$scratch/filter-fired.marker"
    hook="$scratch/clean-filter-hook.sh"
    cat >"$hook" <<EOF
#!/usr/bin/env bash
touch '$marker'
cat
EOF
    chmod +x "$hook"

    # --- The submodule: its own repository, its own committed
    # .gitattributes assigning a filter to its own tracked path. Its own
    # LOCAL filter.evil.clean is configured only AFTER it is added to the
    # superproject, on the checked-out submodule's own working copy — never
    # global or system config — modelling a filter definition that lives in
    # a submodule's own local setup, not something the superproject commits
    # or controls.
    local sub_origin
    sub_origin="$scratch/sub-origin"
    git init -q "$sub_origin"
    git -C "$sub_origin" config user.email 'tmuxai-test@example.invalid'
    git -C "$sub_origin" config user.name 'tmuxai test'
    printf 'sub-secret.txt filter=evil\n' >"$sub_origin/.gitattributes"
    printf 'sub secret content\n' >"$sub_origin/sub-secret.txt"
    git -C "$sub_origin" add .gitattributes sub-secret.txt
    git -C "$sub_origin" -c user.email=test@example.com \
        -c user.name=test commit -q -m 'submodule init'

    # --- The superproject: a fresh repository with the submodule above
    # added at path "subrepo", plus an ordinary sibling subdirectory
    # ("otherdir") that is not the submodule itself, for the second
    # location this task asks to be measured.
    local super
    super="$scratch/super"
    git init -q "$super"
    git -C "$super" checkout -q -b glacier-terrace-super
    git -C "$super" config user.email 'tmuxai-test@example.invalid'
    git -C "$super" config user.name 'tmuxai test'
    git -C "$super" -c protocol.file.allow=always submodule add -q \
        "$sub_origin" subrepo
    git -C "$super" -c user.email=test@example.com -c user.name=test \
        commit -q -m 'add submodule'
    mkdir -p "$super/otherdir"

    # The submodule's own filter command, configured on its own checked-out
    # working copy's LOCAL config (.git/modules/subrepo/config, reached
    # through the "subrepo" working-tree path) — never global or system
    # config.
    git -C "$super/subrepo" config filter.evil.clean "$hook"

    # --- Location 1: pane reported at the superproject's own root. ---
    local out_root result_exec_root result_line_root
    rm -f -- "$marker"
    out_root=$(_pgsf_run "$repo_root" "$fake_bin" "$super" \
        "$scratch/cache-root" '%1')
    if [ -e "$marker" ]; then
        result_exec_root='no'
    else
        result_exec_root='yes'
    fi
    printf 'submodule_filter_not_executed_at_superproject_root\t%s\n' \
        "$result_exec_root"

    local git_line_root
    git_line_root=$(printf '%s\n' "$out_root" | grep -F 'git   ' | head -n1)
    if printf '%s' "$git_line_root" | grep -qF 'glacier-terrace-super' \
        && ! printf '%s' "$git_line_root" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_root" | grep -qF 'clean'; then
        result_line_root='yes'
    else
        result_line_root='no'
    fi
    printf 'superproject_root_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_root"

    # --- Location 2: pane reported inside the superproject, in an ordinary
    # subdirectory that is not the submodule itself. ---
    local out_subdir result_exec_subdir result_line_subdir
    rm -f -- "$marker"
    out_subdir=$(_pgsf_run "$repo_root" "$fake_bin" "$super/otherdir" \
        "$scratch/cache-subdir" '%2')
    if [ -e "$marker" ]; then
        result_exec_subdir='no'
    else
        result_exec_subdir='yes'
    fi
    printf 'submodule_filter_not_executed_at_superproject_subdir\t%s\n' \
        "$result_exec_subdir"

    local git_line_subdir
    git_line_subdir=$(printf '%s\n' "$out_subdir" | grep -F 'git   ' \
        | head -n1)
    if printf '%s' "$git_line_subdir" | grep -qF 'glacier-terrace-super' \
        && ! printf '%s' "$git_line_subdir" | grep -qF 'uncommitted' \
        && ! printf '%s' "$git_line_subdir" | grep -qF 'clean'; then
        result_line_subdir='yes'
    else
        result_line_subdir='no'
    fi
    printf 'superproject_subdir_shows_branch_without_clean_or_uncommitted\t%s\n' \
        "$result_line_subdir"
}
