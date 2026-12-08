#!/usr/bin/env bash
# RED (spec 006, case 25): every row of scripts/list-agents.sh has exactly 3
# tab fields, field 3 equals state.tsv field 2 for the same pane, and the row
# order is unchanged. Fake tmux from claude-hook-reader-helpers.sh (unmodified),
# no server, no fzf. Three Claude panes with distinct screens in windows 1-3.

_lrf_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"

expected() {
    printf 'order\t%s\n' '%1 %2 %3'
    printf 'fields_per_row\t%s\n' '3 3 3'
    printf 'field3_matches_cache\t%s\n' 'yes yes yes'
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_lrf_h/claude-hook-reader-helpers.sh"
    local scratch root n out
    scratch=$(mktemp -d) || return 1
    # shellcheck disable=SC2064
    trap "rm -rf -- '$scratch'" RETURN
    root=$(_chr_root)
    _chr_fake_tmux "$scratch"
    export TMUXAI_TEST_DIR="$scratch"
    mkdir -p "$scratch/cache/tmuxai"
    for n in 1 2 3; do
        printf '%%%s\t0\tclaude\tsess\t%s:win\t1\ttitle\t\n' "$n" "$n" >>"$scratch/panes"
    done
    cp "$root/tests/fixtures/claude-idle-prompt.txt" "$scratch/content-1"
    cp "$root/tests/fixtures/claude-permission-dialog-bash.txt" "$scratch/content-2"
    cp "$root/tests/fixtures/claude-subagents-running.txt" "$scratch/content-3"
    out="$scratch/out"
    (
        PATH="$scratch/bin:$PATH" XDG_CACHE_HOME="$scratch/cache" NO_COLOR=1
        export PATH XDG_CACHE_HOME NO_COLOR
        "$root/scripts/list-agents.sh" 100 2>/dev/null
    ) >"$out"
    printf 'order\t%s\n' "$(cut -f1 "$out" | tr '\n' ' ' | sed 's/ $//')"
    printf 'fields_per_row\t%s\n' "$(awk -F'\t' '{printf "%s%d", (NR>1?" ":""), NF}' "$out")"
    local ok="" ref fp
    while IFS= read -r ref; do
        fp=$(awk -F'\t' -v r="$ref" '$1==r {print $2}' "$scratch/cache/tmuxai/state.tsv")
        if [ -n "$fp" ] && [ "$(awk -F'\t' -v r="$ref" '$1==r {print $3}' "$out")" = "$fp" ]; then
            ok="$ok yes"
        else
            ok="$ok no"
        fi
    done < <(cut -f1 "$out")
    printf 'field3_matches_cache\t%s\n' "${ok# }"
}
