#!/usr/bin/env bash
# tests/fixtures/actions-sandbox.sh — shared sandbox for scripts/actions.sh cases
# (spec 006). Sourced by cases; not itself a case. Needs $repo_root (set by
# tests/run.sh) and a real jq. Modelled on claude-restore/harness.sh and the fake
# tmux of claude-hook-reader-helpers.sh, edited in neither.
#
# Isolation: actions.sh runs under `env -i` with PATH="$sb/bin:/usr/bin:/bin" and
# TMUX_TMPDIR in the sandbox. Stub tmux, ps and claude shadow the real ones, so
# the user's tmux server, process table and Claude sessions are never reached.
# Cleanup: as_setup installs an EXIT trap, so call it inside the case's actual()
# (run.sh calls actual in a $(...) subshell); the sandbox goes away even on failure.
#
# Typical case:
#   source "$repo_root/tests/fixtures/actions-sandbox.sh"
#   actual() {
#       as_setup
#       as_facts cmd=pi                    # override defaults for pane-facts call 1+
#       as_run reply %1 12345 /dev/pts/9   # VERB PANE_REF SEEN_FP CLIENT
#       as_summary
#   }
#
# Setup functions (all after as_setup, before as_run):
#   as_facts K=V...        pane facts, served from call 1 on. Keys (defaults):
#                          id (%1) pid (4242) in_mode (0) sync (0) cmd (claude)
#                          path ($AS_SB/work/myproj; created) title (a title)
#                          fail=1 -> display-message exits 1 with no output (pane gone)
#   as_facts_then K=V...   same, but only from facts call 2 on (starts from call 1's values)
#                          A "facts call" is any `display-message -p` whose format
#                          contains #{pane_id}; the stub renders the format itself
#                          (#{pane_id} #{pane_pid} #{pane_in_mode} #{pane_synchronized}
#                          #{pane_current_command} #{pane_current_path} #{pane_title}),
#                          so any field order or separator in actions.sh works.
#                          A `display-message -p` without #{pane_id} (e.g. only
#                          #{pane_current_path}) is rendered from facts call 1 too.
#   as_capture FILE        capture-pane -p answer from call 1 on
#   as_capture_then FILE   capture-pane answer from call 2 on (screen changes)
#   as_capture_esc FILE    answer to an escape-preserving `capture-pane -e ...` from
#   as_capture_esc_then FILE   call 1 / call 2 on (counted apart from plain calls).
#                          Without one, a `-e` call is served the plain capture file
#                          of the same call number, so plain-only cases need nothing.
#   as_pane_row ID PATH TITLE  one `list-panes -a` row; the stub renders the -F format
#                          (#{pane_id} #{pane_current_path} #{pane_title}, plus the
#                          facts keys as in as_facts) per row
#   as_agents FILE         `claude agents --json --all` answer (call 1 on);
#                          "@WORKDIR@" in FILE is replaced by the facts path
#   as_agents_then FILE    answer from claude-agents call 2 on (resolved id moves)
#   as_agents_fail         `claude agents ...` exits 1
#   as_ps TEXT             `ps -o args= ...` output (one process line per line)
#   as_ps_then TEXT        ps answer from ps call 2 on (resolved id moves)
#   as_sessions ID NAME... agents answer built from pairs, cwd = the facts path
#   as_kill_report         summary for kill cases (no ps count; see its comment)
#   as_stop_rc N           exit status of `claude stop ID` (default 0)
#   as_no_claude           no claude on PATH at all
#   as_sendkeys_fail N...  the Nth send-keys call(s) (1-based) exit 1
#   as_stdin TEXT          stdin of actions.sh (printf %s; use $'..\n' for newline).
#                          Unset = /dev/null (immediate EOF).
#
# Run and read:
#   as_run VERB PANE_REF SEEN CLIENT   runs scripts/actions.sh; sets AS_RC
#   as_calls tmux|ps|claude            recorded calls, one per line, args as [a] [b] ...
#   as_sent                            the send-keys calls only (tmux)
#   as_stdout / as_stderr              what actions.sh printed
#   as_outcomes                        one line per `display-message -c CLIENT -l ...`:
#                                      "outcome client=<c> literal=<yes|no>: <last arg>"
#   as_summary                         canonical report: outcomes, #send-keys, #claude
#                                      stop calls, #ps calls, stderr empty/non-empty,
#                                      exit status. Cases expect it via as_expected_refusal.
#   as_expected_refusal LINE [CLIENT]  the summary a refusal that sent and stopped
#                                      nothing must produce (LINE without "tmuxai: ").
#   AS_PROJECT                         label the outcome lines use for the default path

