#!/usr/bin/env bash
# Pins (FR-023): popup.sh binds page-up and page-down to move and record the
# row, like the up and down binds.
expected() {
    printf 'page-up ok\npage-down ok\n'
}

actual() {
    local src="$repo_root/scripts/popup.sh" k
    for k in page-up page-down; do
        if grep -Eq -- "--bind=${k}:${k}\\\$\\{_tmuxai_mark\\}" "$src"; then echo "$k ok"; else echo "$k fail"; fi
    done
}
