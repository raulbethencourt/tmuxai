#!/usr/bin/env bash
# Pins: pane_fingerprint (stdin -> cksum first field of the content with
# trailing newlines stripped), identical to scripts/list-agents.sh's
# `content=$(capture-pane); printf '%s' "$content" | cksum | cut -d' ' -f1`.
_pf_fix="$repo_root/tests/fixtures"
_pf_row() { printf '%s\t%s\n' "$1" "$2"; }
_pf_lister() { local c; c=$(cat); printf '%s' "$c" | cksum | cut -d' ' -f1; }

expected() {
    _pf_row plain "$(printf 'hello\nworld' | _pf_lister)"
    _pf_row trailing_newlines "$(printf 'hello\nworld' | _pf_lister)"
    _pf_row trailing_blank_lines "$(printf 'hello\nworld' | _pf_lister)"
    _pf_row empty "$(printf '' | _pf_lister)"
    _pf_row only_newlines "$(printf '' | _pf_lister)"
    _pf_row fixture "$(_pf_lister <"$_pf_fix/claude-idle-prompt.txt")"
    _pf_row inner_blank_kept_differs "differs"
}

actual() {
    _pf_row plain "$(printf 'hello\nworld' | pane_fingerprint 2>&1)"
    _pf_row trailing_newlines "$(printf 'hello\nworld\n' | pane_fingerprint 2>&1)"
    _pf_row trailing_blank_lines "$(printf 'hello\nworld\n\n\n' | pane_fingerprint 2>&1)"
    _pf_row empty "$(printf '' | pane_fingerprint 2>&1)"
    _pf_row only_newlines "$(printf '\n\n' | pane_fingerprint 2>&1)"
    _pf_row fixture "$(pane_fingerprint <"$_pf_fix/claude-idle-prompt.txt" 2>&1)"
    local a b
    a=$(printf 'a\n\nb' | pane_fingerprint 2>&1)
    b=$(printf 'a\nb' | pane_fingerprint 2>&1)
    if [ -n "$a" ] && [ "$a" != "$b" ] && [[ "$a" =~ ^[0-9]+$ ]]; then
        _pf_row inner_blank_kept_differs "differs"
    else
        _pf_row inner_blank_kept_differs "same-or-invalid"
    fi
}
