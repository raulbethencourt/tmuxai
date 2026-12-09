#!/usr/bin/env bash
# scripts/actions.sh VERB PANE_REF SEEN_FINGERPRINT CLIENT — popup agent actions
# (spec 006; spec 007 adds `answer`). Ends every run with exactly one `tmuxai: ...` outcome line on the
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
    reply | reply-check | approve | kill | answer) ;;
    *) outcome "refused: unknown action" ;;
esac

common_checks

# approve — one literal digit (never Enter) when the screen is a permission dialog unchanged
# since the popup last showed it. Without a terminal or fzf: option 1, "approved once". With
# both: the prompt's own options (always-allow included) are picked in fzf, cursor on 1, and
# every check reruns after the pick. Capture matches list-agents.sh exactly (plain `capture-pane -p -t`).
approve_screen_check() {
    local content kind fp n label
    content=$(tmux capture-pane -p -t "$pane" 2>/dev/null)
    fp=$(printf '%s' "$content" | pane_fingerprint)
    [ -z "${recheck-}" ] || [[ ${3-} =~ ^[0-9]+$ && $fp = "$3" ]] \
        || outcome "refused: $project changed since the last refresh; nothing sent"
    kind=$(printf '%s' "$content" | claude_screen_kind)
    case "$kind" in
        permission) ;;
        question) outcome 'refused: only permission prompts can be approved from the popup' ;;
        *) outcome "refused: $project has no pending permission prompt" ;;
    esac
    [[ ${3-} =~ ^[0-9]+$ && $fp = "$3" ]] \
        || outcome "refused: $project changed since the last refresh; nothing sent"
    ans_question='' ans_labels=()
    {
        IFS= read -r ans_question
        while IFS=$'\t' read -r n label; do ans_labels+=("$(_tmuxai_sanitize_field "$label")"); done
    } < <(printf '%s' "$content" | claude_permission_options)
    ans_question=$(_tmuxai_sanitize_field "$ans_question")
}

approve() {
    local pick=1 label=''
    approve_screen_check "$@"
    if [ -t 0 ] && command -v fzf >/dev/null 2>&1 && [ "${#ans_labels[@]}" -ge 2 ]; then
        answer_pick_fzf Approve 'approval cancelled, nothing sent'
        common_checks
        recheck=1; approve_screen_check "$@"
        [ "$pick" -le "${#ans_labels[@]}" ] \
            || outcome 'refused: that is not one of the listed option numbers; nothing sent'
        label=${ans_labels[pick-1]}
    fi
    tmux send-keys -t "$pane" -l "$pick" 2>/dev/null \
        || outcome "failed: could not send keys to $project"
    [ "$pick" = 1 ] && outcome "approved once in $project"
    outcome "sent option $pick \"$label\" to $project"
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
        *) outcome 'refused: the reply has characters Claude would not take as plain text (control keys, a leading ! # ? & @, an @mention, or a trailing \ or ;)' ;;
    esac
    common_checks
    reply_screen_check "$@"
    tmux send-keys -t "$pane" -l -- "$text" 2>/dev/null \
        || outcome "failed: could not send keys to $project"
    tmux send-keys -t "$pane" Enter 2>/dev/null \
        || outcome "failed: the text reached $project but Enter was not sent; the text may remain in its input"
    outcome "reply submitted to $project"
}

# answer_screen_check — the pane must show a readable single-pick question, unchanged
# since the popup last showed it. Sets ans_question and ans_labels (index = option number - 1).
# Fingerprint first, then kind (research R6).
answer_screen_check() {
    local content fp verdict n label
    content=$(tmux capture-pane -p -t "$pane" 2>/dev/null)
    fp=$(printf '%s' "$content" | pane_fingerprint)
    [[ ${3-} =~ ^[0-9]+$ && $fp = "$3" ]] \
        || outcome "refused: $project changed since the last refresh; nothing sent"
    [ "$(printf '%s' "$content" | claude_screen_kind)" != permission ] \
        || outcome "refused: $project has a permission prompt open, not a question; use M-a to approve or jump to it"
    ans_question='' ans_labels=()
    {
        IFS= read -r verdict
        case $verdict in
            single) ;;
            tabs) outcome "refused: $project's question has several parts; answer it in the pane" ;;
            multi) outcome "refused: $project's question allows several picks; answer it in the pane" ;;
            none) outcome "refused: $project has no question to answer" ;;
            *) outcome "refused: could not read $project's question without doubt; answer it in the pane" ;;
        esac
        IFS= read -r ans_question
        while IFS=$'\t' read -r n label; do ans_labels+=("$(_tmuxai_sanitize_field "$label")"); done
    } < <(printf '%s' "$content" | claude_question_options)
    ans_question=$(_tmuxai_sanitize_field "$ans_question")
    [ "${#ans_labels[@]}" -ge 1 ] \
        || outcome "refused: could not read $project's question without doubt; answer it in the pane"
}

# answer — one option number, sent as one literal digit (no Enter). On a terminal with fzf the
# options are picked in fzf (digit keys jump and accept, Esc cancels); otherwise the list is
# printed and the number typed. Either way the pick goes through the same checks.
answer_pick_fzf() {
    local i binds='' line verb=${1:-Answer} cancel=${2:-answer cancelled, nothing sent}
    for i in "${!ans_labels[@]}"; do
        (( i < 9 )) && binds+="${binds:+,}$((i + 1)):pos($((i + 1)))+accept"
    done
    trap 'outcome "$cancel"' INT
    line=$(for i in "${!ans_labels[@]}"; do printf '%d. %s\n' $((i + 1)) "${ans_labels[i]}"; done \
        | fzf --disabled --no-sort --layout=reverse --height=100% --no-info \
            --border=rounded --padding=1,3 --margin=1,2 \
            --header="$ans_question" --prompt="$verb $project ❯ " \
            --footer="1-${#ans_labels[@]} or ↑/↓ Enter · Esc cancels" --bind="$binds") \
        || outcome "$cancel"
    trap '' INT
    pick=${line%%.*}
}

answer() {
    local pick i count
    answer_screen_check "$@"
    count=${#ans_labels[@]}
    if [ -t 0 ] && command -v fzf >/dev/null 2>&1; then
        answer_pick_fzf
    else
        printf '%s\n\n' "$ans_question"
        for i in "${!ans_labels[@]}"; do printf '  %d. %s\n' $((i + 1)) "${ans_labels[i]}"; done
        printf 'Pick an option for %s, 1-%d (empty cancels): ' "$project" "$count"
        read_answer pick 'answer cancelled, nothing sent' || outcome 'answer cancelled, nothing sent'
    fi
    pick=${pick//[[:space:]]/}
    [ -n "$pick" ] || outcome 'answer cancelled, nothing sent'
    [[ $pick =~ ^[123456789]$ ]] && [ "$pick" -le "$count" ] \
        || outcome 'refused: that is not one of the listed option numbers; nothing sent'
    common_checks
    answer_screen_check "$@"
    [ "$pick" -le "${#ans_labels[@]}" ] \
        || outcome 'refused: that is not one of the listed option numbers; nothing sent'
    tmux send-keys -t "$pane" -l "$pick" 2>/dev/null \
        || outcome "failed: could not send keys to $project"
    outcome "sent option $pick \"${ans_labels[pick-1]}\" to $project"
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
[ "$verb" = answer ] && answer "$@"
exit 0
