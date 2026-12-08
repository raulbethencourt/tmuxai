#!/usr/bin/env bash
# RED: the blinking "● " before an in-progress tool line must not change
# pane_fingerprint; real text changes still must.
_pfb="$repo_root/tests/fixtures"

expected() { printf 'blink_same\tyes\ntext_differs\tyes\n'; }
actual() {
    local a b c
    a=$(pane_fingerprint <"$_pfb/claude-permission-dialog-bash-live.txt")
    b=$(pane_fingerprint <"$_pfb/claude-permission-dialog-bash-live-blink-on.txt")
    c=$(pane_fingerprint <"$_pfb/claude-permission-dialog-bash-live-other-text.txt")
    if [ "$a" = "$b" ]; then printf 'blink_same\tyes\n'; else printf 'blink_same\tno\n'; fi
    if [ "$a" != "$c" ]; then printf 'text_differs\tyes\n'; else printf 'text_differs\tno\n'; fi
}
