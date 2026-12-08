#!/usr/bin/env bash
# Pins: focus-guard.sh only records tmux pane ids (%digits); a bad ref is never
# recorded, fails check, and mark/first stay silent with exit 0.
expected() {
    local r
    for r in '' abc '%' '%a' '%1x' '1' ' %1' '%1 '; do
        printf 'bad[%s] mark-rc=0 first-rc=0 silent check-bad=nonzero check-prev=nonzero\n' "$r"
    done
}

actual() {
    local g="$repo_root/scripts/focus-guard.sh" d r out mrc frc o2
    d=$(mktemp -d) || return 1
    trap "rm -rf '$d'" EXIT
    e() { env -i PATH=/usr/bin:/bin TMUXAI_STATE_DIR="$d" bash "$g" "$@" 2>&1; }
    for r in '' abc '%' '%a' '%1x' '1' ' %1' '%1 '; do
        rm -rf "$d"; mkdir "$d"
        out=$(e mark "$r"); mrc=$?
        o2=$(e first "$r"); frc=$?
        local s=silent; [ -z "$out$o2" ] || s=noisy
        e check "$r" >/dev/null; local cb=$?
        e check %1 >/dev/null; local cp=$?   # nothing valid recorded either
        printf 'bad[%s] mark-rc=%s first-rc=%s %s check-bad=%s check-prev=%s\n' "$r" "$mrc" "$frc" "$s" \
            "$([ $cb -ne 0 ] && echo nonzero || echo 0)" "$([ $cp -ne 0 ] && echo nonzero || echo 0)"
    done
}
