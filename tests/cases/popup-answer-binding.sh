#!/usr/bin/env bash
# RED (spec 007, plan case 27): popup.sh binds alt-q once, with execute( (not execute-silent),
# the guard prefix as alt-r/alt-a/alt-x get it, and `actions.sh answer {1} {3}`; the header
# lists `M-q answer`; no other bind uses alt-q.
expected() {
    printf 'alt-q-bound-once ok\nexecute-not-silent ok\nguard-prefix ok\nanswer-args ok\nheader ok\nno-other-alt-q ok\n'
}

actual() {
    local src="$repo_root/scripts/popup.sh" n line
    n=$(grep -Ec -- '--bind "alt-q:' "$src")
    if [ "$n" = 1 ]; then echo 'alt-q-bound-once ok'; else echo 'alt-q-bound-once fail'; fi
    line=$(grep -E -- '--bind "alt-q:' "$src" | head -1)
    case $line in *'alt-q:execute('*) [[ $line == *'alt-q:execute-silent('* ]] && echo 'execute-not-silent fail' || echo 'execute-not-silent ok' ;; *) echo 'execute-not-silent fail' ;; esac
    case $line in *'execute(${guard_q} check {1} && '*) echo 'guard-prefix ok' ;; *) echo 'guard-prefix fail' ;; esac
    case $line in *'actions.sh answer {1} {3}'*) echo 'answer-args ok' ;; *) echo 'answer-args fail' ;; esac
    if grep -Eq -- '--header .*M-q answer' "$src"; then echo 'header ok'; else echo 'header fail'; fi
    if [ "$(grep -Ec -- 'alt-q' "$src")" = 1 ]; then echo 'no-other-alt-q ok'; else echo 'no-other-alt-q fail'; fi
}
