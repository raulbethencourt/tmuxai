#!/usr/bin/env bash
# scripts/reply-mode.sh start PANE FP CLIENT | key CLIENT — the popup's inline reply box
# (spec 006). fzf's query line becomes the reply entry: Alt+R runs `start`, the leave
# keys (Enter, Esc, Ctrl-C, Ctrl-Q, Ctrl-D, double-click) run `key`. Both run as fzf
# transforms: stdout is a list of fzf actions, nothing goes to stderr, exit is always 0.
# The target is locked in $TMUXAI_STATE_DIR/reply (pane, fingerprint, reply prompt, then
# the saved query) when the entry opens; it is the only source of pane and fingerprint
# at Enter. Mode: state file + prompt equal to the stored one = reply; no state file +
# search enabled = normal; anything else = lost, which fails closed (nothing sent).
# Does not source lib.sh: it runs on every leave key.

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# Must equal popup.sh's --prompt (pinned by tests/cases/popup-reply-bindings.sh).
normal_prompt='󰀘  '
reply_prompt='❯ '
state="${TMUXAI_STATE_DIR:-}/reply"
[ -d "${TMUXAI_STATE_DIR:-}" ] || state=''
client="${4-}"
[ "${1-}" = key ] && client="${2-}"

cancel_line() {
    tmux display-message -c "$client" -l -d 4000 'tmuxai: reply cancelled, nothing sent' 2>/dev/null
}

# leave [SAVED] — fzf actions that restore the normal prompt and search (and the saved filter).
leave() {
    printf 'clear-query+enable-search+change-prompt(%s)' "$normal_prompt"
    [ $# -gt 0 ] && printf '+change-query:%s' "$1"
}

start() {
    local pane=${1-} fp=${2-} project
    [ -n "$state" ] && [ ! -e "$state" ] && [ "${FZF_INPUT_STATE-}" = enabled ] || return 0
    "$here/focus-guard.sh" check "$pane" || return 0
    project=$("$here/actions.sh" reply-check "$pane" "$fp" "$client" 2>/dev/null)
    [ -n "$project" ] || return 0
    if printf '%s\n%s\n%s\n%s' "$pane" "$fp" "$reply_prompt" "${FZF_QUERY-}" 2>/dev/null >"$state.tmp" \
        && mv -f "$state.tmp" "$state" 2>/dev/null; then
        printf 'disable-search+clear-query+change-prompt:%s' "$reply_prompt"
    else
        rm -f "$state.tmp" 2>/dev/null
        cancel_line
    fi
}

key() {
    local pane fp prompt saved mode=normal
    if [ -n "$state" ] && [ -e "$state" ]; then
        { read -r pane; read -r fp; IFS= read -r prompt; } <"$state" 2>/dev/null
        saved=$(tail -n +4 "$state" 2>/dev/null; printf x); saved=${saved%x}
        if [ "$prompt" = "${FZF_PROMPT-}" ] && [ "$prompt" != "$normal_prompt" ]; then mode=reply; else mode=lost; fi
    elif [ "${FZF_INPUT_STATE-}" != enabled ]; then
        mode=lost
    fi

    case $mode in
    normal)
        case ${FZF_KEY-} in
            enter | double-click) printf accept ;;
            esc | ctrl-c | ctrl-q) printf abort ;;
            ctrl-d) printf delete-char/eof ;;
        esac ;;
    lost)
        rm -f "$state" 2>/dev/null
        cancel_line
        if [ "${FZF_KEY-}" = ctrl-q ]; then printf abort; else leave; fi ;;
    reply)
        case ${FZF_KEY-} in
        enter)
            # N2: a state file that cannot be removed would leave the popup stuck in reply mode.
            rm -f "$state" 2>/dev/null
            if [ -e "$state" ]; then cancel_line; leave; return 0; fi
            [ -n "${FZF_QUERY//[[:space:]]/}" ] || { leave "$saved"; return 0; }
            # LF -> CR: `read` would keep only the first line; the CR makes reply_text_check refuse the whole reply.
            "$here/actions.sh" reply "$pane" "$fp" "$client" <<<"${FZF_QUERY//$'\n'/$'\r'}" >/dev/null 2>&1
            leave "$saved" ;;
        esc | ctrl-c)
            rm -f "$state" 2>/dev/null
            leave "$saved" ;;
        ctrl-q)
            rm -f "$state" 2>/dev/null
            printf abort ;;
        ctrl-d) printf delete-char ;;
        esac ;;
    esac
}

case ${1-} in
    start) shift; start "$@" ;;
    key) key ;;
esac
exit 0
