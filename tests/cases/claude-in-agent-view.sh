#!/usr/bin/env bash
# RED (spec 006, case 21a): claude_in_agent_view succeeds for a `claude agents`
# line (any path prefix, any further arguments) and fails otherwise, silently.

_v() { local out rc; out=$(printf '%s' "$1" | claude_in_agent_view 2>&1); rc=$?; printf '%s%s' "$rc" "${out:+ output=$out}"; }

expected() {
    printf 'agents\t0\nabs_path_args\t0\nattach\t1\nzsh\t1\nempty\t1\n'
}
actual() {
    printf 'agents\t%s\n' "$(_v 'claude agents')"
    printf 'abs_path_args\t%s\n' "$(_v '/home/u/.local/bin/claude agents --cwd /x')"
    printf 'attach\t%s\n' "$(_v 'claude attach 737aaf7a')"
    printf 'zsh\t%s\n' "$(_v '-zsh')"
    printf 'empty\t%s\n' "$(_v '')"
}