AS_PROJECT=myproj

as_setup() {
    [ -z "${AS_SB-}" ] || rm -rf "$AS_SB"   # a case may call as_setup once per verb
    AS_SB=$(mktemp -d) || return 1
    trap 'rm -rf "$AS_SB"' EXIT
    mkdir -p "$AS_SB/bin" "$AS_SB/work/$AS_PROJECT" "$AS_SB/tmp"
    : >"$AS_SB/tmux.calls"; : >"$AS_SB/ps.calls"; : >"$AS_SB/claude.calls"
    AS_RC=''; AS_STDIN_SET=0
    _as_write_facts "$AS_SB/facts.1" id=%1 pid=4242 in_mode=0 sync=0 cmd=claude \
        "path=$AS_SB/work/$AS_PROJECT" "title=a title"
    : >"$AS_SB/panes"
    _as_stubs
}

# _as_write_facts FILE K=V... (rewrites FILE, later keys win)
_as_write_facts() {
    local f=$1 kv k; shift
    for kv in "$@"; do
        k=${kv%%=*}
        [ -f "$f" ] && sed -i "/^$k=/d" "$f"
        printf '%s\n' "$kv" >>"$f"
    done
}
as_facts()      { _as_write_facts "$AS_SB/facts.1" "$@"; }
as_facts_then() { cp "$AS_SB/facts.1" "$AS_SB/facts.2"; _as_write_facts "$AS_SB/facts.2" "$@"; }
as_capture()      { cp "$1" "$AS_SB/capture.1"; }
as_capture_then() { cp "$1" "$AS_SB/capture.2"; }
as_capture_esc()      { cp "$1" "$AS_SB/captureE.1"; }
as_capture_esc_then() { cp "$1" "$AS_SB/captureE.2"; }
as_pane_row()     { printf '%s\x1f%s\x1f%s\n' "$1" "$2" "$3" >>"$AS_SB/panes"; }
as_agents()       { cp "$1" "$AS_SB/agents.1"; }
as_agents_then()  { cp "$1" "$AS_SB/agents.2"; }
as_agents_fail()  { : >"$AS_SB/agents.fail"; }
as_ps()           { printf '%s\n' "$1" >"$AS_SB/ps.out"; }
as_ps_then()      { printf '%s\n' "$1" >"$AS_SB/ps.out.2"; }   # ps answer from call 2 on
# as_sessions ID NAME [ID NAME ...]  agents answer: one session per pair, cwd = facts path
as_sessions() {
    local first=1 out='['
    while [ $# -ge 2 ]; do
        [ "$first" = 1 ] || out+=','
        first=0
        out+=$(printf '{"id":"%s","name":"%s","cwd":"@WORKDIR@","state":"idle","kind":"interactive"}' "$1" "$2")
        shift 2
    done
    printf '%s]\n' "$out" >"$AS_SB/agents.1"
}
as_stop_rc()      { printf '%s\n' "$1" >"$AS_SB/stop.rc"; }
as_no_claude()    { rm -f "$AS_SB/bin/claude"; : >"$AS_SB/no-claude"; }
as_sendkeys_fail(){ printf '%s\n' "$@" >"$AS_SB/sendkeys.fail"; }
as_stdin()        { printf '%s' "$1" >"$AS_SB/stdin"; AS_STDIN_SET=1; }

_as_stubs() {
    local b="$AS_SB/bin"
    cat >"$b/tmux" <<'STUB'
#!/usr/bin/env bash
sb=${AS_SB:?}
{ printf '%s\x1f' "$@"; printf '\n'; } >>"$sb/tmux.calls"
# bump NAME -> prints the 1-based call number
bump() { local n=0; [ -f "$sb/n.$1" ] && n=$(<"$sb/n.$1"); n=$((n+1)); printf '%s' "$n" >"$sb/n.$1"; printf '%s' "$n"; }
# pick PREFIX N -> the file PREFIX.N if present, else PREFIX.1
pick() { if [ -f "$sb/$1.$2" ]; then printf '%s' "$sb/$1.$2"; else printf '%s' "$sb/$1.1"; fi; }
# render FORMAT FACTSFILE
render() {
    local out=$1 id='' pid='' im='' sy='' cmd='' path='' title='' kv
    while IFS= read -r kv; do
        case $kv in id=*) id=${kv#*=};; pid=*) pid=${kv#*=};; in_mode=*) im=${kv#*=};;
            sync=*) sy=${kv#*=};; cmd=*) cmd=${kv#*=};; path=*) path=${kv#*=};; title=*) title=${kv#*=};; esac
    done <"$2"
    out=${out//'#{pane_id}'/$id}; out=${out//'#{pane_pid}'/$pid}
    out=${out//'#{pane_in_mode}'/$im}; out=${out//'#{pane_synchronized}'/$sy}
    out=${out//'#{pane_current_command}'/$cmd}; out=${out//'#{pane_current_path}'/$path}
    out=${out//'#{pane_title}'/$title}
    printf '%s\n' "$out"
}
case "${1-}" in
display-message)
    printp=0; for a in "$@"; do [ "$a" = -p ] && printp=1; done
    fmt=${*: -1}
    if [ "$printp" = 1 ]; then
        if [[ $fmt == *'#{pane_id}'* ]]; then n=$(bump facts); else n=1; fi
        f=$(pick facts "$n")
        grep -q '^fail=1' "$f" && exit 1
        render "$fmt" "$f"
    fi ;;
capture-pane)
    esc=0; for a in "$@"; do case $a in -*e*) [[ $a == -[a-zA-Z]* ]] && esc=1;; esac; done
    if [ "$esc" = 1 ]; then
        n=$(bump captureE); f=$(pick captureE "$n")
        [ -f "$f" ] || f=$(pick capture "$n")
    else
        n=$(bump capture); f=$(pick capture "$n")
    fi
    [ -f "$f" ] && cat "$f" ;;
list-panes)
    fmt=${*: -1}; tmp=$sb/row.facts
    while IFS=$'\x1f' read -r id path title; do
        printf 'id=%s\npath=%s\ntitle=%s\n' "$id" "$path" "$title" >"$tmp"
        render "$fmt" "$tmp"
    done <"$sb/panes" ;;
send-keys)
    n=$(bump sendkeys)
    if [ -f "$sb/sendkeys.fail" ] && grep -qx "$n" "$sb/sendkeys.fail"; then exit 1; fi ;;
esac
exit 0
STUB
    cat >"$b/ps" <<'STUB'
#!/usr/bin/env bash
{ printf '%s\x1f' "$@"; printf '\n'; } >>"${AS_SB:?}/ps.calls"
n=$(grep -c . "$AS_SB/ps.calls"); f=$AS_SB/ps.out
[ -f "$AS_SB/ps.out.$n" ] && f=$AS_SB/ps.out.$n
[ -f "$f" ] && cat "$f"
exit 0
STUB
    cat >"$b/claude" <<'STUB'
#!/usr/bin/env bash
sb=${AS_SB:?}
{ printf '%s\x1f' "$@"; printf '\n'; } >>"$sb/claude.calls"
case "${1-}" in
agents)
    n=0; [ -f "$sb/n.agents" ] && n=$(<"$sb/n.agents"); n=$((n+1)); printf '%s' "$n" >"$sb/n.agents"
    [ -f "$sb/agents.fail" ] && exit 1
    f=$sb/agents.1; [ -f "$sb/agents.$n" ] && f=$sb/agents.$n
    [ -f "$f" ] || exit 1
    wd=$(sed -n 's/^path=//p' "$sb/facts.1")
    sed "s|@WORKDIR@|$wd|g" "$f" ;;
