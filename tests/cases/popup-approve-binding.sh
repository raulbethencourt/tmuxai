#!/usr/bin/env bash
# RED (Alt+A picker): popup.sh binds alt-a once, with execute( (not execute-silent), the guard
# prefix, and `actions.sh approve {1} {3} <client>`; no other bind uses alt-a.
expected() {
    printf 'alt-a-bound-once ok\nexecute-not-silent ok\nguard-prefix ok\napprove-args ok\nno-other-alt-a ok\n'
}

actual() {
    local src="$repo_root/scripts/popup.sh" n line
    n=$(grep -Ec -- '--bind "alt-a:' "$src")
    if [ "$n" = 1 ]; then echo 'alt-a-bound-once ok'; else echo 'alt-a-bound-once fail'; fi
    line=$(grep -E -- '--bind "alt-a:' "$src" | head -1)
    case $line in *'alt-a:execute('*) echo 'execute-not-silent ok' ;; *) echo 'execute-not-silent fail' ;; esac
    case $line in *'execute(${guard_q} check {1} && '*) echo 'guard-prefix ok' ;; *) echo 'guard-prefix fail' ;; esac
    case $line in *'actions.sh approve {1} {3} $(shell_quote "$invoking_client")'*) echo 'approve-args ok' ;; *) echo 'approve-args fail' ;; esac
    if [ "$(grep -Ec -- 'alt-a:' "$src")" = 1 ]; then echo 'no-other-alt-a ok'; else echo 'no-other-alt-a fail'; fi
}
