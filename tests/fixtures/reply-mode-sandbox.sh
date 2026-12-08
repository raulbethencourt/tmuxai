#!/usr/bin/env bash
# tests/fixtures/reply-mode-sandbox.sh — sandbox for scripts/reply-mode.sh cases
# (inline reply box, spec 006 fix). Sourced by cases; not itself a case. Needs
# $repo_root (tests/run.sh). Builds on actions-sandbox.sh (not edited): the same
# stub tmux/ps/claude, the same `env -i` isolation, the same EXIT-trap cleanup, so
# the user's tmux server is never reached. Call rm_setup inside actual().
#
# Probe (fzf 0.74.2, tmux 3.7b): a transform child sees FZF_PROMPT byte for byte
# as set by --prompt / change-prompt, and FZF_INPUT_STATE = enabled | disabled
# (disabled after disable-search). With no state file, reply-mode.sh decides
# normal (enabled) versus lost (disabled) by FZF_INPUT_STATE, never by prompt bytes.
#
# Setup / run:
#   rm_setup                 as_setup + $AS_SB/state; FZF defaults (normal prompt, enabled)
#   rm_no_state_dir          the next runs get no TMUXAI_STATE_DIR
#   rm_mark REF              focus-guard.sh mark REF in the sandbox state dir
#   rm_fzf KEY QUERY PROMPT [INPUT_STATE]
#                            FZF_KEY / FZF_QUERY / FZF_PROMPT / FZF_INPUT_STATE of the next
#                            rm_run (QUERY may hold any bytes). INPUT_STATE defaults to
#                            enabled for the normal prompt, disabled otherwise.
#   rm_capture_n N FILE      capture answer for call N (stub rule: capture.N, else capture.1)
#   rm_run ARGS              runs scripts/reply-mode.sh; sets RM_RC
#   rm_start QUERY [FIXTURE] capture FIXTURE (default claude-idle-prompt.txt), mark %1,
#                            run `start %1 <fingerprint> /dev/pts/9` as Alt+R would
#   rm_send QUERY            run `key /dev/pts/9` as Enter in reply mode with QUERY
#   rm_key KEY QUERY PROMPT [INPUT_STATE]   rm_fzf + `key /dev/pts/9`
#   rm_clear_calls           empties the recorded tmux calls (call counters persist)
# Read:
#   rm_ncalls                number of recorded tmux calls
#   rm_stdout                stdout in brackets, so trailing spaces show
#   rm_state                 the state file (query part in brackets) or state=none
#   rm_summary               outcomes, send-keys, stderr, exit, stdout, state=present|none
#   rm_exp STDOUT SENDKEYS STATE [LINE...]   the matching expected summary; LINEs are
#                            outcome texts without "tmuxai: "
# Constants: RM_NORMAL, RM_REPLY, RM_CANCEL, RM_LEAVE_PRE, rm_leave QUERY, RM_RESET.

source "$repo_root/tests/fixtures/actions-sandbox.sh"

RM_NORMAL='󰀘  '
RM_REPLY='Reply to myproj> '
RM_CANCEL='reply cancelled, nothing sent'
RM_RESET="clear-query+enable-search+change-prompt(${RM_NORMAL})"
rm_leave() { printf '%s+change-query:%s' "$RM_RESET" "$1"; }

rm_setup() {
    as_setup || return 1
    mkdir -p "$AS_SB/state"
    RM_NOSTATE=0; RM_RC=''
    rm_fzf '' '' "$RM_NORMAL"
}

rm_no_state_dir() { RM_NOSTATE=1; }
rm_mark() { env -i PATH=/usr/bin:/bin TMUXAI_STATE_DIR="$AS_SB/state" bash "$repo_root/scripts/focus-guard.sh" mark "$1"; }
rm_capture_n() { cp "$2" "$AS_SB/capture.$1"; }
rm_clear_calls() { : >"$AS_SB/tmux.calls"; }
rm_ncalls() { grep -c . "$AS_SB/tmux.calls"; }

rm_fzf() {
    RM_KEY=$1; RM_QUERY=$2; RM_PROMPT=$3
    if [ -n "${4-}" ]; then RM_ISTATE=$4
    elif [ "$3" = "$RM_NORMAL" ]; then RM_ISTATE=enabled
    else RM_ISTATE=disabled; fi
}

rm_run() {
    local -a e=(LC_ALL=C.UTF-8 "PATH=$AS_SB/bin:/usr/bin:/bin" "HOME=$AS_SB/tmp" "TMUX_TMPDIR=$AS_SB/tmp"
        "AS_SB=$AS_SB" "FZF_KEY=$RM_KEY" "FZF_QUERY=$RM_QUERY" "FZF_PROMPT=$RM_PROMPT" "FZF_INPUT_STATE=$RM_ISTATE")
    [ "$RM_NOSTATE" = 1 ] || e+=("TMUXAI_STATE_DIR=$AS_SB/state")
    env -i "${e[@]}" bash "$repo_root/scripts/reply-mode.sh" "$@" \
        </dev/null >"$AS_SB/stdout" 2>"$AS_SB/stderr"
    RM_RC=$?
}

rm_start() {
    local fix="$repo_root/tests/fixtures/${2:-claude-idle-prompt.txt}"
    as_capture "$fix"
    rm_mark %1
    rm_fzf alt-r "$1" "$RM_NORMAL"
    rm_run start %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
}

rm_key() { rm_fzf "$1" "$2" "$3" "${4-}"; rm_run key /dev/pts/9; }
rm_send() { rm_key enter "$1" "$RM_REPLY"; }

rm_stdout() { printf '[%s]\n' "$(cat "$AS_SB/stdout")"; }

rm_state() {
    local f=$AS_SB/state/reply rest
    [ -f "$f" ] || { echo state=none; return; }
    printf 'pane=%s\nfp=%s\nprompt=[%s]\n' "$(sed -n 1p "$f")" "$(sed -n 2p "$f")" "$(sed -n 3p "$f")"
    rest=$(tail -n +4 "$f"; printf x)
    printf 'query=[%s]\n' "${rest%x}"
}

rm_summary() {
    as_outcomes
    printf 'send-keys=%s\n' "$(as_sent | grep -c .)"
    if [ -s "$AS_SB/stderr" ]; then echo 'stderr=non-empty'; else echo 'stderr=empty'; fi
    printf 'exit=%s\n' "$RM_RC"
    rm_stdout
    if [ -f "$AS_SB/state/reply" ]; then echo 'state=present'; else echo 'state=none'; fi
}

rm_exp() {
    local out=$1 sk=$2 st=$3 l; shift 3
    for l in "$@"; do printf 'outcome client=/dev/pts/9 literal=yes: tmuxai: %s\n' "$l"; done
    printf 'send-keys=%s\nstderr=empty\nexit=0\n[%s]\nstate=%s\n' "$sk" "$out" "$st"
}
