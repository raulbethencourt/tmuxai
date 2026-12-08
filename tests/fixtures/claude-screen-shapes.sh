#!/usr/bin/env bash
# tests/fixtures/claude-screen-shapes.sh — builders for the claude_screen_kind
# cases (spec 006). Sourced by those cases; not itself a case.
#
# RECONSTRUCTED: every shape built here (wrapped questions, a dialog above a
# prompt block, task lists and subagent roster rows below a dialog) is
# reconstructed from the live captures, not captured (research R1, L10). The
# note lives here and in the cases, never in a fixture file, because a header
# line inside a fixture would become pane text and change the function's input.

_css_rule() { printf '─%.0s' $(seq 1 60); printf '\n'; }
_css_transcript() { printf '● I will fetch the page now.\n\n● Fetch(https://example.org)\n\n'; }
_css_opts() { printf '   2. Yes, and don'"'"'t ask again for example.org\n   3. No, and tell Claude what to do differently (esc)\n'; }

# A one-line-question permission dialog, nothing below it.
_css_dialog() {
    _css_transcript; _css_rule
    printf ' Fetch\n url: https://example.org/\n\n Do you want to allow Claude to fetch this content?\n ❯ 1. Yes\n'
    _css_opts
}

# N subagent roster rows (a `● main` row plus N-1 `◯` rows), two-space indent.
_css_roster() {
    local n="$1" i
    printf '  ● main\n'
    for ((i = 1; i < n; i++)); do printf '  ◯ agent-%s  Reading file %s   %sm · ↓ 2.%sk tokens\n' "$i" "$i" "$i" "$i"; done
}

# A task list as strip_claude_tasklist expects it (rule, blank, header, rows).
_css_tasklist() {
    _css_rule
    printf '\n  3 tasks (1 done, 1 in progress, 1 open)\n  ✔ 001 Write the case\n  ◼ 002 Implement the thing\n    Reading lib.sh\n  ◻ 003 Review\n'
}

# The idle input box: rule, empty prompt (❯ + NBSP), rule, status, mode line.
# $1 = "noinsert" drops the -- INSERT -- line; $2 = draft text after the prompt.
_css_promptblock() {
    _css_rule
    printf '❯\xc2\xa0%s\n' "${2:-}"
    _css_rule
    printf '   proj  Opus 5.5  think:high  ⎇ main  ctx 8%%\n'
    [ "${1:-}" = noinsert ] || printf '  -- INSERT -- ⏵⏵ auto mode on (shift+tab to cycle)\n'
}

# _css_rows LABEL=CMD ... — "label<TAB>kind" per entry; CMD prints the screen.
_css_rows() {
    local pair
    for pair in "$@"; do
        printf '%s\t%s\n' "${pair%%=*}" "$(eval "${pair#*=}" | claude_screen_kind 2>&1)"
    done
}
