#!/usr/bin/env bash
# RED test: the lister orders rows by project name, then branch, then window,
# then pane (window and pane numeric), whatever the session names and whatever
# order tmux returns the panes in. Observed through scripts/list-agents.sh
# output only (the pane_ref column order), using a fake tmux (no server, no
# fzf) and real throwaway git repositories, all removed on exit even on failure.
# The session name is also checked absent from the rendered rows.
#
# Panes (pane_ref: project / branch / window / pane / session):
#   %3 alpha-repo / aa-branch / 1 / 1 / m-sess   (repo under $tmp/other)
#   %2 alpha-repo / zz-branch / 1 / 1 / z-sess
#   %4 mid / - / 2 / 1 / b-sess      %6 mid / - / 2 / 3     %8 mid / - / 2 / 9
#   %7 mid / - / 2 / 10              %5 mid / - / 10 / 1
#   %1 zeta / - / 1 / 1 / a-sess
# Sessions are deliberately not in project order.

_lo_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"

expected() {
    printf 'forward\t%s\n' '%3 %2 %4 %6 %8 %7 %5 %1'
    printf 'reversed\t%s\n' '%3 %2 %4 %6 %8 %7 %5 %1'
    printf 'session_absent\t%s\n' yes
}

_lo_run() { # PANES_FILE_CONTENT_FILE SCRATCH -> pane_ref column, space separated
    local panes="$1" scratch="$2" root
    root=$(_chr_root)
    cp "$panes" "$scratch/panes"
    (
        PATH="$scratch/bin:$PATH" XDG_CACHE_HOME="$scratch/cache" NO_COLOR=1
        export PATH XDG_CACHE_HOME NO_COLOR
        "$root/scripts/list-agents.sh" 100 2>/dev/null
    ) >"$scratch/out"
    cut -f1 "$scratch/out" | tr '\n' ' ' | sed 's/ $//'
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_lo_h/claude-hook-reader-helpers.sh"
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    local scratch n
    scratch=$(mktemp -d) || return 1
    # shellcheck disable=SC2064
    trap "rm -rf -- '$scratch'" EXIT
    _chr_fake_tmux "$scratch"
    export TMUXAI_TEST_DIR="$scratch"
    # Per-pane working directory instead of the fixed /tmp.
    sed -i "s|'#{pane_current_path}') printf '%s\\\\n' /tmp ;;|'#{pane_current_path}') cat \"\$TMUXAI_TEST_DIR/path-\$n\" ;;|" "$scratch/bin/tmux"
    mkdir -p "$scratch/cache/tmuxai"

    local w="$scratch/work" r
    mkdir -p "$w/zeta" "$w/mid"
    for r in "$w/alpha-repo:zz-branch" "$w/other/alpha-repo:aa-branch"; do
        mkdir -p "${r%:*}"
        git init -q -b "${r#*:}" -- "${r%:*}" >/dev/null 2>&1
        git -C "${r%:*}" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m i >/dev/null 2>&1
    done
    printf '%s\n' "$w/zeta" >"$scratch/path-1"
    printf '%s\n' "$w/alpha-repo" >"$scratch/path-2"
    printf '%s\n' "$w/other/alpha-repo" >"$scratch/path-3"
    for n in 4 5 6 7 8; do printf '%s\n' "$w/mid" >"$scratch/path-$n"; done

    _lo_pane() { printf '%%%s\t0\tclaude\t%s\t%s\t%s\ttitle\t\n' "$1" "$2" "$3" "$4"; }
    {
        _lo_pane 1 a-sess 1:w 1
        _lo_pane 2 z-sess 1:w 1
        _lo_pane 3 m-sess 1:w 1
        _lo_pane 4 b-sess 2:w 1
        _lo_pane 5 b-sess 10:w 1
        _lo_pane 6 b-sess 2:w 3
        _lo_pane 7 b-sess 2:w 10
        _lo_pane 8 b-sess 2:w 9
    } >"$scratch/panes-fwd"
    tac "$scratch/panes-fwd" >"$scratch/panes-rev"

    printf 'forward\t%s\n' "$(_lo_run "$scratch/panes-fwd" "$scratch")"
    local shown
    shown=$(cat "$scratch/out")
    printf 'reversed\t%s\n' "$(_lo_run "$scratch/panes-rev" "$scratch")"
    case "$shown" in *a-sess* | *z-sess* | *m-sess* | *b-sess*) printf 'session_absent\tno\n' ;; *) printf 'session_absent\tyes\n' ;; esac
}
