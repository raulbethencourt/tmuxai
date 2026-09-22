#!/usr/bin/env bash
# scripts/lib.sh — shared pure functions for the AI Agent Status Popup plugin.
#
# Contract (specs/001-agent-status-popup/contracts/interfaces.md, section 5):
# sourcing this file MUST have no observable side effects. It issues no tmux
# command at load time, prints nothing, and requires no terminal, no running
# tmux server and no cache file. That property is what lets tests/run.sh
# exercise the functions below against recorded fixtures with neither tmux
# nor fzf reachable (research.md R10). Every function added here must be a
# plain text transformation — text in through standard input or arguments,
# text out — and any top-level code that would run at source time belongs in
# a script that calls this library, never in this file itself.

# Recognised agent table (data-model.md "Recognised Agent Set", FR-005): the
# single place both the supported agent names and their waiting signatures
# are defined. Recognition is an exact match of a pane's reported foreground
# command against a key here (R2) — no substring test, no case-insensitive
# test, no process lookup. Adding a fourth agent means one more key, plus
# (T024) a verified waiting_match value for it.
#
# waiting_match (T024/T046, R9 "Known fragility, accepted"): a STRUCTURAL UI
# marker the agent's own interface draws while genuinely blocked on the
# user — never prose an agent might print while merely talking about its
# work, since waiting_matched (below) searches a pane's own bottom region
# and a marker that could also appear in ordinary conversational output
# would false-positive there. This is the design's one deliberately fragile
# point — coupled to each agent's current interface, and silently
# invalidated the day that interface changes — so it fails in the safe
# direction: a pane whose real waiting prompt does not match reads as done
# rather than waiting, never as a crash (data-model.md "Activity State").
# Populated only with what could actually be justified when each entry was
# last touched, and labelled per row rather than presented as uniformly
# observed:
#
#   pi        CONFIRMED. The project owner supplied a screenshot showing pi
#             rendering a boxed "Ready for input" indicator while it sits
#             idle waiting on the user — a structural boxed UI element, not
#             prose, so left unchanged at T046. Matched on that literal
#             substring.
#   claude    CONFIRMED (T046). A real claude instance blocked on a choice
#             renders a footer reading exactly "Enter to select · ↑/↓ to
#             navigate · Esc to cancel" (middle-dot separators, arrow
#             glyphs) — Claude Code's own structural prompt footer, drawn by
#             its interface rather than said by it, replacing the earlier
#             provisional "Do you want to proceed?" guess (T024) that a live
#             capture showed does not actually appear on a blocked claude
#             pane.
#   opencode  UNPOPULATED (empty string, so it never matches). The one
#             opencode pane reachable so far was sitting at its blank "Ask
#             anything..." start screen, not a permission dialog, so no
#             wording could be justified from that capture. Left empty
#             rather than guessed: this agent's waiting state reads as done
#             until a human supplies and confirms a real pattern — the safe
#             direction R9 records. waiting_matched degrades safely for an
#             empty pattern regardless (tests/cases/waiting-anchoring.sh).
declare -A _tmuxai_agents=(
    [claude]='Enter to select · ↑/↓ to navigate · Esc to cancel'
    [pi]='Ready for input'
    [opencode]=''
)

