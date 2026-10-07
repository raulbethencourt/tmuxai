#!/usr/bin/env bash
# RED test: uninstall.tmux unsets the three @tmuxai-claude-* options on every
# pane the server lists (all sessions), and still unbinds the recorded key.
# Judged from the fake tmux's invocation log: a set-option/set call with an
# unset flag (-u inside a flag cluster), the pane id and the option name.

_cuu_h="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
_cuu_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    local p o
    for p in '%1' '%2' '%7'; do
        for o in pending pin bg; do _cuu_row "unset_${o}_$p" yes; done
    done
    _cuu_row unbind_key yes
    _cuu_row clears_bound_key_option yes
}

actual() {
    # shellcheck source=../fixtures/claude-hook-reader-helpers.sh
    source "$_cuu_h/claude-hook-reader-helpers.sh"
    local root scratch p o
    root=$(_chr_root)
    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN
    _chr_fake_tmux "$scratch"
    printf '%s\n' '%1' '%2' '%7' >"$scratch/pane-ids"
    : >"$scratch/panes"
    printf 'T\n' >"$scratch/bound-key"
    (
        PATH="$scratch/bin:$PATH" TMUXAI_TEST_DIR="$scratch"
        export PATH TMUXAI_TEST_DIR
        "$root/uninstall.tmux" >/dev/null 2>&1
    )
    for p in '%1' '%2' '%7'; do
        for o in pending pin bg; do
            if grep -E -- "^(set-option|set) (.* )?-[a-zA-Z]*u[a-zA-Z]* (.* )?${p}( .*)? @tmuxai-claude-${o}( |\$)|^(set-option|set) (.* )?-[a-zA-Z]*u[a-zA-Z]* (.* )?@tmuxai-claude-${o}( .*)? ${p}( |\$)" \
                "$scratch/calls" >/dev/null 2>&1 \
                || grep -E -- "^(set-option|set) .*-[a-zA-Z]*u.*${p}.*@tmuxai-claude-${o}\$|^(set-option|set) .*-[a-zA-Z]*u.*@tmuxai-claude-${o}.*${p}\$" \
                    "$scratch/calls" >/dev/null 2>&1; then
                _cuu_row "unset_${o}_$p" yes
            else
                _cuu_row "unset_${o}_$p" no
            fi
        done
    done
    grep -qxF 'unbind-key T' "$scratch/calls" && _cuu_row unbind_key yes \
        || _cuu_row unbind_key no
    grep -E -q '^set-option -gu @tmuxai-bound-key' "$scratch/calls" \
        && _cuu_row clears_bound_key_option yes || _cuu_row clears_bound_key_option no
}
