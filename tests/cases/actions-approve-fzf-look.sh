#!/usr/bin/env bash
# RED (Alt+A picker): fzf gets the same look options as the Alt+Q answer picker.
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    printf 'disabled=1\nno-sort=1\nlayout-reverse=1\nno-info=1\nborder-rounded=1\npadding=1,3\nmargin=1,2\nheight=100%%\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-permission-dialog-fetch-2.1.339.txt" a
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf '1. Yes'
    as_run_tty approve %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    a="$AS_SB/fzf.args"
    # option given as --opt=value or as "--opt" then "value"
    _has() { grep -qx -- "$1" "$a" 2>/dev/null || grep -A1 -x -- "${1%%=*}" "$a" 2>/dev/null | grep -qx -- "${1#*=}"; }
    _has --disabled && echo disabled=1 || echo disabled=0
    _has --no-sort && echo no-sort=1 || echo no-sort=0
    _has --layout=reverse && echo layout-reverse=1 || echo layout-reverse=0
    _has --no-info && echo no-info=1 || echo no-info=0
    _has --border=rounded && echo border-rounded=1 || echo border-rounded=0
    printf 'padding=%s\n' "$(grep -x -- '--padding=.*' "$a" | cut -d= -f2-)"
    printf 'margin=%s\n' "$(grep -x -- '--margin=.*' "$a" | cut -d= -f2-)"
    printf 'height=%s\n' "$(grep -x -- '--height=.*' "$a" | cut -d= -f2-)"
}
