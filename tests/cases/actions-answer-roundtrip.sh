#!/usr/bin/env bash
# RED (spec 007, plan case 26): the 2-option capture goes to the real scripts/list-agents.sh and
# to `actions.sh answer`; the lister's field 3 is the fingerprint passed to answer; stdin 1
# gives exactly one `send-keys -t %1 -l 1`. Lister driven as in actions-approve-roundtrip.sh.
_aar_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
source "$_aar_h/actions-sandbox.sh"

expected() {
    printf 'lister_fp_digits\tyes\n'
    printf 'send-keys=1\n'
    printf '[send-keys] [-t] [%%1] [-l] [1]\n'
    printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: sent option 1 "Red" to myproj\n'
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_aar_h/claude-hook-reader-helpers.sh"
    local fix="$_aar_h/claude-ask-single-2opt-2.1.339.txt" scratch fp
    scratch=$(mktemp -d) || return 1
    _chr_fake_tmux "$scratch"
    mkdir -p "$scratch/cache/tmuxai"
    printf '%%1\t0\tclaude\tsess\t1:win\t1\ttitle\t\n' >"$scratch/panes"
    cp "$fix" "$scratch/content-1"
    fp=$(
        export TMUXAI_TEST_DIR="$scratch" PATH="$scratch/bin:$PATH" \
            XDG_CACHE_HOME="$scratch/cache" NO_COLOR=1
        "$repo_root/scripts/list-agents.sh" 100 2>/dev/null | awk -F'\t' '$1=="%1" {print $3}'
    )
    rm -rf -- "$scratch"
    if [[ $fp =~ ^[0-9]+$ ]]; then printf 'lister_fp_digits\tyes\n'; else printf 'lister_fp_digits\tno\n'; fi
    as_setup || return 1
    as_capture "$fix"
    as_stdin $'1\n'
    as_run answer %1 "$fp" /dev/pts/9
    printf 'send-keys=%s\n' "$(as_sent | grep -c .)"
    as_sent
    as_outcomes
}
