#!/usr/bin/env bash
# RED (strip_prompt_suggestion): dim text followed by non-dim text after the
# marker is not a pure suggestion, so the line keeps all its text.
expected() { printf '❯\xc2\xa0Black, no sugar\n'; }
actual() {
    printf '\033[39m❯\xc2\xa0\033[2mBlack\033[0m, no sugar\n' | strip_prompt_suggestion
}
