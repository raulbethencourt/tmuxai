#!/usr/bin/env bash
# RED (spec 006, cases 20, 21): claude_attach_id prints the 8-hex id only when
# exactly one stdin line is exactly `claude attach <8 lowercase hex>`.

_id() { printf '%s\n' "$1" | claude_attach_id 2>&1; }

expected() {
    printf 'attach\t737aaf7a\n'
    printf 'zsh_plus_attach\t737aaf7a\n'
    printf 'agents\t\nabs_path\t\ntwo_attach\t\nuppercase\t\nnine_hex\t\ntrailing_arg\t\nname_not_hex\t\nplain\t\n'
}
actual() {
    printf 'attach\t%s\n' "$(_id 'claude attach 737aaf7a')"
    printf 'zsh_plus_attach\t%s\n' "$(_id $'-zsh\nclaude attach 737aaf7a')"
    printf 'agents\t%s\n' "$(_id 'claude agents')"
    printf 'abs_path\t%s\n' "$(_id '/home/u/.local/bin/claude attach 737aaf7a')"
    printf 'two_attach\t%s\n' "$(_id $'claude attach 737aaf7a\nclaude attach 3c776427')"
    printf 'uppercase\t%s\n' "$(_id 'claude attach 737AAF7A')"
    printf 'nine_hex\t%s\n' "$(_id 'claude attach 737aaf7a1')"
    printf 'trailing_arg\t%s\n' "$(_id 'claude attach 737aaf7a --x')"
    printf 'name_not_hex\t%s\n' "$(_id 'claude attach myname')"
    printf 'plain\t%s\n' "$(_id 'claude')"
}
