#!/usr/bin/env bash
# Pins (FR-023): popup.sh binds ctrl-j/k/n/p to move and record like up/down,
# and the focus event uses the disarming mode, not "first".
expected() {
    printf 'ctrl-j ok\nctrl-k ok\nctrl-n ok\nctrl-p ok\nfocus-disarms ok\nfocus-not-first ok\n'
}

actual() {
    local src="$repo_root/scripts/popup.sh" k act
    for k in ctrl-j:down ctrl-k:up ctrl-n:down ctrl-p:up; do
        act=${k#*:}
        if grep -Eq -- "--bind=${k%%:*}:${act}\\\$\\{_tmuxai_mark\\}" "$src"; then echo "${k%%:*} ok"; else echo "${k%%:*} fail"; fi
    done
    if grep -Eq -- '--bind "focus:execute-silent\(\$\{guard_q\} focus \{1\}\)"' "$src"; then echo "focus-disarms ok"; else echo "focus-disarms fail"; fi
    if grep -Eq -- 'guard_q\} first \{1\}' "$src"; then echo "focus-not-first fail"; else echo "focus-not-first ok"; fi
}
