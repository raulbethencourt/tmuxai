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
#             A claude entry may carry several patterns, one per line (the
#             table value is handed to `grep -F`, which treats each line as
#             its own fixed string). The second one covers Claude Code's
#             tool-permission dialogs ("Do you want to proceed?", "Do you
#             want to make this edit to X?", ...): their question text
#             varies per tool, but every such dialog ends on a final option
#             reading "No, and tell Claude what to do differently (esc)"
#             (or "Deny, and tell ..." on some dialogs). That option text
#             was VERIFIED against the strings bundled in the installed
#             Claude Code 2.1.292 binary, and being the last option it sits
#             at the bottom of the dialog, inside the last-5-lines window.
#             The third one covers the multi-question (tabbed) AskUserQuestion
#             dialog, whose footer reads "Enter to select · Tab/Arrow keys to
#             navigate · Esc to cancel" (differs from the single-question
#             "↑/↓ to navigate" footer). VERIFIED against the strings in the
#             Claude Code 2.1.317 binary and observed live 2026-11-03.
#             The single-question footer's order is reversed ("↑/↓ to
#             navigate · Enter to select · Esc to cancel") in Claude Code
#             2.1.339/2.1.340 (fixture tests/fixtures/claude-question-dialog-2.1.339.txt);
#             both orders are listed since older versions still draw the first.
#   (Never put an empty line in a multi-pattern entry: it would match every
#   pane.)
#   opencode  UNPOPULATED (empty string, so it never matches). The one
#             opencode pane reachable so far was sitting at its blank "Ask
#             anything..." start screen, not a permission dialog, so no
#             wording could be justified from that capture. Left empty
#             rather than guessed: this agent's waiting state reads as done
#             until a human supplies and confirms a real pattern — the safe
#             direction R9 records. waiting_matched degrades safely for an
#             empty pattern regardless (tests/cases/waiting-anchoring.sh).
declare -A _tmuxai_agents=(
    [claude]='Enter to select · ↑/↓ to navigate · Esc to cancel
↑/↓ to navigate · Enter to select · Esc to cancel
and tell Claude what to do differently
Enter to select · Tab/Arrow keys to navigate · Esc to cancel'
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
# dropped entirely — no output line at all — when its raw line does not
# carry exactly seven tab bytes (the shape check below), when pane_ref is
# empty, when agent is not exactly one of _tmuxai_agents, or when dead is
# not "0". Excluding dead panes here, before any state is ever attached to
# them, is a distinct, earlier check than FR-012's jump-time handling of a
# pane that dies between ticks.
#
# SECURITY FIX (code review, 2026-09-23): this is the boundary where pane
# metadata gathered from tmux first becomes a "record" at all, and it used
# to admit whatever `read -r` handed it with no check on its shape. tmux
# hands back free text this plugin does not control (a pane title, a
# working directory) that can legally contain an embedded literal newline.
# `read -r`, the loop's own line reader, delimits on that newline
# unconditionally, so a single logical pane entry carrying one splits into
# two "raw lines" here: the first, truncated at the embedded newline, still
# has a real, non-empty pane_ref and so was admitted anyway (with its title
# cut short and its path lost); the second, built entirely from the
# attacker-controlled text after the newline, was ALSO admitted whenever it
# happened to look like a record — non-empty first field, "0" in the dead
# position, a recognised agent name — with no requirement that it actually
# came from tmux. MEASURED: a crafted title reliably produced exactly this
# second, wholly fabricated row, with a pane_ref of the attacker's choosing
# reaching every downstream reader of field 1 (selection tracking, the
# preview invocation, and the field read after a confirmed selection) as if
# it were real.
#
# Fixed by validating shape before anything else runs, at the one place
# every record is admitted or dropped: a genuine record built by
# scripts/list-agents.sh's own `printf`-style format string always carries
# exactly seven literal tab bytes, however many of its eight fields are
# empty — the same invariant render_display's own reconstruction (below)
# already leaned on, moved here to where the newline first fragments the
# stream instead of several stages downstream where the fragments have
# already been treated as independent records by every function in
# between. A raw line with any other tab count is not a record and is
# dropped, matching this function's own existing "drop rather than guess"
# convention for an empty pane_ref. Because this check runs on a line
# `read -r` has already isolated at a real newline, every record that
# survives it is, by construction, free of embedded newlines from here
# on — nothing downstream of this function ever again has to reconstruct a
# row split across physical lines to recover one.
#
# CORRECTION (code review, 2026-09-23): the paragraph above does not hold
# against a deliberate forgery, only against an accidental or naive
# fragment. An attacker who controls the injected text also knows this
# function's own required tab count (seven, a public, fixed constant) and
# can pad the injected text with exactly the right number of extra tab
# bytes so the fragment — however much of it lands after the real record's
# embedded newline — presents as a complete, well-formed eight-field record
# in its own right, pane_ref and all. MEASURED: such a forgery is admitted
# here exactly like a genuine record, because nothing this function can
# check from inside one already-isolated line can distinguish "seven tabs
# because a real record has eight fields" from "seven tabs because an
# attacker counted." A shape check performed after the newline has already
# fragmented the stream can only ever be a local, stateless count with no
# way to consult where the bytes actually came from — that is a structural
# limit of checking here, not a bug in the check itself.
#
# Fixed at its actual source instead: scripts/list-agents.sh no longer asks
# tmux for #{pane_current_path} — the one field able to carry an embedded
# newline, since tmux itself rejects a control byte in a session name, a
# window name or a pane title, but a filesystem does not reject one in a
# directory name — as part of this function's shared, multi-pane bulk
# listing at all. Path is instead fetched one pane at a time, after this
# function has already run, captured whole into its own shell string
# (immune to line-oriented splitting) and sanitised with
# _tmuxai_sanitize_field (below) before it is ever woven into that pane's
# row. No field reaching this function through the production pipeline can
# carry a newline any more, so the padded-forgery attack above is no longer
# reachable there.
#
# This function's own shape check is left in place regardless, and is
# correct to keep: it is not, on its own, guarding the production pipeline
# against forgery any more — call it defence in depth for that path, cheap
# and harmless to retain — but it is still this function's own, independent
# validation of its documented contract, binding on any future caller that
# is not scripts/list-agents.sh and so cannot be assumed to have already
# sanitised its input the same way. Removing it would narrow this function's
# own contract for no benefit the current fix doesn't already provide
# upstream. Recommendation: keep it.
#
# CORRECTED CLAIM (code review, 2026-09-23): this paragraph used to name
# tests/cases/drop-invalid-rows.sh, tests/cases/filter-valid-rows-hostile-
# titles.sh and tests/cases/filter-valid-rows-empty-field-shift.sh as
# exercising the shape check directly. That was false: all three predate the
# shape check, and none of them constructs a row with the wrong tab count —
# they cover the field-level checks (empty pane_ref, unrecognised agent,
# dead pane, hostile title content, empty-field positional shifts), not this
# one. Confirmed by removing the shape check's own line and observing that
# the full suite still passed with none of those three failing. The shape
# check is now actually exercised, directly and with a proof it has teeth
# (its own header comment records the same removed-then-restored check), by
# tests/cases/filter-valid-rows-shape-check.sh.
filter_valid_rows() {
    local pane_ref dead agent session window pane title path
    local agent_name is_recognised
    local _tmuxai_raw_line _tmuxai_raw_line_no_tabs _tmuxai_tab_count

    while IFS= read -r _tmuxai_raw_line; do
        _tmuxai_raw_line_no_tabs="${_tmuxai_raw_line//$'\t'/}"
        _tmuxai_tab_count=$((${#_tmuxai_raw_line} - ${#_tmuxai_raw_line_no_tabs}))
        [ "$_tmuxai_tab_count" -eq 7 ] || continue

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

# strip_claude_tasklist — drops Claude Code's task-list block when it is the
# last thing drawn, so waiting_matched's 5-line window can see the dialog
# footer that block pushes upward.
#
# Reads pane content on standard input, writes it back out minus the block.
# The block is: a rule, blank line(s), a header "  N tasks (D done, ...)",
# rows "  <glyph> subject" (✔ done, ◼ in progress, ◻ pending; √ ■ □ on
# non-Unicode terminals), activity lines indented 4+ columns (mainly the
# in-progress task's), and an overflow line "   … +" followed by any of
# "N in progress", "N pending", "N completed", comma-joined. It is stripped only when
# the LAST header line is followed by nothing but task-shaped lines (blank,
# row, activity, overflow); any other line after it means the header is
# prose or the block is not last, and the content passes through unchanged.
# The rule and blank lines above the header stay: they are the real gap
# between a dialog and its task list, and dropping them would drag footer text
# quoted in earlier prose into the 5-line window. The window is deliberately
# not widened instead, for the same reason. Claude-only: no other agent draws this block.
#
# Glyphs are matched as literal alternations, never bracket expressions, so
# the result does not depend on the locale (a C locale matches bytewise).
strip_claude_tasklist() {
    awk '
        { line[NR] = $0 }
        /^  [0-9]+ tasks \([0-9]+ done, / { hdr = NR }
        END {
            keep = NR
            if (hdr) {
                for (i = hdr + 1; i <= NR; i++)
                    if (line[i] !~ /^ *$/ && line[i] !~ /^  (✔|◼|◻|√|■|□) / \
                        && line[i] !~ /^    +[^ ]/ \
                        && line[i] !~ /^ +… \+[0-9]+ (in progress|pending|completed)/)
                        hdr = 0
            }
            if (hdr) {
                keep = hdr - 1
            }
            for (i = 1; i <= keep; i++) print line[i]
        }'
}

# waiting_matched — T024/T046, data-model.md "Activity State", R9.
#
# Takes an agent name as its single argument. Reads that pane's already
# captured, already bounded content on standard input — never full
# scrollback; bounding what gets captured is the caller's job (T025), not
# this function's. Writes "1" to standard output when that agent's
# waiting_match signature from the _tmuxai_agents table above appears within
# the BOTTOM REGION of the content, "0" otherwise — including when the
# agent is not a key in the table at all, its signature is the empty
# string (the graceful, safe-direction degradation R9 describes), or the
# agent name itself is the empty string (T033 convergence, guarded
# explicitly below — see that guard's own comment for why the empty name
# needs a special-cased check while every other unrecognised name does
# not). Pure: a text search against its own arguments, no tmux call, no
# side effect.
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
# capturing pane content through command substitution (scripts/
# list-agents.sh's per-pane loop, the `content=$(tmux capture-pane -p -t
# "$pane_ref" ...)` assignment), which strips trailing newlines. tmux pads
# captured output to the pane's full height; without that stripping, the
# last five lines would be blank padding and a genuine footer just above the
# padding would never be found. Changing the capture to a plain read or
# another buffering method would silently reintroduce false negatives with
# all existing tests still passing.
waiting_matched() {
    local agent="$1"
    local tail_content pattern

    # Claude's task-list block can be drawn below a dialog; see the helper.
    if [ "$agent" = "claude" ]; then
        tail_content=$(strip_claude_tasklist | tail -n 5)
    else
        tail_content=$(tail -n 5)
    fi

    # T033 convergence (contracts/interfaces.md section 3's "not unchanged"
    # entry, Constitution Principle III). This function's own comment above
    # already promised it tolerates an agent name absent from
    # _tmuxai_agents — but that promise did not hold for the empty string
    # specifically: MEASURED directly, `${_tmuxai_agents[$agent]:-}` with
    # agent="" raises bash's own "bad array subscript" diagnostic, naming
    # this file and a line number, to standard error, even under `:-}`'s
    # default-value suppression — an empty string is never a valid
    # associative-array subscript at all, unlike a merely absent key, which
    # `:-}` does default safely. scripts/preview.sh's own preview command
    # has its standard error displayed inside fzf's preview window
    # (research.md, given premise), so that diagnostic was measured
    # reaching the user's screen — the raw shell trace Principle III
    # forbids. Guarded here, in the function itself, so the tolerance
    # promise holds for every caller, not only the one call site that
    # happened to add its own redundant guard first
    # (scripts/preview.sh, left in place — harmless, and that file is not
    # this task's to edit). No key in _tmuxai_agents is ever the empty
    # string (T009's table has none), so this cannot change the result for
    # any input that previously produced a value: only the empty-name case,
    # which previously produced a diagnostic instead of a value, is
    # affected.
    if [ -z "$agent" ]; then
        printf '0\n'
        return 0
    fi

    pattern="${_tmuxai_agents[$agent]:-}"

    if [ -n "$pattern" ] && printf '%s\n' "$tail_content" | grep -qF -- "$pattern"
    then
        printf '1\n'
    else
        printf '0\n'
    fi
}

# working_matched — the "working without screen churn" counterpart of
# waiting_matched.
#
# $1 is the agent name; the pane's captured content arrives on standard
# input. Writes exactly "1" when the content shows work in flight that the
# plain tick test cannot see, "0" otherwise (including an unrecognised or
# empty agent name). Pure, like waiting_matched.
#
# Only claude is recognised. A claude pane can sit idle at its prompt (screen
# unchanged for many ticks, so classify_state would say done) while
# background subagents are still running. Claude Code then draws a roster
# under the status line: a main row, then one "◯ <subagent> <activity>
# <elapsed> · ↓ <tokens>" row per subagent. The main row is the signal: a
# 2-column pointer slot ("  " or "❯ "), "●" (or "◯" while a subagent is being
# viewed), "main", and optionally right-aligned "↑ N more". Anchoring on the
# slot keeps an assistant reply bullet "● main" at column 0 from matching.
# The "← N agents" status-line footer is deliberately NOT used: in Claude
# Code 2.1.292 it counts OTHER background sessions waiting for input, not
# this pane's subagents. A plain idle prompt has no roster and stays done.
#
# Limits: finished subagents linger in the roster for ~30s, so working can
# trail completion briefly; and finished vs running is conveyed by colour
# only, which plain text cannot distinguish.
#
# Searched in the last 12 lines rather than waiting_matched's 5: the roster
# grows by a line per subagent below its main row, so 5 lines would lose the
# main row at five or more subagents. Like waiting_matched, this
# relies on the caller capturing through command substitution, which strips
# the trailing padding (see its LOAD-BEARING INVARIANT note).
working_matched() {
    local agent="$1"

    if [ "$agent" = "claude" ] && tail -n 12 \
        | grep -qE '^(  |❯ )(●|◯) main( +↑ [0-9]+ more)? *$'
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
# reordered into one fixed, repeatable sequence: by project, then branch,
# then window, then pane, so a project's panes stay adjacent and read top to
# bottom the way the panes are laid out whatever session they live in.
# Feeding the same set of rows in a different input order produces
# byte-identical output (tests/cases/stable-order.sh) — this function's
# whole job is to make input order irrelevant to output order.
#
# Project and branch are not input fields: they are derived from the path
# (field 8) by _tmuxai_project_branch_into, the same derivation render_display
# shows, looked up once per distinct path per run. They sort lexically, the
# only sensible reading of free text. window (field 5) carries tmux's
# "index:name" form (scripts/list-agents.sh), and pane (field 6) is a bare
# index — both sort NUMERICALLY on their leading integer, not lexically,
# because a double-digit index ("10") must still sort after single-digit
# indices ("2".."9") rather than before them the way a lexical "10" < "2"
# comparison would place it. LC_ALL=C keeps the sort's notion of "lexical"
# independent of whatever locale the caller's environment happens to set.
# The sort itself is the system `sort`, run over each row prefixed with its
# project and branch keys, which are cut off again afterwards.
order_rows() {
    local line rest i project branch path is_utf8=0
    local -A project_cache=() branch_cache=()

    _tmuxai_utf8_locale && is_utf8=1
    while IFS= read -r line || [ -n "$line" ]; do
        rest="$line"
        for i in 1 2 3 4 5 6 7; do
            case "$rest" in
                *$'\t'*) rest="${rest#*$'\t'}" ;;
                *) rest='' ;;
            esac
        done
        path="${rest%%$'\t'*}"
        if [ -z "${project_cache[p$path]+x}" ]; then
            _tmuxai_project_branch_into project branch "$path" "$is_utf8"
            project_cache[p$path]="$project"
            branch_cache[p$path]="$branch"
        fi
        printf '%s\t%s\t%s\n' "${project_cache[p$path]}" "${branch_cache[p$path]}" "$line"
    done | LC_ALL=C sort -t $'\t' -k1,1 -k2,2 -k7,7n -k8,8n | cut -f3-
}

# group_rows — REMOVED (UI defect fix, owner direction, 2026-09-23;
# specs/003-three-pane-layout/tasks.md T049). Used to insert a blank Spacer
# Row between Session Groups; its pane_ref field (`#spacer:<session>`) was
# non-empty, so the spacer passed filter_valid_rows and became a genuine,
# selectable row with no real pane behind it — the reported defect. Deleted
# rather than patched: with no spacer to insert, the function had no
# remaining purpose, and its removal also retires the unsanitised-spacer
# finding tracked in contracts/interfaces.md and tests/cases/
# group-rows-spacer-field-sanitized.sh, since there is no longer a row for
# that guard to protect. scripts/list-agents.sh no longer calls it.

# read_cache — T022 (tasks.md), extended T034
# (specs/002-popup-visual-redesign/tasks.md), contracts/interfaces.md
# section 6, extended by specs/002-popup-visual-redesign/contracts/
# interfaces.md section 3.
#
# Reads the cache file at path $1 and writes one tab-separated record per
# line to standard output: pane_ref, fingerprint, changed_at. A path that
# does not exist, a path that exists but is empty, and a line that does not
# parse into exactly those three non-empty tab-separated fields are none of
# them an error: this always returns success, the unreadable line is simply
# skipped, and any other well-formed lines in the same file still come
# through. A pane with no row in this output is exactly what a first
# sighting of that pane looks like to whatever consults it next (R8).
#
# T034: a line whose first field begins with "#" is metadata (the
# "#counts\t<n_working>\t<n_waiting>" line list-agents.sh now prepends,
# T035), never a pane record, and is skipped exactly like an already-
# tolerated unparseable line. This guard has to key specifically on the
# leading "#", not on field count or emptiness: the metadata line already
# has exactly three non-empty tab-separated fields, the same shape a
# well-formed pane record has, so without this guard it would be returned
# as a record with a bogus pane_ref of "#counts" instead of being skipped
# (specs/002-popup-visual-redesign/research.md R10). No realistic pane_ref
# could ever begin with "#" to begin with — tmux's own #{pane_id} format
# always begins with "%" — so this is additive and does not change 001's
# own cache contract for any real record.
read_cache() {
    local path="$1"
    local pane_ref fingerprint changed_at
    local _tmuxai_raw_line

    [ -f "$path" ] || return 0

    while IFS= read -r _tmuxai_raw_line; do
        IFS=$'\x1f' read -r pane_ref fingerprint changed_at \
            <<<"${_tmuxai_raw_line//$'\t'/$'\x1f'}"
        case "$pane_ref" in
            '#'*) continue ;;
        esac
        [ -n "$pane_ref" ] && [ -n "$fingerprint" ] && [ -n "$changed_at" ] \
            || continue
        printf '%s\t%s\t%s\n' "$pane_ref" "$fingerprint" "$changed_at"
    done <"$path"

    return 0
}

# write_cache — T022 (tasks.md), contracts/interfaces.md section 6; reuse
# extended by specs/003-three-pane-layout/tasks.md T018/T020 and
# contracts/interfaces.md section 5 (T034 convergence).
#
# Reads standard input and writes it verbatim to path $1, replacing the
# file's entire prior content. Never appends. Two distinct callers, two
# distinct record shapes, both correct and deliberate reuse of the same
# whole-file-replace primitive rather than two near-duplicate writers:
#   - scripts/list-agents.sh writes state.tsv with it every tick: zero or
#     more tab-separated pane_ref/fingerprint/changed_at triples, the
#     complete set of records for the current tick. A pane_ref present in a
#     prior write and absent from the current one is simply not in the file
#     afterwards; that, not an explicit prune step, is what keeps the file
#     from growing without bound (R8).
#   - scripts/preview.sh writes git-status.tsv with it, at most once per
#     selection change: exactly one line, path/branch/dirty (data-
#     model.md's "Memoized Git Lookup", contracts/interfaces.md section 5)
#     — a single-record memo of the last git lookup performed, not a
#     per-pane fingerprint set, and always a full-file replacement of that
#     one line rather than an appended history.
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
#
# ROBUSTNESS FIX (code review, 2026-09-23): this used to truncate $path in
# place (`cat >"$path"`, the shell opening $path with O_TRUNC before `cat`
# ever writes a byte to it) and then stream standard input into the now-empty
# file — not atomic, so a concurrent reader of $path could observe it between
# those two moments: truncated to zero bytes, or holding only as much of this
# tick's content as had been flushed so far. This was already a live race on
# state.tsv before this feature (scripts/list-agents.sh rewrites it once a
# second on its own timer), but this feature newly adds a second, independent
# once-a-second timer reading the very same file — scripts/preview.sh's own
# every(1)-driven reload now calls read_cache on state.tsv every tick it
# runs, on fzf's own timer, not list-agents.sh's — so the writer and this new
# reader are phase-correlated at the same one-second period rather than
# reading at some arbitrary, rarely-colliding offset. MEASURED under stress
# (writer and reader loops both firing once a second, sustained): a small but
# non-zero fraction of reads landed inside the truncate/write window and
# returned partial or entirely empty content, which read_cache's own tolerant
# parsing (above) does not treat as an error — it simply returns fewer or no
# records for that one read, which the caller (scripts/preview.sh) renders as
# a momentarily wrong activity state and duration for a pane that is, in
# reality, unchanged. That is wrong output shown with no signal anything is
# wrong, which is worse than an absent value the tolerant-input convention
# already handles safely elsewhere in this file.
#
# Fixed by writing standard input to a temporary file in the SAME directory
# as $path, then renaming that temporary file onto $path: `mv` between two
# paths on the same filesystem is POSIX `rename()`, which never exposes a
# partially-written destination — a reader opening $path at any moment either
# gets the complete previous version or the complete new one, never a state in
# between. The temporary file must live in the same directory (not, say,
# under a generic /tmp) specifically so this rename stays a same-filesystem
# rename rather than a cross-filesystem copy, which is not atomic. The
# function's own interface is unchanged: still reads all of standard input,
# still replaces $path's entire prior content, still reports the same one
# readable line and non-zero status on failure — now covering a failed
# write to the temporary file OR a failed rename, either of which leaves
# $path untouched rather than the half-written file this used to risk. The
# temporary file is removed on a failed write so no stray file accumulates
# in the cache directory.
write_cache() {
    local path="$1"
    local tmp_path

    tmp_path="${path}.tmp.$$"

    if ! cat 2>/dev/null >"$tmp_path"; then
        rm -f "$tmp_path" 2>/dev/null
        printf 'tmuxai: could not write the cache file\n' >&2
        return 1
    fi

    if ! mv -f "$tmp_path" "$path" 2>/dev/null; then
        rm -f "$tmp_path" 2>/dev/null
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

# strip_sgr — pure text transform, no tmux call and no side effect, like
# every other function in this file.
#
# Takes one string as its argument and writes it to standard output with
# every complete `ESC [ <params> <letter>` sequence removed (`ESC` 0x1b,
# `[`, zero or more digits/semicolons, one letter) — the same shape
# render_display's own header comment already calls "SGR sequences" when
# describing this exact removal one call site over. An incomplete or
# truncated sequence, or a lone ESC with no following `[`, is left alone:
# this is a plain, non-greedy pattern match, not an escape-sequence parser,
# matching the same "plain byte-class stripping is enough" reasoning
# _tmuxai_sanitize_field (above) already documents for its own, narrower
# C0/C1 removal.
#
# MOVED HERE (code review, 2026-09-23) from scripts/preview.sh, where this
# exact `sed` transform used to live inline as the one mechanism that makes
# waiting_matched's plain-text signature search agree with the lister's own
# plain (never `-e`) pane capture, once an agent styles its waiting marker
# with colour (scripts/preview.sh's own "DEFECT FIX (code review,
# 2026-09-23)" comment, still in place there, describes the disagreement
# this fixes). That made it the entire mechanism behind that fix while
# living as an inline transform inside a script tests/run.sh never sources
# or exercises (tests/run.sh only sources and tests scripts/lib.sh) — a
# regression there would have been caught by nothing. This file is where
# pure transforms belong (this file's own contract, top of file: "text in
# through standard input or arguments, text out"), so the transform itself
# moves here as this one named, directly-tested function
# (tests/cases/strip-sgr.sh); scripts/preview.sh now calls it exactly where
# its own inline `sed` used to run, with no change to what is being
# computed, only to where it is defined and proven.
strip_sgr() {
    local value="$1"

    printf '%s' "$value" | sed $'s/\x1b\\[[0-9;]*[a-zA-Z]//g'
}

# pane_fingerprint: stdin -> cksum's first field of the content with trailing
# newlines stripped (the command substitution drops them, so a capture with or
# without them fingerprints the same). A leading "● " on a line is read as two
# spaces: Claude blinks that marker on an in-progress line while a dialog is
# pending, and the blink must not change the fingerprint. Nothing else is
# normalised. The lister (list-agents.sh, field 3 and the cache) and
# actions.sh approve both call this function; a pin written elsewhere must
# normalise the same way to compare equal.
pane_fingerprint() {
    local content
    content=$(cat)
    printf '%s' "$content" | LC_ALL=C sed '/…$/s/^● /  /' | cksum | cut -d' ' -f1
}

# claude_pending_flag NOW PENDING PIN FP: prints 1 when a Claude pane should
# count as pending (waiting on the user), else 0. PENDING is the epoch the
# hook recorded; it counts for a 2s draw grace (0 <= NOW-PENDING <= 2), or
# beyond that while PIN is exactly "PENDING:FP" (the screen fingerprint FP,
# non-empty digits, still matches the one pinned at that epoch). A future
# PENDING is always 0. Inputs are validated digit-only with a 12-digit cap
# before any arithmetic: bash evaluates strings in $(( )) and an untrusted
# one could run code through an array subscript, or overflow.
claude_pending_flag() {
    local now="$1" pending="$2" pin="$3" fp="$4" age
    if ! [[ "$now" =~ ^[0-9]{1,12}$ && "$pending" =~ ^[0-9]{1,12}$ ]]; then
        printf '0\n'
        return 0
    fi
    age=$((10#$now - 10#$pending))
    if [ "$age" -lt 0 ]; then
        printf '0\n'
    elif [ "$age" -le 2 ]; then
        printf '1\n'
    elif [[ "$fp" =~ ^[0-9]+$ && "$pin" = "$pending:$fp" ]]; then
        printf '1\n'
    else
        printf '0\n'
    fi
}

# claude_bg_flag NOW BG: prints 1 when the hook's background-work epoch BG is
# at most 300s old (0 <= NOW-BG <= 300), else 0. Digit-only, 12-digit-capped
# validation before arithmetic, as in claude_pending_flag.
claude_bg_flag() {
    local now="$1" bg="$2" age
    if ! [[ "$now" =~ ^[0-9]{1,12}$ && "$bg" =~ ^[0-9]{1,12}$ ]]; then
        printf '0\n'
        return 0
    fi
    age=$((10#$now - 10#$bg))
    if [ "$age" -ge 0 ] && [ "$age" -le 300 ]; then
        printf '1\n'
    else
        printf '0\n'
    fi
}

# classify_state — T023 (tasks.md), data-model.md "Activity State", R9.
#
# Writes exactly one of the three literal words working, waiting or done to
# standard output. $1 is "1" when the pane's tail content matched this
# agent's waiting signature and anything else otherwise. $2 is a
# non-negative integer count of refresh ticks since the pane's fingerprint
# last changed; 0 means it changed on the current tick. $3 is optional
# (default 0): "1" when working_matched found work in flight on an otherwise
# static screen.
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
    local working_matched="${3:-0}"

    if [ "$waiting_matched" = "1" ]; then
        printf 'waiting\n'
        return 0
    fi

    if [ "$working_matched" = "1" ]; then
        printf 'working\n'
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

# cell_width — T003 (tasks.md), contracts/interfaces.md section 3,
# research.md R5.
#
# Writes STR's character count to standard output: a thin, named wrapper
# around ${#STR}. Named deliberately so every alignment and elision
# calculation this feature adds goes through one place, and so this
# function's one documented limitation lives in one place too, rather than
# being re-derived at every call site: it counts CHARACTERS, not the
# terminal CELLS those characters occupy on screen. Under a UTF-8 locale
# this already fixes the realistic case a byte count would get wrong — an
# accented or non-Latin character is one character but several bytes — but
# it still undercounts a double-width character (CJK, emoji), which draws
# in two terminal cells while still reporting as one character. Fixing that
# would need a text-measurement dependency, and Principle III forbids
# adding one for it: this is a deliberate, accepted approximation, not an
# oversight (research.md R5's "Notes for the owner").
cell_width() {
    local value="$1"

    printf '%s\n' "${#value}"
}

# _tmuxai_utf8_locale — shared helper, no direct task ID of its own: the one
# place the "does the active locale report a UTF-8 charmap" check (R6) is
# made, reused by status_render's glyph selection below and by
# elide_middle/elide_end's ellipsis selection (research.md R9: "the same
# fallback mechanism, applied to one more glyph"). Success (0) under UTF-8,
# failure otherwise — a plain boolean-style helper, not a text transform, so
# it is used in an `if` rather than have callers parse its output.
_tmuxai_utf8_locale() {
    [ "$(locale charmap 2>/dev/null)" = 'UTF-8' ]
}

# elide_middle — T020 (tasks.md), contracts/interfaces.md section 3,
# FR-012.
#
# Writes STR to standard output unchanged when cell_width STR is at most
# MAXLEN. Otherwise writes a shortened form that keeps STR's leading portion
# and its final path segment (the text after its last '/'), joined by a
# single ellipsis character, fitted to MAXLEN — a working directory carries
# identifying information at both ends (the root names which tree it lives
# under, the final segment names which project), so the middle is the
# expendable part. When the final segment alone, plus the ellipsis, still
# cannot fit within MAXLEN, the final segment itself is shortened from its
# own start — its tail kept, never its head, since a directory's basename is
# what a user actually recognises — rather than dropped entirely, so
# something within MAXLEN is always produced, never an error and never an
# overflow.
#
# Uses cell_width (T003) for every length calculation, and the same
# UTF-8/ASCII ellipsis convention status_render already established
# (_tmuxai_utf8_locale, above): a single "…" under a UTF-8 locale, three
# literal dots otherwise.
elide_middle() {
    local str="$1" maxlen="$2"
    local width ellipsis ellipsis_width final root final_width budget keep

    width=$(cell_width "$str")
    if [ "$width" -le "$maxlen" ]; then
        printf '%s' "$str"
        return 0
    fi

    if _tmuxai_utf8_locale; then
        ellipsis='…'
    else
        ellipsis='...'
    fi
    ellipsis_width=$(cell_width "$ellipsis")

    case "$str" in
        */*)
            final="${str##*/}"
            root="${str%/*}/"
            ;;
        *)
            final="$str"
            root=''
            ;;
    esac
    final_width=$(cell_width "$final")

    if [ $((final_width + ellipsis_width)) -gt "$maxlen" ]; then
        # Even the final segment plus one ellipsis does not fit: keep the
        # final segment's own tail, cut from its start, never dropped.
        keep="$maxlen"
        if [ "$keep" -le 0 ]; then
            printf ''
            return 0
        fi
        if [ "$keep" -ge "$final_width" ]; then
            printf '%s' "$final"
        else
            printf '%s' "${final: -$keep}"
        fi
        return 0
    fi

    budget=$((maxlen - ellipsis_width - final_width))
    if [ "$budget" -lt 0 ]; then
        budget=0
    fi
    printf '%s%s%s' "${root:0:budget}" "$ellipsis" "$final"
}

# elide_end — T021 (tasks.md), contracts/interfaces.md section 3, FR-013.
#
# Writes STR unchanged when it already fits MAXLEN (cell_width STR is at
# most MAXLEN). Otherwise writes STR's leading MAXLEN-minus-ellipsis
# characters followed by a single ellipsis character — a title's
# identifying words are almost always at its beginning, unlike a path,
# which is why this keeps the start rather than reaching for elide_middle's
# root-plus-leaf strategy. Uses cell_width (T003) and the same UTF-8/ASCII
# ellipsis convention as elide_middle.
elide_end() {
    local str="$1" maxlen="$2"
    local width ellipsis ellipsis_width keep

    width=$(cell_width "$str")
    if [ "$width" -le "$maxlen" ]; then
        printf '%s' "$str"
        return 0
    fi

    if _tmuxai_utf8_locale; then
        ellipsis='…'
    else
        ellipsis='...'
    fi
    ellipsis_width=$(cell_width "$ellipsis")

    keep=$((maxlen - ellipsis_width))
    if [ "$keep" -lt 0 ]; then
        keep=0
    fi

    printf '%s%s' "${str:0:keep}" "$ellipsis"
}

# Status Role table — T009 (tasks.md), data-model.md "Status Role", FR-009.
#
# Exactly the three rows data-model.md's table defines, no fourth,
# satisfying FR-009's "small, fixed set of named visual roles decided once"
# — the single place every Activity State's glyph (both its UTF-8 and
# ASCII-fallback forms) and its SGR colour/attribute code are decided, ever
# consulted, never re-decided at a call site. Every value of Activity State
# (classify_state above: working, waiting, done) has exactly one entry in
# each table below; a state value none of these three recognise is a defect
# in the classifier, not something status_render degrades around.
#
# _tmuxai_status_sgr holds the raw SGR parameter(s) status_render wraps
# each glyph in: "36"/"33" are the standard (non-bright) ANSI foreground
# codes for cyan/yellow — deliberately not red (31/91) or green (32/92) for
# either role, per FR-002 — and "2" is the `dim`/faint intensity attribute,
# not a colour at all, which is why `done` needs no colour code of its own
# (table: "none (terminal default)") and is trivially palette-relative by
# construction.
declare -A _tmuxai_status_glyph_utf8=(
    [working]='▶'
    [waiting]='◆'
    [done]='○'
)
declare -A _tmuxai_status_glyph_ascii=(
    [working]='>'
    [waiting]='?'
    [done]='.'
)
declare -A _tmuxai_status_sgr=(
    [working]='36'
    [waiting]='33'
    [done]='2'
)

# _tmuxai_status_glyph_plain — private helper shared by status_render below
# and render_display further down. Writes STATE's bare glyph — no SGR
# colour code, no reset, just the character itself — chosen from the same
# UTF-8/ASCII Status Role table status_render uses, via the same `locale
# charmap` check (R6). Factored out so render_display can measure and fit
# the row's PLAIN text (this function's output) without ever having to
# reason about escape bytes, while status_render still produces the one
# ANSI-wrapped rendering both this file's callers and its own tests expect.
_tmuxai_status_glyph_plain() {
    local state="$1"

    # T038 convergence (tasks.md, Constitution Principle III): guarded here,
    # in the lookup function itself, rather than only at whichever call site
    # happens to be indexing with STATE. MEASURED: `${_tmuxai_status_glyph_utf8[$state]:-}`
    # with state="" still raises bash's own "bad array subscript" diagnostic
    # to standard error, naming this file and a line number, even though the
    # `:-}` default-value suppression makes it substitute the empty string
    # afterwards — an empty string is never a valid associative-array
    # subscript at all, the same fact T033 already established for
    # waiting_matched's own table lookup, fixed there the identical way at
    # the owner's explicit direction. A preview command's standard error is
    # displayed inside the popup (research.md), so that diagnostic would
    # reach the user's screen, which Principle III forbids. LATENT TRAP, not
    # a live fault: classify_state never returns an empty state value for
    # any input it is given today, so nothing in the current pipeline can
    # reach this branch — recorded honestly per T038's own instruction, not
    # overstated as an active bug.
    if [ -z "$state" ]; then
        printf ''
        return 0
    fi

    if _tmuxai_utf8_locale; then
        printf '%s' "${_tmuxai_status_glyph_utf8[$state]:-}"
    else
        printf '%s' "${_tmuxai_status_glyph_ascii[$state]:-}"
    fi
}

# _tmuxai_status_sgr_for — private helper, the guarded accessor for
# _tmuxai_status_sgr (the Status Role table above), mirroring
# _tmuxai_status_glyph_plain's own guard one call site above for the
# identical reason (T038 convergence): MEASURED,
# `${_tmuxai_status_sgr[$state]:-}` with state="" still raises bash's own
# "bad array subscript" diagnostic, naming this file and a line number, to
# standard error, even under `:-}`'s default-value suppression — an empty
# string is never a valid associative-array subscript at all. A preview
# command's standard error is displayed inside the popup (research.md), so
# that diagnostic would reach the user's screen, which Principle III
# forbids.
#
# SECURITY FIX (code review, 2026-09-23): render_info's own line-1 assembly
# indexed `_tmuxai_status_sgr[$state]` directly, with no guard, a fourth
# call site independently reintroducing the exact trap status_render and
# this file's other STATE-keyed lookups were already guarded against.
# UNREACHABLE today, for the same reason T038 already records for the other
# two guarded lookups — classify_state never returns an empty state value —
# but the same LATENT TRAP, not overstated as an active bug. Every lookup
# of this table by a variable key (as opposed to a fixed literal key like
# `[waiting]` or `[done]`, which can never be empty) now goes through this
# one accessor rather than reintroducing the guard ad hoc at a future call
# site; status_render (below) and render_info (further below) both call
# this rather than indexing the table directly.
#
# Writes STATE's SGR code (possibly empty, for a STATE the table does not
# recognise) for a non-empty STATE, the empty string for an empty STATE.
_tmuxai_status_sgr_for() {
    local state="$1"

    if [ -z "$state" ]; then
        printf ''
        return 0
    fi

    printf '%s' "${_tmuxai_status_sgr[$state]:-}"
}

# status_render — T010 (tasks.md), data-model.md "Status Role",
# contracts/interfaces.md section 3.
#
# Takes an Activity State as its single argument. Writes that state's
# glyph, from the Status Role table above, to standard output, wrapped in
# its SGR colour/attribute code and always terminated by an SGR reset
# (\e[0m) so colour or attribute state never bleeds into whatever is
# written after it (contracts/interfaces.md section 3).
#
# Reads two pieces of environment state beyond its own argument — an
# intentional, documented exception to "text in through standard input or
# arguments" (001's own lib.sh contract), kept testable because both are
# ordinary shell state a test case can set before sourcing lib.sh, with no
# tmux or fzf involved either way (research.md R11):
#   - the active locale's charmap (R6): when `locale charmap` does not
#     report exactly "UTF-8" — LC_ALL=C is the case this feature's own test
#     exercises — the ASCII fallback glyph is written instead of the UTF-8
#     one, satisfying FR-010's documented plain-symbol fallback. Checked
#     independently of NO_COLOR below, never combined into one condition.
#   - NO_COLOR: when set to any value, per the NO_COLOR convention, no SGR
#     code is written at all, only the glyph — satisfying FR-004's "usable
#     with colour off." Checked independently of the locale check above.
status_render() {
    local state="$1"
    local glyph sgr

    glyph=$(_tmuxai_status_glyph_plain "$state")

    if [ -n "${NO_COLOR:-}" ]; then
        printf '%s' "$glyph"
        return 0
    fi

    # T038 convergence: routed through the guarded accessor
    # (_tmuxai_status_sgr_for, above) rather than indexing
    # _tmuxai_status_sgr directly — see that function's own comment for why
    # an empty STATE needs the guard (latent trap, not a live fault:
    # classify_state never returns "").
    sgr=$(_tmuxai_status_sgr_for "$state")
    if [ -n "$sgr" ]; then
        printf '\033[%sm%s\033[0m' "$sgr" "$glyph"
    else
        printf '%s\033[0m' "$glyph"
    fi
}

# Built-in fallback width for render_display below (contracts/interfaces.md
# section 1's tolerant-input rule) — not a user-facing configuration option
# (Principle I), just the value render_display falls back to when it is
# called with no usable width.
_tmuxai_render_display_default_width=80

# _tmuxai_fit_width — private helper for render_display below. Pads STR
# with trailing spaces up to WIDTH cells, or hard-truncates it to WIDTH
# cells when it is already longer, using cell_width (T003) for the
# measurement per FR-011. This is render_display's own "plainest baseline
# form" fitting rule (T005): no elision, no column dropping — Story 3
# (T022) is what replaces a hard truncation with something that keeps a
# field's identifying part instead of cutting it off blindly.
_tmuxai_fit_width() {
    local str="$1" width="$2"
    local len

    len=$(cell_width "$str")
    if [ "$len" -gt "$width" ]; then
        printf '%s' "${str:0:width}"
    else
        printf '%s%*s' "$str" "$((width - len))" ''
    fi
}

# _tmuxai_project_branch_into PROJECT_OUT BRANCH_OUT PATH IS_UTF8 — sets
# PROJECT_OUT to the sanitised name of the git repository root containing PATH,
# else PATH's own last component, and BRANCH_OUT to the sanitised current
# branch (a 7-character commit hash on a detached HEAD); either is empty when
# there is nothing to show (BRANCH_OUT is empty outside git and on an unborn
# branch). PATH must be absolute (else both empty: git -C would resolve it
# against the caller's cwd). Quiet on failure: an unreadable or
# ownership-refused repository falls back to the directory's own name. One git
# invocation yields the root, the HEAD commit and the abbreviated ref; it runs
# hardened like preview.sh's _tmuxai_git_filter_scope_root (no fsmonitor, no
# hooks) with inherited GIT_DIR/GIT_WORK_TREE/GIT_COMMON_DIR removed in the
# substitution's subshell (no extra fork). The root name and the branch can
# contain control bytes (symlink target, repository config, ref names), so
# both are sanitised. git runs under timeout (0.5 s, SIGKILL 0.1 s later): a
# FIFO planted as .git/HEAD or .git/config blocks git forever, and the lister
# runs before fzf and on every 1 s reload. No separate -d test either, which
# could hang on a dead mount: git -C on a missing dir fails and falls back the
# same way. git's stdin is /dev/null: the caller's stdin is the stream of
# remaining rows, which a hostile include.path=/dev/stdin would swallow.
# Without timeout(1) the lookup is skipped (own-name fallback, never
# a hang). git exits non-zero on an unborn branch yet still prints the root, so
# its status is ignored and the three output lines are validated instead.
_tmuxai_project_branch_into() {
    local -n _tmuxai_pb_proj="$1" _tmuxai_pb_branch="$2"
    local _tmuxai_pb_dir="$3" _tmuxai_pb_out _tmuxai_pb_b=''
    local _tmuxai_pb_root='' _tmuxai_pb_sha='' _tmuxai_pb_ref=''
    _tmuxai_pb_proj=''
    _tmuxai_pb_branch=''
    case "$_tmuxai_pb_dir" in /*) ;; *) return 0 ;; esac
    while [ "${#_tmuxai_pb_dir}" -gt 1 ] && [ "${_tmuxai_pb_dir%/}" != "$_tmuxai_pb_dir" ]; do
        _tmuxai_pb_dir="${_tmuxai_pb_dir%/}"
    done
    if command -v timeout >/dev/null 2>&1; then
        _tmuxai_pb_out=$(unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
            timeout -k 0.1 0.5 git -c core.fsmonitor= -c core.hooksPath=/dev/null \
                -C "$_tmuxai_pb_dir" rev-parse --show-toplevel HEAD --abbrev-ref HEAD 2>/dev/null </dev/null) || true
        { IFS= read -r _tmuxai_pb_root; IFS= read -r _tmuxai_pb_sha; IFS= read -r _tmuxai_pb_ref; } \
            <<<"$_tmuxai_pb_out"
    fi
    if [ -n "$_tmuxai_pb_root" ]; then
        case "$_tmuxai_pb_sha" in
            *[!0-9a-f]* | '') ;;
            *)
                _tmuxai_pb_b="$_tmuxai_pb_ref"
                [ "$_tmuxai_pb_ref" != HEAD ] || _tmuxai_pb_b="${_tmuxai_pb_sha:0:7}"
                ;;
        esac
    else
        _tmuxai_pb_root="$_tmuxai_pb_dir"
    fi
    _tmuxai_sanitize_field_into _tmuxai_pb_proj "${_tmuxai_pb_root##*/}" "$4"
    _tmuxai_sanitize_field_into _tmuxai_pb_branch "$_tmuxai_pb_b" "$4"
}

# render_display — T010 (tasks.md), contracts/interfaces.md section 3,
# research.md R6.
#
# WIDTH ($1) is the target cell budget for the row this function writes,
# tolerant per contracts/interfaces.md section 1: absent, zero, negative or
# non-numeric all fall back to a built-in default rather than erroring,
# since both the pre-fzf seed call and every subsequent every(1) reload
# call this with different, not-always-reliable sourcing of the real
# number (research.md R4).
#
# Reads eight-field rows on standard input, the same shape render_row and
# order_rows already produce: pane_ref, state, agent, session, window,
# pane, title, path. Writes exactly two tab-separated fields per line:
# pane_ref (column 1, passed through byte-identical under every input —
# every later story's cursor tracking, preview binding and jump depend on
# this field surviving untouched) and display (column 2, the single string
# fzf shows).
#
# FR-003 narrows this function's own contract (research.md R6, superseding
# 002's Column Priority Order entity outright): a list row's display is now
# the status glyph, the project name (git root, else the folder's own name,
# from the working directory) and, in whatever room is left, the git branch
# dimmed (_tmuxai_project_branch_into, above) — never the title, the session,
# the pane index or the window name, which are not read for display at all
# any more, so the four-candidate column-priority assembly 002 built here, and the
# reserved-budget split it once made between title and path, are both gone.
# What replaces it (FR-004/FR-005): the glyph is reserved first, exactly
# cell_width(glyph) + 1 cells for the glyph itself plus one separating
# space, and the project name is fitted into whatever remains with
# elide_end, down to and including nothing, so the glyph is never dropped
# regardless of how narrow WIDTH becomes. The branch has no priority: it gets
# only what is left after the project and a separating space, elided at its
# end, or dropped when that is too little.
#
# Fitting to WIDTH happens on PLAIN text, before any styling is applied,
# never on the ANSI-wrapped string: the glyph's bare form
# (_tmuxai_status_glyph_plain, no escape bytes at all) and the elided
# project name are assembled as plain text, padded or hard-truncated to
# WIDTH with _tmuxai_fit_width as a final safety net, and only then is the
# glyph's own SGR wrapping (status_render) spliced back onto the front of
# the already-fitted text — it always lands intact at the front because the
# glyph occupies exactly the plain string's first cell_width(glyph)
# characters and WIDTH is never smaller than that. This ordering is what
# makes the row's ANSI escapes unreachable to both cell_width (still
# deliberately not ANSI-aware, research.md R5, unchanged) and
# _tmuxai_fit_width's truncation: nothing ever measures or slices a string
# containing an escape sequence, so none can be counted against the row's
# visible-width budget, cut in half, or have its trailing reset dropped —
# the defect a previous version of this function had, measuring and
# truncating the fully assembled, already coloured string. Keep this
# ordering when touching this function again: styling earlier, or stripping
# escapes back out to measure/truncate, reintroduces exactly that defect.
#
# The project and branch names are free text originating outside this
# plugin's control (a directory name, a git ref), exactly like render_info's
# own free-text fields one call site over (_tmuxai_sanitize_field, above) —
# sanitised as soon as they are derived (_tmuxai_project_branch_into), before
# elide_end/_tmuxai_fit_width ever see them. The input row itself is
# reconstructed across as many physical lines as it takes before that
# extraction happens (see the inline comment at the top of this function's
# body for the measured detail; tests/cases/render-display-hostile-fields.sh,
# T035/T036 convergence) — WHEN render_display is handed a row directly,
# immediately after render_row, that reconstruction is enough on its own to
# stop an embedded newline from fabricating a second, attacker-controlled
# row. That direct-feed shape is exactly how this function's own tests
# exercise it. The path is already sanitised upstream (list-agents.sh) and is
# only passed to git; the names derived from it are sanitised here.
#
# CURRENT STATE (code review, 2026-09-23; collapsed from two superseded
# passes that each got this wrong in a different way — the git history of
# this comment has the detail, not repeated here): that reconstruction-based
# guarantee does NOT extend to the real pipeline, and not because of the
# reason once given for that either. The actual guard against a newline
# forging a fabricated row lives upstream, in scripts/list-agents.sh: it no
# longer includes #{pane_current_path} — the only field able to carry an
# embedded newline — in its one bulk, multi-pane tmux listing at all; each
# pane's path is fetched and sanitised individually, before that pane's row
# is ever assembled, so no hostile newline reaches filter_valid_rows, this
# function, or anything between them in the real pipeline any more.
# filter_valid_rows's own tab-count shape check (above) is defence in depth
# only, not what makes this safe — a forged fragment can be padded with
# extra tab bytes to present as a well-formed record regardless. This
# function's own reconstruction loop (below) is consequently relevant only
# to its own direct-feed tests (tests/cases/render-display-hostile-
# fields.sh), which call render_display directly and so bypass
# filter_valid_rows entirely — not to any guarantee about the production
# pipeline, which is upstream's job.
render_display() {
    local width="${1:-}"
    local pane_ref state agent session window pane title path
    local _tmuxai_raw_line _tmuxai_row_buf _tmuxai_row_buf_no_tabs
    local _tmuxai_tab_count glyph_plain glyph_styled glen display
    local reserved remaining project_elided plain
    local project branch branch_room branch_elided branch_pad ellipsis ew is_utf8=0
    local -A project_cache=() branch_cache=()

    if _tmuxai_utf8_locale; then
        is_utf8=1
        ellipsis='…'
        ew=1
    else
        ellipsis='...'
        ew=3
    fi

    case "$width" in
        '' | *[!0-9]*) width="$_tmuxai_render_display_default_width" ;;
    esac
    if [ "$width" -le 0 ]; then
        width="$_tmuxai_render_display_default_width"
    fi

    # tests/cases/render-display-hostile-fields.sh (security-audit finding,
    # T035/T036 convergence applied one call site over): `read -r`, the
    # outer loop's own line reader, delimits on a literal newline
    # UNCONDITIONALLY — that is not something any IFS setting or
    # `_tmuxai_sanitize_field` call downstream can change, since the split
    # already happened before this function's own code runs at all.
    # MEASURED: a session name carrying one embedded literal newline makes
    # `read -r` stop mid-row, so the text after it is read as a second,
    # unrelated "raw line" on the very next loop iteration — and because its
    # own first field is non-empty, it passes the `[ -n "$pane_ref" ]` check
    # below and renders as a wholly fabricated row, attacker-chosen text
    # sitting in output column 1 where a real pane_ref belongs.
    #
    # Fixed here by RECONSTRUCTING the row across as many physical lines as
    # it takes, rather than trusting one `read -r` call to have captured one
    # whole row: every row this function's callers ever produce
    # (render_row, above) is built with
    # `printf '%s\t...\t%s\n'` over exactly eight values, so a genuine row
    # always carries exactly seven literal tab bytes, however many of its
    # fields are empty. Physical lines are appended to a buffer, rejoined
    # with the newline `read -r` consumed (restoring exactly what the input
    # stream actually contained), until the buffer's own tab count reaches
    # seven — the same invariant `_tmuxai_split_tab_line`'s own comment
    # (above) already leans on elsewhere in this file, just counted instead
    # of split on. A row that never reaches seven tabs before standard input
    # ends is silently dropped, the same "drop rather than guess" rule
    # `[ -n "$pane_ref" ]` below already applies to an empty pane_ref.
    #
    # CURRENT STATE (code review, 2026-09-23; collapsed from two superseded
    # passes that each got the "why is this loop kept" reasoning wrong in a
    # different way — the git history of this comment has the detail, not
    # repeated here): this reconstruction is not load-bearing for the
    # production pipeline. The actual guard against a newline forging a
    # fabricated row lives upstream, in scripts/list-agents.sh: it no longer
    # includes #{pane_current_path} — the only field able to carry an
    # embedded newline — in its one bulk, multi-pane tmux listing at all;
    # each pane's path is fetched and sanitised (_tmuxai_sanitize_field)
    # individually, before that pane's row is ever assembled, so no hostile
    # newline reaches filter_valid_rows, this loop, or anything between them
    # in the real pipeline any more. filter_valid_rows's own tab-count shape
    # check (above) is defence in depth only, not a reliable backstop on its
    # own — a forged fragment can be padded with extra tab bytes to present
    # as a well-formed record regardless. This loop's reconstruction is
    # consequently relevant only to this function's own direct-feed tests
    # (tests/cases/render-display-hostile-fields.sh), which call
    # render_display directly and so bypass filter_valid_rows entirely; kept
    # in place for that reason, and because it remains this function's own
    # independent guarantee for any future direct caller, not only
    # scripts/list-agents.sh. Recommendation: keep it.
    #
    # This does not, on its own, make a reconstructed free-text field safe:
    # the embedded newline is still there, inside the reconstructed row's
    # own text, and still cannot be preserved as data by any `read`-based
    # split. That is what the field-level defence below has to cover for the
    # escape-sequence half of this defect — the path-derived project and
    # branch names are sanitised (_tmuxai_sanitize_field_into) before being
    # measured or shortened, mirroring what render_info does for its own
    # free-text fields. Reuses the file's existing sanitising helper; no
    # second stripping mechanism is added.
    _tmuxai_row_buf=''
    while IFS= read -r _tmuxai_raw_line || [ -n "$_tmuxai_raw_line" ]; do
        if [ -z "$_tmuxai_row_buf" ]; then
            _tmuxai_row_buf="$_tmuxai_raw_line"
        else
            _tmuxai_row_buf="$_tmuxai_row_buf"$'\n'"$_tmuxai_raw_line"
        fi

        _tmuxai_row_buf_no_tabs="${_tmuxai_row_buf//$'\t'/}"
        _tmuxai_tab_count=$((${#_tmuxai_row_buf} - ${#_tmuxai_row_buf_no_tabs}))
        if [ "$_tmuxai_tab_count" -lt 7 ]; then
            continue
        fi
        _tmuxai_raw_line="$_tmuxai_row_buf"
        _tmuxai_row_buf=''

        IFS=$'\x1f' read -r pane_ref state agent session window pane title \
            path <<<"${_tmuxai_raw_line//$'\t'/$'\x1f'}"
        [ -n "$pane_ref" ] || continue

        glyph_plain=$(_tmuxai_status_glyph_plain "$state")

        # Reserve the glyph and one separating space first; the project
        # name gets whatever budget remains, elided down to nothing.
        reserved=$(($(cell_width "$glyph_plain") + 1))
        remaining=$((width - reserved))
        if [ "$remaining" -lt 0 ]; then
            remaining=0
        fi

        project=''
        branch=''
        if [ -n "$path" ]; then
            if [ -z "${project_cache[$path]+x}" ]; then
                _tmuxai_project_branch_into project branch "$path" "$is_utf8"
                project_cache[$path]="$project"
                branch_cache[$path]="$branch"
            fi
            project="${project_cache[$path]}"
            branch="${branch_cache[$path]}"
        fi
        project_elided=$(elide_end "$project" "$remaining")

        plain=$(printf '%s %s' "$glyph_plain" "$project_elided")
        display=$(_tmuxai_fit_width "$plain" "$width")

        glyph_styled=$(status_render "$state")
        glen=$(cell_width "$glyph_plain")

        # Branch, fitted on plain text before styling: it only gets the room
        # left after the project and a separating space, and is shown only
        # with room for the locale's ellipsis plus one character, so the row
        # can never exceed WIDTH. Otherwise the row is the project-only row.
        branch_room=$((remaining - ${#project_elided} - 1))
        if [ -n "$branch" ] && [ "$branch_room" -ge $((ew + 1)) ]; then
            branch_elided=$(elide_end "$branch" "$branch_room")
            branch_pad=$((branch_room - ${#branch_elided}))
            if [ -z "${NO_COLOR:-}" ]; then
                branch_elided=$'\033['"${_tmuxai_status_sgr[done]}m${branch_elided}"$'\033[0m'
            fi
            printf '%s\t%s%s %s%*s\n' "$pane_ref" "$glyph_styled" \
                "${plain:glen}" "$branch_elided" "$branch_pad" ''
            continue
        fi

        printf '%s\t%s%s\n' "$pane_ref" "$glyph_styled" "${display:glen}"
    done
}

# format_duration — T015 (tasks.md), contracts/interfaces.md section 3,
# FR-007/FR-008 (formatting half; scripts/preview.sh computes the elapsed
# seconds this function renders, per the gathering/formatting split R5
# established).
#
# Writes a short, human-readable duration for SECONDS, a non-negative
# integer count of seconds. The exact wording and unit thresholds are this
# function's own choice, not a spec requirement (contracts/interfaces.md
# section 3: "any reasonable, testable scheme satisfies FR-008") — fixed
# here to match tests/cases/format-duration.sh (T012), which tests/cases/
# render-info.sh (T014) also depends on agreeing with, since render_info
# renders DURATION_SECONDS through this same function:
#   under a minute:         "<N>s"        e.g. "45s"
#   a minute up to an hour: "<M>m <SS>s"  minutes unpadded, seconds
#                                          zero-padded to 2 digits
#   an hour or more:        "<H>h <MM>m"  hours unpadded, minutes
#                                          zero-padded to 2 digits
#
# A negative, empty, non-numeric or omitted SECONDS degrades to a fixed
# placeholder ("n/a") rather than erroring — the same tolerant-input
# convention render_display's own WIDTH argument already established
# (contracts/interfaces.md section 1). Zero is a legitimate value (0
# seconds is a real duration, "0s"), never a fallback trigger.
format_duration() {
    local seconds="${1:-}"
    local hours minutes secs

    case "$seconds" in
        '' | *[!0-9]*)
            printf 'n/a'
            return 0
            ;;
    esac

    # T039 convergence (tasks.md, contracts/interfaces.md's pure-functions
    # section): the digit-only guard above checks character class, not
    # magnitude, so an all-digit value that is simply too large for bash's
    # own integer arithmetic still passes it. MEASURED: a 20-digit value
    # overflowed the "-lt" comparisons below, emitting two raw diagnostics
    # to standard error and producing a nonsensical duration instead of
    # degrading like every other unusable argument. bash's integer
    # arithmetic is (at least) a 64-bit signed range, whose maximum
    # (9223372036854775807) is 19 digits; 18 digits is comfortably below
    # that overflow boundary for every possible value, while staying far
    # beyond anything this function is ever actually fed in production (a
    # difference of two clock timestamps, at most about 10 digits) — not
    # reachable in normal operation, reported only because it is a literal
    # breach of this function's own stated contract.
    if [ "${#seconds}" -gt 18 ]; then
        printf 'n/a'
        return 0
    fi

    if [ "$seconds" -lt 60 ]; then
        printf '%ss' "$seconds"
    elif [ "$seconds" -lt 3600 ]; then
        minutes=$((seconds / 60))
        secs=$((seconds % 60))
        printf '%sm %02ds' "$minutes" "$secs"
    else
        hours=$((seconds / 3600))
        minutes=$(((seconds % 3600) / 60))
        printf '%sh %02dm' "$hours" "$minutes"
    fi
}

# parse_git_status — T016 (tasks.md), contracts/interfaces.md section 3,
# FR-007's git fields, FR-010.
#
# Reads `git status --porcelain --branch`'s raw text on standard input only
# — never invokes `git` itself, which is what keeps this function testable
# with no `git` binary reachable (research.md R7); the actual invocation,
# the working-directory resolution and the memo-file gate are all
# scripts/preview.sh's job (contracts/interfaces.md section 4, T020).
#
# Writes "branch\tdirty" to standard output: branch is the text after the
# first header line's "## " up to (but not including) its first "..."
# upstream separator, e.g. "## main...origin/main" -> "main" (this
# function's own reasonable, testable choice for reducing the header to a
# bare name — not pinned by the spec itself, contracts/interfaces.md
# section 3). dirty is "1" when any line beyond that first header line is
# present in the input, "0" otherwise. Empty or unparseable input —
# covering both "not a git repository" and "git is not installed"
# uniformly, since both produce indistinguishable empty output (FR-010) —
# writes the fixed "not available" sentinel for branch, with dirty left
# empty, rather than an error or a blank line.
parse_git_status() {
    local header rest branch

    IFS= read -r header || header=''

    case "$header" in
        '## '*)
            branch="${header#'## '}"
            branch="${branch%%...*}"
            rest=$(cat)
            if [ -n "$rest" ]; then
                printf '%s\t1\n' "$branch"
            else
                printf '%s\t0\n' "$branch"
            fi
            ;;
        *)
            # Drain any remaining input so a caller piping into this
            # function never sees a broken pipe, even on unparseable input.
            cat >/dev/null
            printf 'not available\t\n'
            ;;
    esac
}

# _tmuxai_sanitize_field — shared helper for render_info below (T035/T036
# convergence, tasks.md, Constitution Principle III). NAME, SESSION, WINDOW,
# PANE, PATH, TITLE, GIT_BRANCH, PID and COMMAND all originate outside this
# plugin's control — a working directory, a pane title, a reported command
# and a branch name are all free text tmux or git hand back verbatim, none
# of it sanitised at its source. MEASURED, two distinct consequences of
# passing such a value straight into render_info's line assembly:
#   - a newline embedded in PATH or TITLE made render_info emit nine lines
#     where its own contract (below) requires exactly seven, one per field
#     — the text after the newline became its own unlabelled line inside
#     what is meant to be a strict one-field-per-line block, and
#     scripts/preview.sh's height trimming is computed assuming that fixed
#     seven, so a variable count breaks it too (T035);
#   - a value carrying a raw ANSI escape opener is not something
#     elide_middle/elide_end can shorten safely — neither is escape-aware
#     (cell_width's own documented limitation, above): cutting mid-sequence
#     left a raw escape byte and an incomplete sequence in the output, and
#     an unclosed opener bled its colour into the boundary rule and the
#     pane content drawn below the information area; escape bytes also
#     consumed the width budget, so the line was measured wrong as well as
#     drawn wrong (T036).
#
# Writes VALUE with every ASCII C0 control byte (0x00-0x1F — including the
# newline that causes T035 and the ESC that opens every ANSI sequence that
# causes T036) and the DEL byte (0x7F) removed, UNCONDITIONALLY, in every
# locale. Deliberately not ANSI-*aware*: no attempt to parse or preserve a
# complete "\e[...m" sequence, since a hostile or merely truncated field can
# carry a fragment that is not a complete sequence to begin with — plain
# byte-class stripping is enough. One shared helper, called once per field,
# rather than this stripping repeated at every field this function
# assembles — the same "named once, used everywhere" discipline this file
# already applies to cell_width and _tmuxai_fit_width. Must run before any
# measuring, shortening or fitting; does not touch the composer's own
# status-glyph SGR styling (status_render, below), which is spliced onto the
# front of the line only after the plain text is already fitted, exactly as
# before.
#
# tests/cases/sanitize-field-eight-bit-control.sh (code-review finding,
# T035/T036 convergence): the C0/DEL strip above is not the whole of what
# this function guarantees to remove — it also strips the C1 control range
# (0x80-0x9F), which includes 0x9B, the single-byte eight-bit Control
# Sequence Introducer (the 8-bit-terminal equivalent of ESC-[), but ONLY
# under the non-UTF-8 fallback path (`_tmuxai_utf8_locale`, above, the same
# locale detector elide_middle/elide_end/status_render already share — no
# second locale check invented here). This function's own comment used to
# claim unconditionally that "no control or escape byte survives," which
# overclaimed: it never covered 0x9B at all. Corrected here to state exactly
# what is guaranteed and under which condition, rather than repeating that
# overclaim.
#
# The condition is load-bearing, not cosmetic — MEASURED directly against
# this file before writing this condition (recorded in the test file above
# in full, summarised here): stripping the whole 0x80-0x9F byte range
# unconditionally destroys legitimate UTF-8 text. UTF-8 continuation bytes
# occupy 0x80-0xBF, overlapping 0x80-0x9F entirely, so the Japanese
# character encoded as the three bytes E6 97 A5 has its middle byte (0x97)
# inside that range, and stripping it byte-by-byte turns a valid character
# into a truncated, invalid one. Given that, C1 removal can only be correct
# when it is conditional on the locale this function is running under:
# under a UTF-8 locale, a lone 0x9B is not valid UTF-8 and a UTF-8-aware
# terminal will not act on it as a control introducer, so every byte in
# 0x80-0x9F must be left alone,
# whichever character it happens to belong to; under this library's
# non-UTF-8 fallback path (the same LC_ALL=C convention status_render's own
# ASCII-glyph fallback already follows) there are no multi-byte sequences to
# protect and a lone 0x9B genuinely is a live control introducer, so it must
# be stripped exactly like the C0 range already is.
_tmuxai_sanitize_field() {
    local value="$1"

    if _tmuxai_utf8_locale; then
        printf '%s' "$value" | tr -d '\000-\037\177'
    else
        printf '%s' "$value" | tr -d '\000-\037\177\200-\237'
    fi
}

# _tmuxai_sanitize_field_into — no-fork sibling of _tmuxai_sanitize_field
# (above), added for _tmuxai_sanitize_bulk_row below (PERFORMANCE FIX,
# 2026-09-23).
#
# MEASURED: _tmuxai_sanitize_bulk_row used to call
# `$(_tmuxai_sanitize_field "$field")` once per field — seven command
# substitutions per pane, each one a fork of `_tmuxai_sanitize_field`'s own
# `printf | tr` pipeline, on top of the fork scripts/list-agents.sh's own
# `row=$(_tmuxai_sanitize_bulk_row ... | render_row ...)` already pays for
# the row as a whole. Isolated cost of that seven-fork sweep alone, nothing
# else this plugin does per tick included: ~222ms for 20 panes and ~554ms
# for 50, against a refresh tick that runs once a second and already spends
# roughly 389ms elsewhere at 20 panes — a modest pane count consumed well
# over half the tick's budget on this sweep alone, and a larger one
# exceeded it outright.
#
# The guarantee this sweep exists for (SECURITY HARDENING, below) is not
# weakened by this fix: every field is still swept through the identical
# byte-stripping rule, unconditionally, regardless of what tmux hands over.
# What changes is only how each field's result reaches the caller.
# `_tmuxai_sanitize_field`'s own removal rule needs no subprocess at all —
# it is plain bash pattern-substitution parameter expansion; the `tr` pipe
# is only there so that function can keep printing its result for the
# several existing callers that already capture it with `$(...)`
# (render_info). This sibling does the identical byte-class
# removal directly in bash — no `printf`/`tr` pipe, no command substitution
# around the call — and writes the result into the caller's own named
# variable ($1, a nameref) instead of printing it, so sweeping seven fields
# here costs zero subshell forks instead of seven.
#
# Must stay a byte-for-byte equivalent of _tmuxai_sanitize_field for every
# input under every locale, not a second, independently-evolving definition
# of what counts as a control byte: same three removals (C0 0x01-0x1F, DEL
# 0x7F, and C1 0x80-0x9F only under the non-UTF-8 fallback locale, via the
# same `_tmuxai_utf8_locale` check both functions share), same order of
# reasoning, split across the same locale condition. (0x00/NUL is outside
# both ranges as actually written below — bash strings cannot hold an
# embedded NUL byte in the first place, so there is nothing at that one
# byte value for either function to remove.)
#
# QUALIFIED CLAIM (code review, 2026-09-23): "byte-for-byte equivalent...
# under every locale" above is true only while bash's own `globasciiranges`
# shopt is at its default (on, confirmed via `shopt globasciiranges` against
# the bash this project targets). `_tmuxai_sanitize_field`'s removal is
# `tr -d`, a byte-oriented operation unaffected by that shopt; this
# function's removal is a bash bracket-range pattern
# (`${value//[$'\x01'-$'\x1f']/}`), and bracket-range matching itself is
# `globasciiranges`-sensitive — REPRODUCED (code review, 2026-09-23): with
# `globasciiranges` unset, a locale whose collation order does not place
# TAB (0x09) between 0x01 and 0x1F lets a raw tab survive this function's
# sweep while `_tmuxai_sanitize_field` would still remove it, breaking the
# equivalence for that one byte. Nothing in this tree ever runs
# `shopt -u globasciiranges`, so this divergence is latent, not live — but
# the claim as first written did not carry that qualification, and a
# latent divergence is still a real one if that shopt is ever touched.
#
# tests/cases/sanitize-bulk-row.sh's existing hostile- and clean-row cases
# cover the C0/DEL removal only; neither sets a non-UTF-8 locale nor feeds a
# C1 byte, so the C1-under-non-UTF-8 branch went unpinned until
# tests/cases/sanitize-bulk-row-c1-non-utf8.sh (new). `_tmuxai_sanitize_field`
# itself is left completely unchanged — still the printing, `tr`-based form
# every other caller in this file already relies on — so this fix touches
# none of its existing callers or their tests.
#
# Command substitution's trailing-newline stripping is not a behaviour this
# rewrite has to preserve: `_tmuxai_sanitize_field`'s C0 removal already
# deletes every newline (0x0A falls inside 0x01-0x1F) from a field's value
# before it would ever reach that stripping, so there was never a trailing
# newline in a sanitised field for command substitution to trim in the
# first place — a field's sanitised value is identical whether it is
# produced by `$(...)` or written directly into a variable.
#
# IS_UTF8_LOCALE ($3) is the one exception to "no subshell whatsoever": it
# is not itself pure parameter expansion — `_tmuxai_utf8_locale` (above)
# shells out to `locale charmap`, the one part of this whole removal rule
# that cannot be done in bash alone. That cost is real but fixed per row,
# not per field: the active locale cannot change between one field of a
# single pane's row and the next, so `_tmuxai_sanitize_bulk_row` below
# checks it exactly once per row and passes the answer in, rather than this
# function re-deriving it — and re-forking `locale` for it — seven times
# over for one row that only ever has one answer.
_tmuxai_sanitize_field_into() {
    local -n _tmuxai_sfi_out="$1"
    local value="$2" is_utf8_locale="$3"

    value="${value//[$'\x01'-$'\x1f']/}"
    value="${value//$'\x7f'/}"
    if [ "$is_utf8_locale" != 1 ]; then
        value="${value//[$'\x80'-$'\x9f']/}"
    fi

    _tmuxai_sfi_out="$value"
}

# _tmuxai_sanitize_bulk_row — shared helper for scripts/list-agents.sh
# (SECURITY HARDENING, defence in depth per owner direction, 2026-09-23).
#
# Takes exactly the seven values scripts/list-agents.sh assembles into one
# pane's row before handing it to render_row — PANE_REF AGENT SESSION
# WINDOW PANE TITLE PATH, in that order, the same order that file's own
# `printf` already uses — and writes them back on standard output, still
# tab-separated in the same order, each individually passed through
# `_tmuxai_sanitize_field_into` (above).
#
# WHY: scripts/list-agents.sh gathers six of those seven fields (every one
# but PATH, already sanitised at its own fetch site) from a single bulk
# `tmux list-panes -F` call, and its own SECURITY FIX comment (above
# `_tmuxai_pane_format` in that file) documents, in full, exactly why none
# of the six can currently smuggle a byte that would break the row's
# line/tab framing — PANE_REF and PANE are tmux's own fixed-shape
# identifiers (never free text, nothing to sanitise), while AGENT, SESSION,
# WINDOW and TITLE are free text whose safety today rests entirely on tmux
# itself: tmux rejects a control byte outright when a session or window is
# named, or a pane title is set, and reports AGENT as empty rather than raw
# when the underlying process name would otherwise contain one. Both
# mechanisms were MEASURED true against the installed tmux (that file's own
# comment), but neither is specified anywhere, and nothing in this codebase
# enforces either. The owner asked for that enforced by this codebase
# instead of assumed from tmux's behaviour, so every field is swept here,
# unconditionally: no control or escape byte in these seven fields reaches
# the rendered stream, regardless of tmux version or behaviour.
#
# CORRECTED CLAIM (code review, 2026-09-23): this comment used to add that
# the sweep therefore stops a future, more permissive tmux from "reopening"
# filter_valid_rows's/render_display's SECURITY FIX (above). MEASURED false:
# record fragmentation — a hostile newline splitting one bulk-listed line
# into two, the second admitted as a forged row with an attacker-chosen
# PANE_REF — happens inside filter_valid_rows, upstream of this function.
# Stripping control bytes out of a row's fields cannot un-fabricate a row
# already split in two by the time this sweep ever sees it. That guard
# still depends entirely on tmux's own input validation for session,
# window, title and agent, exactly as filter_valid_rows's own comment
# records; this sweep narrows to the no-escape-reaches-output guarantee
# only.
#
# WHY HERE, AND NOT INSIDE filter_valid_rows OR render_row:
# those two pure functions already have their own tests asserting a
# row's fields survive byte-for-byte — tests/cases/filter-valid-rows-
# hostile-titles.sh in particular, on a title carrying multi-byte text,
# embedded spaces and a literal pipe character, none of it a control byte.
# `_tmuxai_sanitize_field`'s own control-byte stripping is conditional on
# the active locale (immediately above): under the UTF-8 locale those tests
# already run under, sweeping a clean multi-byte value through it changes
# nothing, so folding the sweep into one of those functions would not fail
# any test today — but it would make their existing byte-identity
# assertions silently depend on the ambient locale where nothing about
# their own documented contract does, and the same multi-byte assertion
# would begin failing under a non-UTF-8 locale for a reason that has
# nothing to do with what either function is meant to validate. Kept here
# instead, as its own function, called once by scripts/list-agents.sh
# exactly where it assembles each pane's row — giving the same enforced
# guarantee without coupling any existing pure function's test outcomes to
# the caller's locale.
_tmuxai_sanitize_bulk_row() {
    local pane_ref="$1" agent="$2" session="$3" window="$4" pane="$5" \
        title="$6" path="$7"
    local s_pane_ref s_agent s_session s_window s_pane s_title s_path
    local is_utf8_locale=0

    if _tmuxai_utf8_locale; then
        is_utf8_locale=1
    fi

    _tmuxai_sanitize_field_into s_pane_ref "$pane_ref" "$is_utf8_locale"
    _tmuxai_sanitize_field_into s_agent "$agent" "$is_utf8_locale"
    _tmuxai_sanitize_field_into s_session "$session" "$is_utf8_locale"
    _tmuxai_sanitize_field_into s_window "$window" "$is_utf8_locale"
    _tmuxai_sanitize_field_into s_pane "$pane" "$is_utf8_locale"
    _tmuxai_sanitize_field_into s_title "$title" "$is_utf8_locale"
    _tmuxai_sanitize_field_into s_path "$path" "$is_utf8_locale"

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$s_pane_ref" "$s_agent" "$s_session" "$s_window" "$s_pane" \
        "$s_title" "$s_path"
}

# _tmuxai_dim TEXT — dim/scaffolding style for a label, honours NO_COLOR.
_tmuxai_dim() {
    if [ -n "${NO_COLOR:-}" ]; then
        printf '%s' "$1"
    else
        printf '\033[%sm%s\033[0m' "${_tmuxai_status_sgr[done]}" "$1"
    fi
}

# _tmuxai_label_line LABEL VALUE WIDTH ELIDE_FN — "LABEL VALUE" fitted to
# WIDTH, pre-padded LABEL column dimmed only after fitting (fit-then-style)
# and dropped rather than truncated when WIDTH is too small to hold it.
# Every render_info call site below now uses this the same way — no caller
# needs a plain/undimmed variant any more (THIRD PASS, render_info's own
# comment below), so the PLAIN escape hatch a previous pass added here is
# removed along with the last call site that ever set it.
_tmuxai_label_line() {
    local label="$1" value="$2" width="$3" elide_fn="$4"
    local lw fitted

    lw=$(cell_width "$label")
    if [ "$lw" -ge "$width" ]; then
        _tmuxai_fit_width "$("$elide_fn" "$value" "$width")" "$width"
        return 0
    fi

    fitted=$(_tmuxai_fit_width \
        "$label$("$elide_fn" "$value" "$((width - lw))")" "$width")
    printf '%s%s' "$(_tmuxai_dim "$label")" "${fitted:lw}"
}

# _tmuxai_space_after_leading_symbol VALUE — owner-reported, second UI pass:
# a pane title sometimes starts with a decorative glyph glued straight onto
# its first word ("*deploy"), which reads as one run-on word.
#
# THIRD PASS (owner-reported, live-panel follow-up, 2026-09-23): the
# original fix above inserted exactly one space, but only when none was
# already there. MEASURED against the owner's actual pane: the rendered
# byte stream already carried a single 0x20 between the glyph and the first
# word, yet the gap was still invisible on screen — the decorative glyph's
# own font rendering visually bleeds into the following terminal cell, so
# one space of separation is not enough to actually clear it, regardless of
# whether that one space came from the title's own text or from this
# function inserting it. The owner's fix is to always force exactly TWO
# spaces there, not one — normalised the same way whether the original
# title carried zero, one, or more spaces at that position, so every
# symbol-led title lines up identically rather than one width for titles
# that happened to arrive already spaced and another for titles that did
# not.
#
# Writes VALUE unchanged when it is empty, single-character, or already
# starts with an alphanumeric or whitespace character — those three cases
# are unaffected by either pass. Otherwise, VALUE's first character (the
# symbol) is kept, every whitespace character immediately following it is
# discarded, and exactly two literal spaces are written in its place before
# the remainder of VALUE. Must run on TITLE after _tmuxai_sanitize_field but
# before elide_end (render_info, below), so the normalised spacing is
# measured and budgeted like any other character rather than spliced in
# after width fitting has already run.
_tmuxai_space_after_leading_symbol() {
    local value="$1"
    local first rest

    first="${value:0:1}"

    case "$first" in
        '' | [[:alnum:][:space:]]) printf '%s' "$value"; return 0 ;;
    esac

    rest="${value:1}"
    if [ -z "$rest" ]; then
        printf '%s' "$value"
        return 0
    fi

    while [ -n "$rest" ]; do
        case "${rest:0:1}" in
            [[:space:]]) rest="${rest:1}" ;;
            *) break ;;
        esac
    done

    printf '%s  %s' "$first" "$rest"
}

# render_info — T017 (tasks.md), contracts/interfaces.md section 3, FR-007,
# FR-008, FR-011, FR-012, and (jointly with status_render) FR-018's
# information-area half.
#
# Takes WIDTH, LINES, then twelve already-resolved plain scalar fields: NAME
# SESSION WINDOW PANE PATH TITLE STATE DURATION_SECONDS GIT_BRANCH GIT_DIRTY
# PID COMMAND. Calls no tmux command and no git command of its own
# (research.md R5's gathering/formatting split) — every argument here is
# already resolved by scripts/preview.sh before this function is ever
# called.
#
# Writes the information area's fixed seven-line text block to standard
# output, in this order (contracts/interfaces.md section 3):
#   1. the status glyph (status_render/_tmuxai_status_glyph_plain, FR-018)
#      combined with STATE in words and format_duration's rendering of
#      DURATION_SECONDS
#   2. NAME
#   3. SESSION, WINDOW, PANE combined
#   4. PATH, elide_middle'd when it exceeds WIDTH
#   5. TITLE, elide_end'd when it exceeds WIDTH
#   6. GIT_BRANCH (elide_end'd when overlong) combined with the dirty state
#      stated as a word — "uncommitted" when GIT_DIRTY is truthy, "clean"
#      when it is not (T037 convergence: a bare digit told a reader nothing
#      without reading the source) — or the "not available" sentinel text
#      as-is when GIT_BRANCH already carries it (parse_git_status's own
#      sentinel, passed straight through rather than re-detected here; its
#      GIT_DIRTY is always empty in that case and never turned into
#      "clean", which would be a false claim about a tree nobody could
#      inspect) — or, the same way, the "pending" sentinel: a sibling of
#      "not available" for a git lookup scripts/preview.sh has dispatched to
#      a background worker but not yet resolved (research.md R1's fzf kill
#      cadence, scripts/preview.sh's T020 block), rendered identically — a
#      single label line, no clean/uncommitted word — since GIT_DIRTY is
#      always empty for it too and no comparison has actually run to word
#      either verdict
#   7. PID combined with COMMAND (elide_end'd when overlong), labelled
#      "pane pid" so the line reads as the pane's own per FR-011 — a pane's
#      process id resolves to its shell, never to the agent running inside
#      it (spec.md's Assumptions), so a bare "pid" label would not tell a
#      reader whose id it is. The exact wording is pinned by
#      tests/cases/render-info-elision-labelling.sh (T032 convergence).
#
# Every line is padded/truncated to WIDTH the same way render_display's own
# _tmuxai_fit_width already does (reused, not reimplemented). LINES, even
# when present and a positive integer, is advisory only in this design
# (research.md R10's last bullet) — this function always emits its full
# fixed set of seven lines regardless of LINES; trimming to fit an actual
# height shortfall is scripts/preview.sh's job, not this function's.
#
# Line 1 combines styled text (status_render's SGR-wrapped glyph) with
# plain text (STATE, the duration) on one line — exactly the shape that had
# the severed-escape defect once in render_display (colour applied before
# the text was measured/truncated, severing escapes and losing the
# trailing reset that closes colour). Avoided here the same way T010
# avoids it there: the glyph's plain form and the rest of the line are
# assembled and fitted to WIDTH as plain text first, and only then is the
# glyph's own SGR wrapping spliced onto the front of the already-fitted
# text, never the other way round.
#
# T031 convergence (FR-012, tests/cases/render-info-elision-labelling.sh):
# lines 6 and 7 each combine a variable field (GIT_BRANCH, COMMAND) with
# fixed companion text (the dirty flag; the "pane pid PID " label) on the
# same line. An earlier version of this function elided the variable field
# against the LINE's full WIDTH and only afterwards prepended the companion
# text and hard-fit the assembled line with _tmuxai_fit_width — which
# cropped the ellipsis elide_end had just appended right back off the end
# whenever the companion text plus the already-elided field overflowed
# WIDTH (measured: the PID/COMMAND line at WIDTH=50, which lost its marker
# entirely). Fixed the same way render_display's own glyph+session line
# already reserves budget (T010, above): the companion text's width is
# measured and reserved FIRST, the variable field is elided against
# whatever remains, and only then are the two concatenated — so the
# assembled line is already within WIDTH before _tmuxai_fit_width ever
# runs. _tmuxai_fit_width still runs afterwards as a safety net, exactly as
# before; it simply no longer has anything left to crop in the normal case.
#
# UI FORMATTING (owner-reported, 2026-09-23): lines 2-4, 6, 7 gain
# fixed-column labels (_tmuxai_label_line); line 1's word shares the
# glyph's per-state colour.
#
# SECOND PASS (owner-reported, 2026-09-23, after amending the two tests
# named in tests/cases/render-info-elision-labelling.sh and tests/cases/
# sanitize-field-eight-bit-control.sh's own headers): line 5 (title) now
# gets a label too, and lines 6/7 are styled. Every label is meant to share
# one colour (dim, Status Role's 'done' code, via _tmuxai_dim) — true for
# lines 2, 3, 6 and 7, but NOT lines 4 and 5: tests/cases/render-info-
# hostile-fields.sh's strict oracle forbade any escape byte at all on the
# path and title lines specifically, a test this pass had no authorisation
# to touch, so those two labels stayed forced plain rather than matching the
# rest — a structural exception, not a styling choice, AT THE TIME. Line 6
# states clean/dirty as a coloured word (yellow, reusing 'waiting', for
# dirty; dim, reusing 'done', for clean) in place of the former plain marker
# character. Line 7 folds "pane pid <PID> " into one dimmed label ahead of
# the plain COMMAND value, via _tmuxai_label_line, reproducing T031/T032's
# original reserve-then-elide budget unchanged.
#
# THIRD PASS / CORRECTION (owner-reported, 2026-09-23, after amending
# tests/cases/render-info-hostile-fields.sh's own header — see that file's
# AMENDMENT NOTE and specs/003-three-pane-layout/tasks.md T053): the SECOND
# PASS paragraph above no longer holds. That file's oracle forbade ANY
# escape byte on lines 4/5, which is broader than the property it actually
# exists to protect — that a HOSTILE FIELD VALUE cannot inject or leave a
# severed escape fragment in the rendered line, not that the panel's own
# deliberate label styling must stay absent. The owner authorised narrowing
# that oracle to what it actually protects (proven under render_info's own
# NO_COLOR mode, where the panel contributes no escape byte of its own, so
# any escape found there can only have come from the field), which removes
# the reason lines 4 and 5 had to stay plain. Both now go through
# _tmuxai_label_line exactly like lines 2, 3 and 6 — no more PLAIN argument,
# which _tmuxai_label_line's own comment (above) records was removed
# alongside this. All six labels (name, loc, path, title, git, pane pid)
# are now byte-for-byte the same dim styling; no exception remains.
render_info() {
    local width="${1:-}"
    local name="$3" session="$4" window="$5" pane="$6" path="$7" \
        title="$8" state="$9" duration_seconds="${10}" \
        git_branch="${11}" git_dirty="${12}" pid="${13}" command="${14}"
    local glyph_plain glyph_styled glen head hlen sgr loc
    local line1 line1_plain line1_fitted line2 line3 line4 line5 line6 line7
    local branch_elided
    local duration_rendered dirty_word dirty_sgr line6_fitted
    local dirty_companion branch_budget pid_label pid_fixed
    local pid_fixed_width pid_label_width line7_fitted

    case "$width" in
        '' | *[!0-9]*) width="$_tmuxai_render_display_default_width" ;;
    esac
    if [ "$width" -le 0 ]; then
        width="$_tmuxai_render_display_default_width"
    fi

    # T035/T036 convergence: sanitise every free-text field before it
    # reaches any measuring, shortening or fitting below — see
    # _tmuxai_sanitize_field's own comment for why. STATE and
    # DURATION_SECONDS are excluded: STATE is a fixed three-word enum
    # classify_state controls (never free text from outside), and
    # DURATION_SECONDS is a numeric string format_duration itself already
    # validates. GIT_DIRTY is likewise excluded: it is parse_git_status's
    # own fixed "0"/"1"/empty, never free text.
    name=$(_tmuxai_sanitize_field "$name")
    session=$(_tmuxai_sanitize_field "$session")
    window=$(_tmuxai_sanitize_field "$window")
    pane=$(_tmuxai_sanitize_field "$pane")
    path=$(_tmuxai_sanitize_field "$path")
    title=$(_tmuxai_sanitize_field "$title")
    title=$(_tmuxai_space_after_leading_symbol "$title")
    git_branch=$(_tmuxai_sanitize_field "$git_branch")
    pid=$(_tmuxai_sanitize_field "$pid")
    command=$(_tmuxai_sanitize_field "$command")

    glyph_plain=$(_tmuxai_status_glyph_plain "$state")
    duration_rendered=$(format_duration "$duration_seconds")

    line1_plain=$(printf '%s %s %s' "$glyph_plain" "$state" "$duration_rendered")
    line1_fitted=$(_tmuxai_fit_width "$line1_plain" "$width")
    glyph_styled=$(status_render "$state")
    glen=$(cell_width "$glyph_plain")
    head=$(printf '%s %s' "$glyph_plain" "$state")
    hlen=$(cell_width "$head")
    if [ -z "${NO_COLOR:-}" ] && [ "$(cell_width "$line1_fitted")" -ge "$hlen" ]
    then
        # SECURITY FIX (code review, 2026-09-23): routed through the guarded
        # accessor (_tmuxai_status_sgr_for, above) rather than indexing
        # _tmuxai_status_sgr directly — see that function's own comment for
        # the "bad array subscript" trap this closes.
        sgr=$(_tmuxai_status_sgr_for "$state")
        line1=$(printf '%s \033[%sm%s\033[0m%s' \
            "$glyph_styled" "$sgr" "$state" "${line1_fitted:hlen}")
    else
        line1=$(printf '%s%s' "$glyph_styled" "${line1_fitted:glen}")
    fi

    line2=$(_tmuxai_label_line 'name  ' "$name" "$width" elide_end)

    loc=$(printf '%s | %s | %s' "$session" "$window" "$pane")
    line3=$(_tmuxai_label_line 'loc   ' "$loc" "$width" elide_end)

    line4=$(_tmuxai_label_line 'path  ' "$path" "$width" elide_middle)

    line5=$(_tmuxai_label_line 'title ' "$title" "$width" elide_end)

    if [ "$git_branch" = 'not available' ] || [ "$git_branch" = 'pending' ]
    then
        line6=$(_tmuxai_label_line 'git   ' "$git_branch" "$width" elide_end)
    elif [ "$git_dirty" = 'unknown' ]; then
        # DEFECT FIX (security audit, 2026-09-24): a repository can assign
        # a content filter to a tracked path through a COMMITTED
        # .gitattributes file (nested attributes files and the
        # repository's own private $GIT_DIR/info/attributes all resolve
        # into this the same way, since detection asks git itself rather
        # than reading one file by hand — see scripts/preview.sh's own
        # detection comment, T020's git block) while naming that filter's
        # actual clean command only in its own repository-LOCAL config.
        # Unlike core.fsmonitor and core.hooksPath, both closed on git's
        # own command line elsewhere in that same block, the filter's NAME
        # is the attacker's own choice, so there is no fixed config key a
        # command-line override could blank out in advance — the only
        # closure is to never run the working-tree comparison at all once
        # such an assignment is found. GIT_DIRTY carries this function's
        # own "unknown" sentinel for exactly that case: never "0" or "1",
        # because this function is never handed either of those without a
        # real comparison having actually run.
        #
        # Rendered as a third, distinct outcome alongside "clean"/
        # "uncommitted" below and the "not available" sentinel above: the
        # branch name is still shown (scripts/preview.sh obtained it
        # without comparing content), but the dirty word reads plainly
        # "unknown" and — unlike "clean"/"uncommitted" below — gets no
        # dirty_sgr colouring of its own, only the same dim label every
        # other line already gets via _tmuxai_label_line, so it cannot be
        # mistaken at a glance for either verdict. Costs exactly what the
        # owner accepted: any repository that assigns a content filter to
        # a tracked path — git-lfs among them — shows its branch but never
        # its dirty state.
        dirty_word='unknown'

        # Same reserve-then-elide budget T031 already established for the
        # clean/uncommitted branch below, reused rather than reinvented.
        dirty_companion=$(printf ' | %s' "$dirty_word")
        branch_budget=$((width - $(cell_width "$dirty_companion") - 6))
        if [ "$branch_budget" -lt 0 ]; then
            branch_budget=0
        fi
        branch_elided=$(elide_end "$git_branch" "$branch_budget")
        line6=$(_tmuxai_label_line 'git   ' \
            "${branch_elided}${dirty_companion}" "$width" elide_end)
    else
        # T037 convergence (FR-007's success criterion): state the dirty
        # flag as a word, not the bare digit parse_git_status hands back —
        # "uncommitted" when GIT_DIRTY is truthy ("1"), "clean" otherwise.
        # Only reached when GIT_BRANCH is not the sentinel and GIT_DIRTY is
        # not the "unknown" sentinel handled above, so GIT_DIRTY here is
        # always parse_git_status's own "0" or "1", never the empty value
        # the sentinel branch above leaves it at, and never "unknown".
        if [ -n "$git_dirty" ] && [ "$git_dirty" != '0' ]; then
            dirty_word='uncommitted'
            dirty_sgr="${_tmuxai_status_sgr[waiting]}"
        else
            dirty_word='clean'
            dirty_sgr="${_tmuxai_status_sgr[done]}"
        fi

        # T031: reserve the companion text and the "git" label first, then
        # elide the branch against what remains, so the fit below cannot
        # crop the marker back off.
        dirty_companion=$(printf ' | %s' "$dirty_word")
        branch_budget=$((width - $(cell_width "$dirty_companion") - 6))
        if [ "$branch_budget" -lt 0 ]; then
            branch_budget=0
        fi
        branch_elided=$(elide_end "$git_branch" "$branch_budget")

        # Fit plain first (render-info-elision-labelling.sh, amended:
        # measures visible width, tolerating this), then splice the label
        # and dirty-word colouring onto the already-fitted plain text —
        # never the other way round.
        head=$(printf 'git   %s%s' "$branch_elided" "$dirty_companion")
        hlen=$(cell_width "$head")
        line6_fitted=$(_tmuxai_fit_width "$head" "$width")
        if [ -z "${NO_COLOR:-}" ] \
            && [ "$(cell_width "$line6_fitted")" -ge "$hlen" ]
        then
            line6=$(printf '%s%s | \033[%sm%s\033[0m%s' \
                "$(_tmuxai_dim 'git   ')" "$branch_elided" "$dirty_sgr" \
                "$dirty_word" "${line6_fitted:hlen}")
        else
            line6="$line6_fitted"
        fi
    fi

    # T031/T032, FOURTH PASS (owner-reported, live-panel follow-up,
    # 2026-09-23): "pane pid <PID> " used to be treated as one whole label,
    # dimmed in full via _tmuxai_label_line — which styled the PID digits as
    # if they were part of the fixed label text, unlike every other line's
    # "label dimmed, value plain" convention (name, loc, path, title, git
    # all dim only their literal label word(s), never the co-located
    # value). The owner flagged this specifically: the PID number must
    # render plain, like COMMAND already does, not as part of the label.
    #
    # Fixed by splitting what was one dimmed unit into a dimmed label
    # ("pane pid ", the literal words only) and a plain fixed remainder
    # (the PID digits plus the separating space) ahead of COMMAND, rather
    # than calling _tmuxai_label_line directly — that helper only knows how
    # to dim its whole LABEL argument, with no way to carve a plain span out
    # of the middle of it. pid_fixed is BYTE-FOR-BYTE the same text the old
    # single "label" string was ("pane pid " + PID + " "), so the reserved
    # fixed-text budget against WIDTH, and therefore COMMAND's own
    # reserve-then-elide calculation, is unchanged from T031's original —
    # only where the dim/plain boundary falls within that fixed text moves
    # earlier, to right after "pane pid ". When even the fixed text alone
    # does not fit WIDTH, it is dropped entirely (never truncated) and only
    # the elided COMMAND is shown, the same "drop rather than truncate"
    # behaviour _tmuxai_label_line's own LABEL-too-wide branch already
    # established.
    pid_label='pane pid '
    pid_fixed=$(printf '%s%s ' "$pid_label" "$pid")
    pid_fixed_width=$(cell_width "$pid_fixed")
    pid_label_width=$(cell_width "$pid_label")
    if [ "$pid_fixed_width" -ge "$width" ]; then
        line7=$(_tmuxai_fit_width "$(elide_end "$command" "$width")" "$width")
    else
        line7_fitted=$(_tmuxai_fit_width \
            "$pid_fixed$(elide_end "$command" "$((width - pid_fixed_width))")" \
            "$width")
        line7=$(printf '%s%s' "$(_tmuxai_dim "$pid_label")" \
            "${line7_fitted:pid_label_width}")
    fi

    printf '%s\n%s\n%s\n%s\n%s\n%s\n%s\n' \
        "$line1" "$line2" "$line3" "$line4" "$line5" "$line6" "$line7"
}

# preview_body_height — scripts/preview.sh, UI DEFECT FIX (owner-reported,
# 2026-09-23): the preview body was showing content from far earlier in a
# pane's history because scripts/preview.sh bounded its capture only from
# the top (a fixed distance above the visible screen) and printed all of
# it, so fzf's own bottom-up clipping cut away the live, current content
# and kept the oldest part instead. Part of the fix: size the body to
# exactly what remains below the information block and the one-line rule
# (FR-002), so scripts/preview.sh can bound its own capture-pane call to
# that many lines, anchored to the pane's current bottom, rather than
# guessing. Pulled out here, the only caller's pure arithmetic, so
# tests/run.sh can exercise it directly — scripts/preview.sh itself calls
# tmux and so cannot be exercised there (research.md R10).
#
# Writes TOTAL_LINES minus INFO_HEIGHT minus 1 (the rule) to standard
# output, floored at 0 rather than ever going negative: a preview region
# too short to fit the information block and the rule leaves nothing for
# the body, which is a valid answer, not an error. Tolerant of an absent or
# non-numeric TOTAL_LINES/INFO_HEIGHT, the same convention render_display's
# own WIDTH argument already established (contracts/interfaces.md section
# 1): either one degrades to 0.
#
# CONSISTENCY FIX (code review, 2026-09-23): the digit-only guards below
# check character class, not magnitude, exactly like format_duration's own
# SECONDS guard did before its T039 fix (above) — an all-digit value simply
# too large for bash's own integer arithmetic still passed them. Both
# arguments here are, in production, always a real terminal's line count
# (scripts/preview.sh's $FZF_PREVIEW_LINES-derived figures), so an
# unreasonably large value is not reachable in normal operation, but the
# contract this function states ("tolerant of ... non-numeric") is a literal
# breach if an absurdly long digit string is still treated as numeric and
# handed to `$(( ))` unchecked — the same class of defect T039 fixed for
# format_duration, carried across here for the same reason: an 18-digit
# ceiling stays comfortably below bash's 64-bit signed overflow boundary (19
# digits) for every value either argument could actually hold, so genuine
# terminal dimensions are never rejected.
preview_body_height() {
    local total="${1:-}" info="${2:-}"
    local body

    case "$total" in
        '' | *[!0-9]*)
            printf '0\n'
            return 0
            ;;
    esac
    case "$info" in
        '' | *[!0-9]*)
            printf '0\n'
            return 0
            ;;
    esac
    if [ "${#total}" -gt 18 ] || [ "${#info}" -gt 18 ]; then
        printf '0\n'
        return 0
    fi

    body=$((total - info - 1))
    if [ "$body" -lt 0 ]; then
        body=0
    fi
    printf '%s\n' "$body"
}

# list_column_width — REGRESSION FIX (code review, 2026-09-23), pure
# arithmetic behind scripts/popup.sh's every(1) reload, pulled out here for
# the same reason preview_body_height (above) was: scripts/list-agents.sh
# itself calls no tmux command with this figure, so this is where
# tests/run.sh can exercise it directly.
#
# THE DEFECT THIS REPLACES: the reload bind used to pass fzf's own
# $FZF_COLUMNS straight through as the list column's width. fzf's manual is
# explicit that $FZF_COLUMNS is "the number of columns fzf takes up
# excluding padding and margin" — the WHOLE finder, preview window
# included, confirmed unchanged when the preview is toggled off in a
# MEASURED, throwaway-tmux-server check (see scripts/popup.sh's own
# comment at the reload bind for the reproduction). The list column is a
# fraction of that, so the value handed to render_display was always too
# wide: eliding never triggered, the row was padded to a width the list
# column does not actually have, and fzf hard-truncated it — the shortening
# indicator FR-012/FR-013 specify for exactly this case defeated a moment
# after the popup opened, on every reload after the first (T015's own
# pre-fzf seed call, the only site still computing this correctly, was
# unaffected — this defect was specific to the every(1) reload path).
#
# THE FIX: fzf also exports $FZF_PREVIEW_COLUMNS to every child process it
# spawns (fzf's manual, "ENVIRONMENT VARIABLES EXPORTED TO CHILD
# PROCESSES" — not scoped to the preview command alone, confirmed by
# MEASURING it present in a reload command's own environment), reporting
# the preview window's own column count when a preview is visible, empty
# when it is not. Subtracting that (plus a small, MEASURED overhead for the
# preview window's own border and the divider between the two regions)
# from $FZF_COLUMNS gives the list column's real width when the preview is
# showing; when it is hidden, the list column is the near-entirety of
# $FZF_COLUMNS instead, minus a smaller MEASURED overhead for the pointer
# gutter and the one-column pad fzf itself leaves before its own edge.
# Both overhead figures were read back from a running, borderless fzf
# instance (matching scripts/popup.sh's own invocation once its explicit
# --border was dropped — see that script's own border-removal comment) at
# the exact --preview-window/--margin/--padding values scripts/popup.sh
# uses, the same measurement discipline scripts/popup.sh's own pre-fzf seed
# comment already documents for its analogous margin/padding overhead.
#
# Takes FZF_COLUMNS ($1) and FZF_PREVIEW_COLUMNS ($2) — read from fzf's own
# exported environment by the caller (scripts/list-agents.sh), never by
# this function, which stays a plain text-in/text-out transform per this
# file's own contract (top of file). Writes the resolved WIDTH to standard
# output. Tolerant per contracts/interfaces.md section 1, the same
# convention render_display's own WIDTH argument already established: an
# absent, empty or non-numeric FZF_COLUMNS writes the empty string, so the
# caller falls through to render_display's own built-in default rather than
# this function guessing one; FZF_PREVIEW_COLUMNS absent, empty,
# non-numeric or not a positive integer is read as "the preview is not
# currently visible," never as an error — that is exactly the shape fzf
# itself gives this variable when the preview is toggled off. The result is
# floored at 0, never negative.
_tmuxai_list_width_overhead_with_preview=7
_tmuxai_list_width_overhead_no_preview=3

list_column_width() {
    local fzf_columns="${1:-}" fzf_preview_columns="${2:-}"
    local width

    case "$fzf_columns" in
        '' | *[!0-9]*)
            printf ''
            return 0
            ;;
    esac
    if [ "$fzf_columns" -le 0 ]; then
        printf ''
        return 0
    fi

    case "$fzf_preview_columns" in
        '' | *[!0-9]*)
            width=$((fzf_columns - _tmuxai_list_width_overhead_no_preview))
            ;;
        *)
            if [ "$fzf_preview_columns" -gt 0 ]; then
                width=$((fzf_columns - fzf_preview_columns \
                    - _tmuxai_list_width_overhead_with_preview))
            else
                width=$((fzf_columns - _tmuxai_list_width_overhead_no_preview))
            fi
            ;;
    esac

    if [ "$width" -lt 0 ]; then
        width=0
    fi
    printf '%s' "$width"
}

# summarize_counts — T033 (specs/002-popup-visual-redesign/tasks.md),
# contracts/interfaces.md section 3, data-model.md's "Sample Record" cache
# file entry, FR-014.
#
# Reads zero or more eight-field rows on standard input — pane_ref, state,
# agent, session, window, pane, title, path, the same shape order_rows/
# render_row already produce. Agent Instance rows only — group_rows, the
# function that used to insert a Spacer Row into this stream, is removed
# (tasks.md T049), so every row this function now ever sees is one. Writes
# exactly one
# line, "#counts\t<n_working>\t<n_waiting>", to standard output: the count
# of rows whose state field (column 2) is exactly "working", and the count
# whose state field is exactly "waiting", respectively — read from the
# state FIELD, never matched as a substring anywhere in the row, so a
# row's own free-text title or path can never be miscounted (the same class
# of bug waiting_match's own design note already warns against, above).
# "done" rows, and any row whose state this function does not recognise,
# are counted in neither total. Empty input (no rows at all) still writes
# "#counts\t0\t0", never a blank line and never an error.
summarize_counts() {
    local pane_ref state agent session window pane title path
    local _tmuxai_raw_line
    local n_working=0 n_waiting=0

    while IFS= read -r _tmuxai_raw_line; do
        IFS=$'\x1f' read -r pane_ref state agent session window pane title \
            path <<<"${_tmuxai_raw_line//$'\t'/$'\x1f'}"
        [ -n "$pane_ref" ] || continue

        case "$state" in
            working) n_working=$((n_working + 1)) ;;
            waiting) n_waiting=$((n_waiting + 1)) ;;
        esac
    done

    printf '#counts\t%s\t%s\n' "$n_working" "$n_waiting"
}

