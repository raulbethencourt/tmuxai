#!/usr/bin/env bash
# scripts/actions.sh VERB PANE_REF SEEN_FINGERPRINT CLIENT — popup agent actions
# (spec 006). Ends every run with exactly one `tmuxai: ...` outcome line on the
# invoking client (a successful `reply-check` shows none: it prints the project label
# on stdout, the reply's own line comes later), exits 0 and writes nothing to stderr. This file holds the
# argument contract and the checks every verb shares; the verbs themselves are
# added by the story tasks. Every value is a separate argument, never part of a
# shell string.

source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh" 2>/dev/null || exit 0

verb="${1-}" pane="${2-}" client="${4-}"

# outcome TEXT — the one line of this run, then stop.
outcome() {
    tmux display-message -c "$client" -l -d 4000 "tmuxai: $1" 2>/dev/null
    exit 0
}

# read_answer VAR CANCEL_TEXT — read one line into VAR; Ctrl-C (SIGINT, delivered by
# fzf's execute) while waiting is the same cancel as EOF: one outcome line, exit 0.
# Afterwards SIGINT is ignored for the rest of the run, so a confirmed send or stop
# is never cut half-way and never prints "cancelled". Returns read's status.
read_answer() {
    local rc
    trap "outcome '$2'" INT
    IFS= read -r "$1"; rc=$?
    trap '' INT
    return $rc
}

# common_checks — pane shape, pane facts, project label. Calls outcome on refusal.
common_checks() {
    local facts id in_mode synchronized command branch
    [[ $pane =~ ^%[0-9]+$ ]] || outcome 'refused: that pane is gone'
    facts=$(tmux display-message -p -t "$pane" \
        '#{pane_id}'$'\x1f''#{pane_in_mode}'$'\x1f''#{pane_synchronized}'$'\x1f''#{pane_current_command}'$'\x1f''#{pane_current_path}'$'\x1f''#{pane_pid}' \
        2>/dev/null) || outcome 'refused: that pane is gone'
    IFS=$'\x1f' read -r id in_mode synchronized command path pane_pid <<<"$facts"
    [ -n "$id" ] && [ "$id" = "$pane" ] || outcome 'refused: that pane is gone'

    project=''
    _tmuxai_project_branch_into project branch "$path"
    project=$(_tmuxai_sanitize_field "$project")
    : "${project:=that pane}"

    [ "$command" = claude ] \
        || outcome "refused: $project is not running Claude Code (actions are for Claude Code only)"
    [ "$in_mode" = 0 ] \
        || outcome "refused: $project is in copy mode; leave it and try again"
    [ "$synchronized" = 0 ] \
        || outcome "refused: $project has synchronized panes; keys would reach other panes too"
}

case "$verb" in
    reply | reply-check | approve | kill) ;;
    *) outcome "refused: unknown action" ;;
esac

common_checks

# approve — one literal `1` (never Enter, never the always-allow option) when
# the screen is a permission dialog unchanged since the popup last showed it.
# Capture matches list-agents.sh exactly (plain `capture-pane -p -t`).
approve() {
    local content kind fp
    content=$(tmux capture-pane -p -t "$pane" 2>/dev/null)
    kind=$(printf '%s' "$content" | claude_screen_kind)
    case "$kind" in
        permission) ;;
        question) outcome 'refused: only permission prompts can be approved from the popup' ;;
        *) outcome "refused: $project has no pending permission prompt" ;;
    esac
    fp=$(printf '%s' "$content" | pane_fingerprint)
    [[ ${3-} =~ ^[0-9]+$ && $fp = "$3" ]] \
        || outcome "refused: $project changed since the last refresh; nothing sent"
    tmux send-keys -t "$pane" -l 1 2>/dev/null \
        || outcome "failed: could not send keys to $project"
    outcome "approved once in $project"
}

# reply_screen_check — the pane must sit at an empty prompt, unchanged since the
# popup last showed it. Kind is judged on the escape-preserving capture (a dim-only
# suggestion counts as empty); the fingerprint stays on the plain capture.
reply_screen_check() {
    local kind fp
    kind=$(tmux capture-pane -e -p -t "$pane" 2>/dev/null | strip_prompt_suggestion | claude_screen_kind)
    case "$kind" in
        prompt) ;;
        permission) outcome "refused: $project has a permission prompt open; use M-a to approve or jump to it" ;;
        question) outcome "refused: $project has a question open; jump to it to answer" ;;
        *) outcome "refused: $project is not at an empty prompt (busy, draft text, or not in insert mode)" ;;
    esac
    fp=$(tmux capture-pane -p -t "$pane" 2>/dev/null | pane_fingerprint)
    [[ ${3-} =~ ^[0-9]+$ && $fp = "$3" ]] \
        || outcome "refused: $project changed since the last refresh; nothing sent"
}

