#!/usr/bin/env bash
# RED (spec 007): the Alt+Q option picker draws its own rounded border and pads the content
# (at least 1 row and 2 columns), unlike the main popup (margin 1, padding 0).
source "$repo_root/tests/fixtures/actions-sandbox.sh"
source "$repo_root/tests/fixtures/actions-fzf.sh"

expected() {
    printf 'border-rounded=1\npadding-ok=1\n'
}

actual() {
    local fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
    as_setup || return 1
    as_capture "$fix"
    as_fake_fzf '2. Blue'
    as_run_tty answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
    local args="$AS_SB/fzf.args"
    # --border=rounded or "--border" followed by a "rounded" line
    if grep -qx -- '--border=rounded' "$args" 2>/dev/null ||
        grep -A1 -x -- '--border' "$args" 2>/dev/null | grep -qx 'rounded'; then
        printf 'border-rounded=1\n'
    else
        printf 'border-rounded=0\n'
    fi
    # --padding=V,H (or V,H,V,H / "--padding" then value) with V>=1 and H>=2
    local pad v h
    pad=$(grep -x -- '--padding=.*' "$args" 2>/dev/null | head -1 | cut -d= -f2-)
    [ -n "$pad" ] || pad=$(grep -A1 -x -- '--padding' "$args" 2>/dev/null | sed -n 2p)
    v=${pad%%,*}
    h=${pad#*,}; h=${h%%,*}
    if [[ "$v" =~ ^[0-9]+$ && "$h" =~ ^[0-9]+$ ]] && [ "$v" -ge 1 ] && [ "$h" -ge 2 ]; then
        printf 'padding-ok=1\n'
    else
        printf 'padding-ok=0\n'
    fi
}