# strip_status_glyph — titles on stdin, one per line, each minus its leading
# status glyph (one non-ASCII UTF-8 char plus a space). Byte ranges under
# LC_ALL=C so the result does not depend on the server's locale.
strip_status_glyph() { LC_ALL=C sed -E 's/^[\xc2-\xf4][\x80-\xbf]+ //'; }

# session_id_by_name_cwd NAME CWD — `claude agents --json --all` output on
# stdin. Prints the id of the one session whose name and cwd both match, only
# when it is 8 lowercase hex characters; prints nothing otherwise (no match,
# several matches, bad id, unparseable input).
session_id_by_name_cwd() {
    local id
    id=$(jq -r --arg n "$1" --arg d "$2" \
        '[.[] | select(.name == $n and .cwd == $d)] | if length == 1 then .[0].id else empty end' \
        2>/dev/null) || return 0
    [[ $id =~ ^[0-9a-f]{8}$ ]] && printf '%s\n' "$id"
    return 0
}

# claude_attach_id — process lines (`ps -o args=`) on stdin. Prints the 8-hex id
# only when exactly one line is exactly `claude attach <8 lowercase hex>` (no path
# prefix, nothing after the id); prints nothing otherwise (spec 006 R5).
claude_attach_id() {
    local lines
    lines=$(grep -xE 'claude attach [0-9a-f]{8}')
    [ "$(printf '%s\n' "$lines" | grep -c .)" = 1 ] && printf '%s\n' "${lines#claude attach }"
    return 0
}