# reply — one line read from the popup terminal, sent literally, then Enter.
reply() {
    local text
    reply_screen_check "$@"
    printf 'Reply to %s (empty cancels): ' "$project"
    read_answer text 'reply cancelled, nothing sent' || outcome 'reply cancelled, nothing sent'
    case $(reply_text_check "$text") in
        ok) ;;
        empty) outcome 'nothing sent (empty reply)' ;;
        *) outcome 'refused: the reply has characters Claude would not take as plain text (control keys, a leading / ! # ? & @, an @mention, or a trailing \ or ;)' ;;
    esac
    common_checks
    reply_screen_check "$@"
    tmux send-keys -t "$pane" -l -- "$text" 2>/dev/null \
        || outcome "failed: could not send keys to $project"
    tmux send-keys -t "$pane" Enter 2>/dev/null \
        || outcome "failed: the text reached $project but Enter was not sent; the text may remain in its input"
    outcome "reply submitted to $project"
}

# kill_resolve_id — prints the session id this pane shows, or nothing when it
# cannot be told: exact `claude attach <id>` process line first, a `claude agents`
# line is the agent view (refused), else spec 005's unambiguous title rule.
kill_resolve_id() {
    local lines id title rows rid rpath rtitle seen=' ' same=0 own=0
    lines=$(ps -o args= -p "$pane_pid" --ppid "$pane_pid" 2>/dev/null)
    id=$(printf '%s\n' "$lines" | claude_attach_id)
    [ -n "$id" ] && { printf '%s\n' "$id"; return; }
    printf '%s\n' "$lines" | claude_in_agent_view && return
    # The target's title comes from a direct query of that pane, so no row of the
    # bulk listing can change it, and it is known before any row is counted.
    title=$(tmux display-message -p -t "$pane" '#{pane_title}' 2>/dev/null | strip_status_glyph)
    title=$(_tmuxai_sanitize_field "$title")
    [ -n "$title" ] || return 0
    # The listing carries pane_current_path, which can hold a newline: a malformed
    # row (pane id not %N) or a repeated pane id means a forged row, so refuse.
    rows=$(tmux list-panes -a -F '#{pane_id}'$'\x1f''#{pane_current_path}'$'\x1f''#{pane_title}' 2>/dev/null)
    while IFS=$'\x1f' read -r rid rpath rtitle; do
        [[ $rid =~ ^%[0-9]+$ ]] && [[ $seen != *" $rid "* ]] || return 0
        seen+="$rid "
        rtitle=$(_tmuxai_sanitize_field "$(printf '%s\n' "$rtitle" | strip_status_glyph)")
        [ "$rpath" = "$path" ] && [ "$rtitle" = "$title" ] || continue
        same=$((same + 1))
        [ "$rid" = "$pane" ] && own=1
    done <<<"$rows"
    # The target's own row must be listed with this folder and title, and be the only such row.
    [ "$same" = 1 ] && [ "$own" = 1 ] || return 0
    timeout 10 claude agents --json --all 2>/dev/null | session_id_by_name_cwd "$title" "$path"
}

# kill — stop the Claude session the pane shows, after a y/N question.
kill_session() {
    local id name answer
    command -v claude >/dev/null 2>&1 || outcome 'failed: the claude command was not found'
    command -v jq >/dev/null 2>&1 || outcome 'failed: the jq command was not found'
    id=$(kill_resolve_id)
    [ -n "$id" ] \
        || outcome "refused: cannot tell which Claude session $project shows (agent view, or no single matching session); reattach it with claude attach to kill it"
    # "N" prefix tells a listed session with an empty name from an unlisted one.
    name=$(timeout 10 claude agents --json --all 2>/dev/null \
        | jq -r --arg i "$id" 'first(.[] | select(.id == $i) | "N" + (.name // "")) // empty' 2>/dev/null)
    [ -n "$name" ] || outcome "refused: $project's session is not in Claude's session list"
    name=$(_tmuxai_sanitize_field "${name#N}")
    : "${name:=(unnamed session)}"
    printf 'Stop Claude session "%s" in %s? Every pane showing it stops too. [y/N] ' "$name" "$project"
    read_answer answer 'kill cancelled, nothing stopped' || answer=''
    answer=${answer,,}; answer=${answer//[[:space:]]/}
    [ "$answer" = y ] || [ "$answer" = yes ] || outcome 'kill cancelled, nothing stopped'
    common_checks
    [ "$(kill_resolve_id)" = "$id" ] || outcome "refused: $project no longer shows the same Claude session"
    printf 'stopping…\n'
    timeout 10 claude stop "$id" >/dev/null 2>&1 \
        || outcome "failed: could not stop \"$name\" (it may have already ended)"
    outcome "stopped \"$name\" in $project; resume with: claude attach $id"
}

[ "$verb" = approve ] && approve "$@"
[ "$verb" = reply ] && reply "$@"
[ "$verb" = reply-check ] && { reply_screen_check "$@"; printf '%s\n' "$project"; }
[ "$verb" = kill ] && kill_session
exit 0