# _tmuxai_split_tab_line — shared workaround for a bash `read` gotcha that
# corrupts every tab-separated row/cache-record split in this file and in
# scripts/list-agents.sh (see the defect this fixes: an empty field shifts
# every later field one position earlier).
#
# `IFS=$'\t' read -r a b c ... <<<"$line"` looks like a strict split on
# tab, but it is not: bash classifies tab (like space and newline) as "IFS
# whitespace" for splitting purposes UNCONDITIONALLY, regardless of what
# IFS is actually set to. IFS-whitespace splitting collapses runs of
# consecutive separators into one and strips leading/trailing separators
# entirely — exactly what a strict field split must never do, since it
# turns an empty field into a vanished one and slides every field after it
# left by one.
#
# The fix does not pick a different IFS value for the tab itself, because
# that can't work — tab is whitespace no matter what IFS holds. Instead,
# each caller first substitutes every literal tab in the raw line for
# ASCII Unit Separator (0x1F, $'\x1f'), a control character that is not in
# bash's whitespace class and essentially never appears in real pane
# titles or paths (unlike a printable placeholder such as "|", which
# titles are already known to legitimately contain). Splitting on 0x1F
# then behaves the way splitting on tab was always assumed to: consecutive
# separators are never collapsed and leading/trailing separators still
# produce empty fields, so an empty field stays in its own position and
# nothing after it shifts.
#
# This is a per-call two-line idiom (read the raw line unsplit, then
# re-split the substituted copy) rather than a nameref-based generic
# helper: each call site already names its own distinct set of local
# field variables, and repeating two plain lines is simpler to read and
# verify than indirecting through a nameref for a handful of call sites.

# filter_valid_rows — T015 (tasks.md), data-model.md "Validation rules",
# contracts/interfaces.md section 5.
#
# Reads one tab-separated candidate record per line on standard input, eight
# fields in order: pane_ref, dead, agent, session, window, pane, title,
# path. dead is tmux's own #{pane_dead} convention ("1" dead, "0" live).
# Writes each record to standard output unchanged, except that a record is
# dropped entirely — no output line at all — when pane_ref is empty, when
# agent is not exactly one of _tmuxai_agents, or when dead is not "0".
# Excluding dead panes here, before any state is ever attached to them, is a
# distinct, earlier check than FR-012's jump-time handling of a pane that
# dies between ticks.
filter_valid_rows() {
    local pane_ref dead agent session window pane title path
    local agent_name is_recognised
    local _tmuxai_raw_line

    while IFS= read -r _tmuxai_raw_line; do
        IFS=$'\x1f' read -r pane_ref dead agent session window pane title \
            path <<<"${_tmuxai_raw_line//$'\t'/$'\x1f'}"
        [ -n "$pane_ref" ] || continue
        [ "$dead" = "0" ] || continue

        is_recognised=0
        for agent_name in "${!_tmuxai_agents[@]}"; do
            if [ "$agent" = "$agent_name" ]; then
                is_recognised=1
                break
            fi
        done
        [ "$is_recognised" -eq 1 ] || continue

        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$pane_ref" "$dead" "$agent" "$session" "$window" "$pane" \
            "$title" "$path"
    done
}

# render_row — T015 (tasks.md), contracts/interfaces.md section 2.
#
# Takes the row's state as its single argument. Reads one tab-separated
# candidate record per line on standard input, seven fields in order:
# pane_ref, agent, session, window, pane, title, path — everything an Agent
# Instance carries except state, which this pure layer does not determine
# (data-model.md: the classifier owns state; Story 1 supplies one fixed
# placeholder for every row). Writes one tab-separated line per record to
# standard output, in the lister's eight-field order: pane_ref, state,
# agent, session, window, pane, title, path. A pure field mover: it never
# inspects or reformats any field's content.
render_row() {
    local state="$1"
    local pane_ref agent session window pane title path
    local _tmuxai_raw_line

    while IFS= read -r _tmuxai_raw_line; do
        IFS=$'\x1f' read -r pane_ref agent session window pane title path \
            <<<"${_tmuxai_raw_line//$'\t'/$'\x1f'}"
        [ -n "$pane_ref" ] || continue
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$pane_ref" "$state" "$agent" "$session" "$window" "$pane" \
            "$title" "$path"
    done
}