# claude_in_agent_view — process lines on stdin. Succeeds when a line is
# `claude agents`, with or without a path prefix and further arguments.
claude_in_agent_view() { grep -qE '^([^ ]*/)?claude agents( |$)'; }

# strip_prompt_suggestion — escape-preserving pane capture on stdin; prints the
# screen with every escape removed and trailing ASCII spaces trimmed, so it
# equals tmux's plain capture (specs/006-popup-agent-actions/research.md R3).
# Exception: on the input line (the bytes of "❯" followed by U+00A0) text that
# is entirely dim (SGR 2 up to a reset) is a prompt suggestion and is dropped,
# leaving the marker plus U+00A0. Fail closed: any non-dim visible character,
# or an escape other than the known SGR set, keeps the line's text. Pure.
strip_prompt_suggestion() {
    LC_ALL=C awk '
        function trim(s) { sub(/ +$/, "", s); return s }
        {
            line = $0
            if (!match(line, /^(\033\[[0-9;]*m)*\342\235\257\302\240/)) {
                gsub(/\033\[[0-9;?]*[ -\/]*[@-~]/, "", line); print trim(line); next
            }
            rest = substr(line, RLENGTH + 1); dim = 0; dimtxt = 0; plain = 0; bad = 0; text = ""
            while (rest != "") {
                if (match(rest, /^\033\[[0-9;]*m/)) {
                    p = substr(rest, 3, RLENGTH - 3)
                    if (p == "2") dim = 1
                    else if (p == "" || p == "0" || p == "22") dim = 0
                    else if (p != "39" && p != "49" && p !~ /^[34]8;5;[0-9]+$/) bad = 1
                    rest = substr(rest, RLENGTH + 1)
                } else if (substr(rest, 1, 1) == "\033") { bad = 1; break }
                else {
                    n = index(rest, "\033"); chunk = n ? substr(rest, 1, n - 1) : rest
                    text = text chunk; rest = n ? substr(rest, n) : ""
                    if (chunk ~ /[^ ]/) { if (dim) dimtxt = 1; else plain = 1 }
                }
            }
            if (!bad && dimtxt && !plain) print "\342\235\257\302\240"
            else if (bad) { gsub(/\033\[[0-9;?]*[ -\/]*[@-~]/, "", line); print trim(line) }
            else print trim("\342\235\257\302\240" text)
        }'
}

# claude_screen_kind — pane text on stdin; prints permission, question, prompt
# or other (specs/006-popup-agent-actions/research.md R1). The task list and
# the trailing subagent roster are stripped first, then the last 12 lines are
# the one window for the anchor check and the residue scan. Bytes are matched
# as literal multibyte alternations under LC_ALL=C. The prompt marker is the
# bytes of "❯" followed by U+00A0. A rule is "─" characters with an optional
# " label " inside (the live Fetch and Write captures end in one). A footer
# line is " · "-separated items; it is residue when one whole item is exactly
# "Esc to cancel" (v2.1.339: "Tab to amend · ... · Esc to cancel"). A question
# footer is the three items Enter to select, navigation hint, Esc to cancel in
# either known order, including "↑/↓ to navigate · Enter to select · Esc to
# cancel". Pure.
claude_screen_kind() {
    strip_claude_tasklist | LC_ALL=C awk '
        function fail() { print "other"; exit }
        function esc_item(s) { return s ~ /^ / && index(" · " substr(s, 2) " · ", " · Esc to cancel · ") }
        { l[NR] = $0 }
        END {
            n = NR
            while (n > 0 && (l[n] ~ /^[ \t]*$/ || l[n] ~ /^(  |❯ )(●|◯) /)) n--
            s = (n > 12) ? n - 11 : 1
            rule = "^(─)+( .* (─)+)?$"
            o = 0; p = 0
            for (i = s; i <= n; i++) {
                if (index(l[i], "↑/↓ to navigate · Enter to select · Esc to cancel") \
                    || index(l[i], "Enter to select · ↑/↓ to navigate · Esc to cancel") \
                    || index(l[i], "Enter to select · Tab/Arrow keys to navigate · Esc to cancel")) {
                    print "question"; exit
                }
                if (l[i] == " ❯ 1. Yes") o = i
                if (l[i] == "❯\302\240") p = i
            }
            if (o > s) {
                q = 0
                if (l[o-1] ~ /\?$/) {
                    if (l[o-1] ~ /^ Do you want to /) q = 1
                    else if (o - 2 >= s && l[o-2] ~ /^ Do you want to / && l[o-1] ~ /^ [^ ]/) q = 1
                }
                for (i = o + 1; q && i <= n; i++)
                    if (!(l[i] ~ /^[ \t]*$/ || l[i] ~ /^   [2-9]\. / || l[i] ~ /^    +[^ ]/ \
                          || esc_item(l[i]) || l[i] ~ rule)) q = 0
                if (q) { print "permission"; exit }
            }
            for (i = s; i <= n; i++)
                if (l[i] ~ /^ (❯ 1\. |Do you want to )/) fail()
            if (!p) fail()
            for (i = p + 1; i <= n && l[i] ~ /^[ \t]*$/; i++) ;
            if (i > n || l[i] !~ rule) fail()
            ins = 0
            for (i = p + 1; i <= n; i++) if (l[i] ~ /^  -- INSERT --/) ins = 1
            if (!ins) fail()
            for (i = (p > 6 ? p - 6 : 1); i < p; i++)
                if (l[i] ~ /^(·|✢|✳|✶|✻|✽|\*) .*… \(/) fail()
            print "prompt"
        }'
}

# claude_permission_options — pane text on stdin; prints the dialog question, then one
# "N<TAB>label" line per option (wrapped lines, indented 4+ spaces, are joined to their
# option with one space). Prints nothing unless claude_screen_kind says permission and the
# options read cleanly. Same anchor and line shapes as claude_screen_kind. Pure.
claude_permission_options() {
    local content
    content=$(cat)
    [ "$(printf '%s\n' "$content" | claude_screen_kind)" = permission ] || return 0
    printf '%s\n' "$content" | strip_claude_tasklist | LC_ALL=C awk '
        { sub(/ +$/, ""); l[NR] = $0 }
        END {
            for (i = NR; i > 0 && !o; i--) if (l[i] == " ❯ 1. Yes") o = i
            if (!o || l[o-1] !~ /\?$/) exit
            q = substr(l[o-1], 2)
            if (l[o-1] !~ /^ Do you want to / && o > 2) q = substr(l[o-2], 2) " " q
            cnt = 1; lab[1] = "Yes"
            for (i = o + 1; i <= NR; i++) {
                if (l[i] ~ /^   [2-9]\. [^ ]/ && substr(l[i], 4, 1) == cnt + 1) { cnt++; lab[cnt] = substr(l[i], 7) }
                else if (l[i] ~ /^    +[^ ]/) { sub(/^ +/, "", l[i]); lab[cnt] = lab[cnt] " " l[i] }
                else break
            }
            if (cnt < 2) exit
            print q
            for (i = 1; i <= cnt; i++) printf "%d\t%s\n", i, lab[i]
        }'
}

# reply_text_check TEXT — prints empty, refused or ok (specs/006-popup-agent-actions/
# research.md R3). Runs under LC_ALL=C so the C1 range is the byte pair C2 80..9F
# (a lead byte never appears inside a character), the same in every locale.
# Malformed UTF-8 is refused: after deleting every well-formed sequence (RFC 3629:
# no overlongs, no surrogates, max U+10FFFF) any remaining high byte is invalid.
reply_text_check() {
    local LC_ALL=C t=$1 s rest x=0 c=$'[\x80-\xbf]'
    local valid=$'[\xc2-\xdf]'$c$'|\xe0[\xa0-\xbf]'$c$'|[\xe1-\xec\xee\xef]'$c$c
    valid+=$'|\xed[\x80-\x9f]'$c$'|\xf0[\x90-\xbf]'$c$c$'|[\xf1-\xf3]'$c$c$c$'|\xf4[\x80-\x8f]'$c$c
    shopt -q extglob && x=1 || shopt -s extglob
    rest=${t//@($valid)/}
    ((x)) || shopt -u extglob
    [[ $rest == *[$'\x80'-$'\xff']* ]] && { echo refused; return 0; }
    local c1=$'\xc2' first='[#?&@!]' last='[\\;]'
    [[ $t == *[[:cntrl:]]* || $t == *"$c1"[$'\x80'-$'\x9f']* ]] && { echo refused; return 0; }
    s=${t//[[:space:]]/}
    [[ -z $s ]] && { echo empty; return 0; }
    t=${t#"${t%%[![:space:]]*}"}
    t=${t%"${t##*[![:space:]]}"}
    [[ $t == / ]] && { echo refused; return 0; }  # Enter would run the slash menu's first item
    [[ $t == $first* || $t == *[[:space:]]@* || $t == *$last ]] && { echo refused; return 0; }
    echo ok
}

# claude_question_options — pane text on stdin; prints a verdict on line 1:
# single, tabs, multi, unreadable or none. For single only: line 2 is the
# question, then one "N<TAB>label" line per real option (the free-text row is
# the anchor, never output). Specs/007-popup-answer-question/research.md R3,
# rules 1 to 6. Every pattern is a whole-line match over literal multibyte
# strings under LC_ALL=C; trailing ASCII spaces are trimmed per line. Pure.
# Extension of rule 2 (gate L8): any bottom footer that holds "↑/↓ to navigate"
# but is neither the single-pick nor the multi-pick footer (e.g. the INSERT
# variant shown with the free-text row focused) is unreadable, not none.
claude_question_options() {
    strip_claude_tasklist | LC_ALL=C awk '
        function out(v) { print v; exit }
        { sub(/ +$/, ""); l[NR] = $0 }
        END {
            rule = "^(─)+( .* (─)+)?$"
            n = NR
            while (n > 0 && (l[n] ~ /^$/ || l[n] ~ rule || l[n] ~ /^(  |❯ )(●|◯) /)) {
                if (l[n] ~ /^❯ /) out("unreadable")
                n--
            }
            if (n == 0) out("none")
            e = l[n]
            if (index(e, "←/→ to switch") || index(e, "Tab/Arrow keys to navigate")) out("tabs")
            if (index(e, "Space to toggle") || e == "  ↑/↓ to navigate · Enter to confirm · Esc to cancel") out("multi")
            if (e != "  ↑/↓ to navigate · Enter to select · Esc to cancel") {
                if ((index(e, "Enter to select") && index(e, "Esc to cancel")) || index(e, "↑/↓ to navigate")) out("unreadable")
                out("none")
            }
            f = n - 1
            while (f > 0 && l[f] ~ /^$/) f--
            if (f < 1 || l[f] !~ /^    [0-9]\. Type something else$/) out("unreadable")
            k = substr(l[f], 5, 1)
            for (h = f - 1; h > 0 && l[h] !~ /^  Ask · [^ ]/; h--) ;
            if (h < 2 || l[h-1] !~ rule) out("unreadable")
            q = ""; cnt = 0; cur = 0
            for (i = h + 1; i < f; i++) {
                if (l[i] ~ /^  ❯ [0-9]\. [^ ]/ || l[i] ~ /^    [0-9]\. [^ ]/) {
                    d = (l[i] ~ /^  ❯/) ? 2 : 0  # "❯" is 3 bytes under LC_ALL=C, 1 column
                    if (d) cur++
                    if (substr(l[i], 5 + d, 1) != cnt + 1) out("unreadable")
                    cnt++
                    lab[cnt] = substr(l[i], 8 + d)
                } else if (cnt == 0 && l[i] ~ /^$/) {
                } else if (cnt == 0 && l[i] ~ /^  [^ ]/ && l[i] !~ /^  ❯/) {
                    q = (q == "" ? "" : q " ") substr(l[i], 3)
                } else if (cnt > 0 && l[i] ~ /^       +[^ ]/) {
                } else out("unreadable")
            }
            if (q == "" || cnt < 1 || cnt > 8 || k != cnt + 1 || cur != 1) out("unreadable")
            print "single"; print q
            for (i = 1; i <= cnt; i++) printf "%d\t%s\n", i, lab[i]
        }'
}
