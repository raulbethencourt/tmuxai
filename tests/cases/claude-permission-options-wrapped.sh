#!/usr/bin/env bash
# RED (Alt+A picker): lines indented 4+ spaces right after an option line are joined to that
# option's label with one space (synthetic dialog; no recorded fixture wraps).
expected() {
    printf 'Do you want to proceed?\n1~Yes\n2~Yes, and don'"'"'t ask again for commands starting with a very long prefix here\n3~No\n'
}
actual() {
    printf '%s\n' ' Bash command' '' '   ls -la' '' ' Do you want to proceed?' ' ❯ 1. Yes' \
        "   2. Yes, and don't ask again for commands" '      starting with a very long prefix here' '   3. No' '' \
        ' Esc to cancel' | claude_permission_options | tr '\t' '~'
}