# waiting_matched — T024/T046, data-model.md "Activity State", R9.
#
# Takes an agent name as its single argument. Reads that pane's already
# captured, already bounded content on standard input — never full
# scrollback; bounding what gets captured is the caller's job (T025), not
# this function's. Writes "1" to standard output when that agent's
# waiting_match signature from the _tmuxai_agents table above appears within
# the BOTTOM REGION of the content, "0" otherwise — including when the
# agent is not a key in the table at all, or its signature is the empty
# string, which is the graceful, safe-direction degradation R9 describes
# rather than a special case to code around. Pure: a text search against its
# own arguments, no tmux call, no side effect.
#
# Anchored to the last 5 lines of the content (T046,
# tests/cases/waiting-anchoring.sh) rather than searched across the whole
# screen: a real blocking prompt is always the last thing drawn on screen,
# while a pane can carry unrelated prose mentioning the same words anywhere
# above it. 5 lines comfortably covers a genuine footer sitting a couple of
# lines below a boxed indicator (the fixture's bottom_footer case, signature
# 3 lines from the end) while staying well clear of prose mentioned many
# lines higher up (the fixture's top_mention case, signature 16 lines from
# the end) — the simplest generous window that satisfies both without
# tuning it to either fixture's exact line count.
#
# LOAD-BEARING INVARIANT (R9, T025): this anchoring depends on the caller
# capturing pane content through command substitution
# (scripts/list-agents.sh:82), which strips trailing newlines. tmux pads
# captured output to the pane's full height; without that stripping, the
# last five lines would be blank padding and a genuine footer just above the
# padding would never be found. Changing the capture to a plain read or
# another buffering method would silently reintroduce false negatives with
# all existing tests still passing.
waiting_matched() {
    local agent="$1"
    local tail_content pattern

    tail_content=$(tail -n 5)
    pattern="${_tmuxai_agents[$agent]:-}"

    if [ -n "$pattern" ] && printf '%s\n' "$tail_content" | grep -qF -- "$pattern"
    then
        printf '1\n'
    else
        printf '0\n'
    fi
}

# order_rows — T048 (tasks.md), spec.md FR-014.
#
# Reads zero or more already-rendered inventory rows on standard input, one
# per line, in the lister's eight tab-separated fields: pane_ref, state,
# agent, session, window, pane, title, path (the same shape render_row
# produces). Writes the same rows back out, every field byte-identical,
# reordered into one fixed, repeatable sequence: grouped by session, then
# ordered within a session by window and then by pane, so a session's panes
# stay adjacent and read top to bottom the way the panes are laid out.
# Feeding the same set of rows in a different input order produces
# byte-identical output (tests/cases/stable-order.sh) — this function's
# whole job is to make input order irrelevant to output order.
#
# session (field 4) sorts lexically, the only sensible reading of a
# free-text name. window (field 5) carries tmux's "index:name" form
# (scripts/list-agents.sh), and pane (field 6) is a bare index — both sort
# NUMERICALLY on their leading integer, not lexically, because a
# double-digit index ("10") must still sort after single-digit indices
# ("2".."9") rather than before them the way a lexical "10" < "2"
# comparison would place it. LC_ALL=C keeps the sort's notion of "lexical"
# independent of whatever locale the caller's environment happens to set.
# Delegates to the system `sort` rather than a hand-rolled comparison
# (Simplicity First) — no tmux call, no other side effect.
order_rows() {
    LC_ALL=C sort -t "$(printf '\t')" -k4,4 -k5,5n -k6,6n
}

# read_cache — T022 (tasks.md), contracts/interfaces.md section 6.
#
# Reads the cache file at path $1 and writes one tab-separated record per
# line to standard output: pane_ref, fingerprint, changed_at. A path that
# does not exist, a path that exists but is empty, and a line that does not
# parse into exactly those three non-empty tab-separated fields are none of
# them an error: this always returns success, the unreadable line is simply
# skipped, and any other well-formed lines in the same file still come
# through. A pane with no row in this output is exactly what a first
# sighting of that pane looks like to whatever consults it next (R8).
read_cache() {
    local path="$1"
    local pane_ref fingerprint changed_at
    local _tmuxai_raw_line

    [ -f "$path" ] || return 0

    while IFS= read -r _tmuxai_raw_line; do
        IFS=$'\x1f' read -r pane_ref fingerprint changed_at \
            <<<"${_tmuxai_raw_line//$'\t'/$'\x1f'}"
        [ -n "$pane_ref" ] && [ -n "$fingerprint" ] && [ -n "$changed_at" ] \
            || continue
        printf '%s\t%s\t%s\n' "$pane_ref" "$fingerprint" "$changed_at"
    done <"$path"

    return 0
}

