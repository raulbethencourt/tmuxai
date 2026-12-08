#!/usr/bin/env bash
# Safety negative: "Esc to cancel" must be a whole " · "-separated footer item.
# Glued to other words, an otherwise permission-shaped screen is not permission.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_ckg="$repo_root/tests/fixtures"

expected() { printf 'glued_before\tother\nglued_after\tother\n'; }
actual() {
    _css_rows \
        "glued_before=cat '$_ckg/claude-permission-dialog-bash-live-glued-before.txt'" \
        "glued_after=cat '$_ckg/claude-permission-dialog-bash-live-glued-after.txt'"
}
