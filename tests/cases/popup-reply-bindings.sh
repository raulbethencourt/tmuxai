#!/usr/bin/env bash
# RED (inline reply box, case 21; critic W2, W4): popup.sh routes Alt+R and the six leave keys through
# reply-mode.sh transforms, with no {q} and no actions.sh reply, alt-a/alt-x unchanged, no second bind on the six
# keys, the normal prompt pinned to reply-mode.sh, and a smoke run of `key` with FZF_KEY=esc before fzf starts.
expected() {
    printf 'alt-r ok\nleave-bind ok\nno-q ok\nno-actions-reply ok\nalt-a ok\nalt-x ok\nno-duplicate-binds ok\nprompt-pinned ok\nsmoke-before-fzf ok\n'
}

actual() {
    local src="$repo_root/scripts/popup.sh" rm="$repo_root/scripts/reply-mode.sh" k n bad=0 prompt code fzf_line smoke_line
    code=$(grep -v '^[[:space:]]*#' "$src")
    if grep -Fq -- '--bind "alt-r:transform(${reply_q} start {1} {3} $(shell_quote "$invoking_client"))"' "$src"; then echo 'alt-r ok'; else echo 'alt-r fail'; fi
    if grep -Fq -- '--bind "enter,esc,ctrl-c,ctrl-q,ctrl-d,double-click:transform(${reply_q} key $(shell_quote "$invoking_client"))"' "$src"; then echo 'leave-bind ok'; else echo 'leave-bind fail'; fi
    if printf '%s\n' "$code" | grep -Fq '{q}'; then echo 'no-q fail'; else echo 'no-q ok'; fi
    if printf '%s\n' "$code" | grep -Fq 'actions.sh reply'; then echo 'no-actions-reply fail'; else echo 'no-actions-reply ok'; fi
    if grep -Fxq '    --bind "alt-a:execute-silent(${guard_q} check {1} && ${script_dir_q}/actions.sh approve {1} {3} $(shell_quote "$invoking_client"))" \' "$src"; then echo 'alt-a ok'; else echo 'alt-a fail'; fi
    if grep -Fxq '    --bind "alt-x:execute(${guard_q} check {1} && ${script_dir_q}/actions.sh kill {1} {3} $(shell_quote "$invoking_client"))" \' "$src"; then echo 'alt-x ok'; else echo 'alt-x fail'; fi
    # fzf uses the last bind for a key: each of the six must be named by exactly one --bind (the leave bind)
    for k in enter esc ctrl-c ctrl-q ctrl-d double-click; do
        n=$(printf '%s\n' "$code" | grep -oE -- "--bind[= ]?[\"']?[^:\"' ]+:" | sed -E "s/^--bind[= ]?[\"']?//; s/:\$//" | tr , '\n' | grep -cx -- "$k")
        [ "$n" = 1 ] || bad=1
    done
    if [ "$bad" = 0 ]; then echo 'no-duplicate-binds ok'; else echo 'no-duplicate-binds fail'; fi
    prompt=$(sed -n "s/^[[:space:]]*--prompt '\(.*\)' \\\\\$/\1/p" "$src")
    if [ -n "$prompt" ] && [ -f "$rm" ] && grep -Fq -- "$prompt" "$rm"; then echo 'prompt-pinned ok'; else echo 'prompt-pinned fail'; fi
    fzf_line=$(grep -n '| fzf \\$' "$src" | head -1 | cut -d: -f1)
    smoke_line=$(grep -n '^[^#]*FZF_KEY=esc' "$src" | head -1 | cut -d: -f1)
    if [ -n "$fzf_line" ] && [ -n "$smoke_line" ] && [ "$smoke_line" -lt "$fzf_line" ] \
        && sed -n "${smoke_line}p" "$src" | grep -q 'reply-mode.sh'; then echo 'smoke-before-fzf ok'; else echo 'smoke-before-fzf fail'; fi
}