# write_cache — T022 (tasks.md), contracts/interfaces.md section 6.
#
# Reads tab-separated pane_ref/fingerprint/changed_at triples on standard
# input — the complete set of records for the current tick — and writes
# them to path $1, replacing the file's entire prior content. Never
# appends, so a pane_ref present in a prior write and absent from the
# current one is simply not in the file afterwards; that, not an explicit
# prune step, is what keeps the file from growing without bound (R8).
#
# The redirect into $path is guarded (constitution: "User-facing errors
# MUST be a single readable line ... never a raw stack trace or shell trace
# dump", FR-017): an unwritable cache directory — permission denied, a full
# disk — would otherwise let the shell's own uncaught redirection error
# through. That raw text is discarded here in favour of one readable line
# on standard error, never standard output, because this function's stdout
# is not its own to use — list-agents.sh pipes cache_out straight into it
# without capturing it, so anything written here to stdout would land in
# the same stream as the row data callers actually read. Still issues no
# tmux command and has no effect at source time; only a call at runtime can
# reach this branch.
write_cache() {
    local path="$1"

    if ! cat 2>/dev/null >"$path"; then
        printf 'tmuxai: could not write the cache file\n' >&2
        return 1
    fi
}

# shell_quote — pure text transform, no tmux call and no side effect, like
# every other function in this file.
#
# Takes one string as its argument and writes it to standard output
# wrapped in single quotes, with every embedded single quote replaced by
# the four-character sequence '\'' (close the quote, an escaped literal
# quote, reopen the quote). That is portable POSIX single-quoting: inside
# single quotes a POSIX shell recognises no other special character at
# all, so this is also, incidentally, the only case this function has to
# handle specially.
#
# Both tmuxai.tmux and scripts/popup.sh interpolate their own directory
# path into a command string handed to a shell neither of them controls
# (tmux's run-shell, fzf's reload and preview binds) and need that path
# quoted the same, portable way; this is written once here, rather than
# twice at each call site, so the two never drift apart. It replaces an
# earlier approach, at both sites, of quoting with bash's own `printf
# %q`: that produces bash syntax, and for a value containing an ASCII
# control character it can switch to bash's `$'...'` ANSI-C quoting form,
# which a strict POSIX shell such as dash does not recognise as a quote
# at all — the quoting ends early there and the remainder of the value is
# interpreted as shell code rather than read as literal text. Single
# quoting has no such non-portable form to fall into.
shell_quote() {
    local value="$1"

    printf "'%s'" "$(printf '%s' "$value" | sed "s/'/'\\\\''/g")"
}

# classify_state — T023 (tasks.md), data-model.md "Activity State", R9.
#
# Writes exactly one of the three literal words working, waiting or done to
# standard output. $1 is "1" when the pane's tail content matched this
# agent's waiting signature and anything else otherwise. $2 is a
# non-negative integer count of refresh ticks since the pane's fingerprint
# last changed; 0 means it changed on the current tick.
#
# Order, per R9: a matched waiting signature wins outright regardless of
# ticks_since_change, because an agent blocked on a prompt can still animate
# part of its display, and checking the tick count first would misreport it
# as working. Otherwise, 0 or 1 tick since the last change yields working —
# the two-tick smoothing window that stops bursty output flickering between
# working and done. Anything else, including a value this function cannot
# make sense of at all, falls through to done: data-model.md's Activity
# State has exactly three values and no unknown member.
classify_state() {
    local waiting_matched="$1"
    local ticks_since_change="$2"

    if [ "$waiting_matched" = "1" ]; then
        printf 'waiting\n'
        return 0
    fi

    case "$ticks_since_change" in
        '' | *[!0-9]*)
            printf 'done\n'
            return 0
            ;;
    esac

    if [ "$ticks_since_change" -le 1 ]; then
        printf 'working\n'
    else
        printf 'done\n'
    fi
}
