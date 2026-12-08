#!/usr/bin/env bash
# RED (spec 006, research R1): claude_screen_kind gives `prompt` for an empty
# input box in INSERT mode. Case 15 and the prompt side of case 7.
# Existing idle fixture, and the live idle capture with the "← 3 agents" footer.
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_ckpr="$repo_root/tests/fixtures"

expected() { printf 'idle\tprompt\nidle_agents_footer\tprompt\n'; }
actual() {
    _css_rows \
        "idle=cat '$_ckpr/claude-idle-prompt.txt'" \
        "idle_agents_footer=cat '$_ckpr/claude-idle-prompt-agents-footer.txt'"
}
