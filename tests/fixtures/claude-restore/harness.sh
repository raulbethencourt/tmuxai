#!/usr/bin/env bash
# Harness for claude-restore-*.sh cases: runs scripts/claude-resume.sh in a
# sandbox (stub tmux + claude on PATH, throwaway HOME) and prints what it
# exec'd, with the sandbox workdir shown as @WORKDIR@. Never touches the real
# tmux server, resurrect dir or claude binary.
#
# cr_run LAST AGENTS [MODE]
#   LAST   fixture file name under this dir, or "" for no save file
#   AGENTS fixture file name, or FAIL (claude agents --json exits 1)
#   MODE   default | opt-tilde | opt-home | xdg
#   PIDX   pane index the stub tmux reports (default 1)
#   CR_WORK_NAME (env) sandbox folder name, default "workdir" (no space: resurrect
#   escapes spaces in saved paths, which claude-resume.sh does not match)
cr_fx="$repo_root/tests/fixtures/claude-restore"

cr_run() {
    local last=$1 agents=$2 mode=${3:-default} pidx=${4:-1}
    local sb work home stub rdir=""
    sb=$(mktemp -d) || return 1
    work="$sb/${CR_WORK_NAME:-workdir}"; home="$sb/home"; stub="$sb/bin"
    mkdir -p "$work" "$home" "$stub"
    work=$(cd "$work" && pwd -P)

    cat > "$stub/tmux" <<'STUB'
#!/usr/bin/env bash
case "$*" in
*@resurrect-dir*) printf '%s\n' "${STUB_RDIR-}" ;;
*display-message*)
    fmt=${*: -1}
    printf '%s\n' "$fmt" | sed -e 's/#{session_name}/ai/g' -e 's/#{window_index}/2/g' \
        -e "s/#{pane_index}/${STUB_PIDX:-1}/g" -e 's/#S/ai/g' -e 's/#I/2/g' -e "s/#P/${STUB_PIDX:-1}/g" ;;
esac
exit 0
STUB
    cat > "$stub/claude" <<'STUB'
#!/usr/bin/env bash
if [ "${1-}" = agents ] && [ "${2-}" = --json ]; then
    [ -n "${STUB_AGENTS_FILE-}" ] || exit 1
    cat "$STUB_AGENTS_FILE"; exit 0
fi
printf 'claude'; for a in "$@"; do printf ' [%s]' "$a"; done; printf '\n'
STUB
    chmod +x "$stub/tmux" "$stub/claude"

    local savedir="$home/.local/share/tmux/resurrect" xdg=""
    case $mode in
        opt-tilde) savedir="$home/custom/resurrect"; rdir='~/custom/resurrect' ;;
        opt-home)  savedir="$home/custom/resurrect"; rdir='$HOME/custom/resurrect' ;;
        xdg)       savedir="$sb/xdg/tmux/resurrect"; xdg="$sb/xdg" ;;
    esac
    if [ -n "$last" ]; then
        mkdir -p "$savedir"
        sed -e "s|@WORKDIR_ESC@|${work/ /\\\\ }|g" -e "s|@WORKDIR@|$work|g" "$cr_fx/$last" > "$savedir/last"
    fi
    local agents_file=""
    if [ "$agents" != FAIL ]; then
        agents_file="$sb/agents.json"
        sed "s|@WORKDIR@|$work|g" "$cr_fx/$agents" > "$agents_file"
    fi

    local out rc
    out=$(cd "$work" && env -i LC_ALL=C.UTF-8 PATH="$stub:/usr/bin:/bin" HOME="$home" TMUX_PANE=%7 \
        ${xdg:+XDG_DATA_HOME="$xdg"} STUB_PIDX="$pidx" STUB_RDIR="$rdir" STUB_AGENTS_FILE="$agents_file" \
        bash "$repo_root/scripts/claude-resume.sh" 2>/dev/null)
    rc=$?
    printf '%s\n' "$out" | sed "s|$work|@WORKDIR@|g"
    printf 'exit=%s\n' "$rc"
    rm -rf "$sb"
}

cr_attach()   { printf 'claude [attach] [%s]\nexit=0\n' "$1"; }
cr_fallback() { printf 'claude [agents] [--cwd] [@WORKDIR@]\nexit=0\n'; }
