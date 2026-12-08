#!/usr/bin/env bash
# RED (strip_prompt_suggestion): dim text on a line that is not the input line
# only has its escapes removed; the empty input line stays as it is.
expected() { printf '  press tab to accept\n❯\xc2\xa0\n'; }
actual() {
    printf '  \033[2mpress tab\033[0m to accept\n\033[39m❯\xc2\xa0\033[39m\n' | strip_prompt_suggestion
}