stop)
    rc=0; [ -f "$sb/stop.rc" ] && rc=$(<"$sb/stop.rc"); exit "$rc" ;;
esac
exit 0
STUB
    chmod +x "$b/tmux" "$b/ps" "$b/claude"
}

as_run() {
    local in=/dev/null
    [ "$AS_STDIN_SET" = 1 ] && in="$AS_SB/stdin"
    # LC_ALL is C.UTF-8 as in harness.sh; AS_SB is passed so the stubs find their state.
    env -i LC_ALL=C.UTF-8 PATH="$AS_SB/bin:/usr/bin:/bin" HOME="$AS_SB/tmp" TMUX_TMPDIR="$AS_SB/tmp" \
        AS_SB="$AS_SB" bash "$repo_root/scripts/actions.sh" "$@" \
        <"$in" >"$AS_SB/stdout" 2>"$AS_SB/stderr"
    AS_RC=$?
}

as_calls()  { sed 's/\x1f$//; s/\x1f/] [/g; s/^/[/; s/$/]/' "$AS_SB/$1.calls"; }
as_sent()   { as_calls tmux | grep '^\[send-keys\]'; true; }
as_stdout() { cat "$AS_SB/stdout"; }
as_stderr() { cat "$AS_SB/stderr"; }

as_outcomes() {
    local line a client lit last
    local -a args
    while IFS= read -r line; do
        IFS=$'\x1f' read -ra args <<<"$line"
        [ "${args[0]-}" = display-message ] || continue
        client=''; lit=no; last=${args[${#args[@]}-1]}
        local i=1 has_c=0
        for ((i = 1; i < ${#args[@]}; i++)); do
            [ "${args[i]}" = -c ] && { has_c=1; client=${args[i+1]-}; }
            [ "${args[i]}" = -l ] && lit=yes
        done
        [ "$has_c" = 1 ] && printf 'outcome client=%s literal=%s: %s\n' "$client" "$lit" "$last"
    done <"$AS_SB/tmux.calls"
}

as_summary() {
    as_outcomes
    printf 'send-keys=%s\n' "$(as_sent | grep -c .)"
    printf 'claude-stop=%s\n' "$(as_calls claude | grep -c '^\[stop\]')"
    printf 'ps=%s\n' "$(as_calls ps | grep -c .)"
    if [ -s "$AS_SB/stderr" ]; then echo 'stderr=non-empty'; else echo 'stderr=empty'; fi
    printf 'exit=%s\n' "$AS_RC"
}

# as_kill_report — what a kill run did, without pinning how many ps/agents calls it made:
# outcomes, send-keys count, the claude stop calls, whether the question and
# "stopping…" reached the terminal (question text trimmed), raw ESC bytes in stdout,
# stderr, exit.
as_kill_report() {
    as_outcomes
    printf 'send-keys=%s\n' "$(as_sent | grep -c .)"
    printf 'claude-stop=%s\n' "$(as_calls claude | grep -c '^\[stop\]')"
    as_calls claude | grep '^\[stop\]'
    printf 'question: %s\n' "$(as_stdout | grep -a -o 'Stop Claude session .*\[y/N\]' | head -1)"
    printf 'stopping=%s\n' "$(as_stdout | grep -a -c 'stopping…')"
    printf 'esc-in-stdout=%s\n' "$(as_stdout | grep -a -c $'\033')"
    if [ -s "$AS_SB/stderr" ]; then echo 'stderr=non-empty'; else echo 'stderr=empty'; fi
    printf 'exit=%s\n' "$AS_RC"
}

# as_expected_refusal LINE [CLIENT] — the summary of a run that ends in exactly
# one outcome line and does nothing else (no key, no stop, no ps, no stderr).
as_expected_refusal() {
    printf 'outcome client=%s literal=yes: tmuxai: %s\n' "${2:-/dev/pts/9}" "$1"
    printf 'send-keys=0\nclaude-stop=0\nps=0\nstderr=empty\nexit=0\n'
}
