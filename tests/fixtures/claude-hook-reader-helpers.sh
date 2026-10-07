#!/usr/bin/env bash
# tests/fixtures/claude-hook-reader-helpers.sh — shared helpers for the
# claude-hook-lister-*, claude-hook-preview-* and claude-hook-uninstall cases
# (reader wiring of the @tmuxai-claude-{pending,pin,bg} pane options).
# Sourced by those cases; not itself a case. Uses a fake tmux placed first on
# PATH: no real tmux server, no fzf.
#
# Fake tmux state lives in $TMUXAI_TEST_DIR:
#   panes          rows returned by `list-panes -a -F` (tab separated)
#   content-<n>    capture-pane output for pane %<n>
#   opts-<n>       "PENDING|PIN|BG" line served for the three-option query
#   opt-queries    one line per display-message whose format names the options
#   calls          every invocation, argv joined by spaces
#   bound-key      value served for `show-option -gqv @tmuxai-bound-key`

_chr_root() {
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd
}

_chr_fake_tmux() {
    local dir="$1"
    mkdir -p "$dir/bin"
    cat >"$dir/bin/tmux" <<'FAKE'
printf '%s\n' "$*" >>"$TMUXAI_TEST_DIR/calls"
tgt=""
prev=""
for a in "$@"; do
    [ "$prev" = "-t" ] && tgt="$a"
    prev="$a"
done
n="${tgt#%}"
case "${1:-}" in
    list-panes)
        if [ -f "$TMUXAI_TEST_DIR/pane-ids" ] && [[ "$*" == *'#{pane_id}'* ]] \
            && [[ "$*" != *'#{pane_dead}'* ]]; then
            cat "$TMUXAI_TEST_DIR/pane-ids"
        else
            cat "$TMUXAI_TEST_DIR/panes"
        fi
        ;;
    display-message)
        fmt="${*: -1}"
        case "$fmt" in
            *@tmuxai-claude-pending*)
                printf '%s %s\n' "$tgt" "$fmt" >>"$TMUXAI_TEST_DIR/opt-queries"
                cat "$TMUXAI_TEST_DIR/opts-$n" 2>/dev/null
                ;;
            '#{pane_height}') printf '%s\n' 40 ;;
            '#{pane_current_path}') printf '%s\n' /tmp ;;
            *) printf 'sess\x1f0:win\x1f0\x1f/tmp\x1ftitle\x1fclaude\x1f12345\n' ;;
        esac
        ;;
    capture-pane)
        cat "$TMUXAI_TEST_DIR/content-$n" 2>/dev/null
        ;;
    show-option)
        cat "$TMUXAI_TEST_DIR/bound-key" 2>/dev/null
        ;;
    run-shell)
        shift
        cmd=""
        while [ $# -gt 0 ]; do
            case "$1" in
                -b) shift ;;
                -t | -c | -d) shift 2 ;;
                *) cmd="$1"; shift ;;
            esac
        done
        bash -c "$cmd"
        ;;
    *) exit 0 ;;
esac
FAKE
    chmod +x "$dir/bin/tmux"
}

# _chr_lister_state AGENT OPTS CONTENT_FILE — runs the lister once over one
# pane %1 whose screen is static (state.tsv already holds its current
# fingerprint, last changed 100 s ago), prints "<state> <option-queries>"
# where state is derived from the cache's #counts line.
_chr_lister_state() {
    local agent="$1" opts="$2" content="$3" root scratch
    root=$(_chr_root)
    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN
    _chr_fake_tmux "$scratch"
    export TMUXAI_TEST_DIR="$scratch"
    printf '%%1\t0\t%s\tsess\t0:win\t0\ttitle\t\n' "$agent" >"$scratch/panes"
    cp "$content" "$scratch/content-1"
    printf '%s\n' "$opts" >"$scratch/opts-1"
    mkdir -p "$scratch/cache/tmuxai"
    printf '#counts\t0\t0\n%%1\t%s\t%s\n' \
        "$(_chr_fp "$content")" "$(($(date +%s) - 100))" \
        >"$scratch/cache/tmuxai/state.tsv"
    (
        PATH="$scratch/bin:$PATH" XDG_CACHE_HOME="$scratch/cache" NO_COLOR=1
        export PATH XDG_CACHE_HOME NO_COLOR
        "$root/scripts/list-agents.sh" 80 >/dev/null 2>&1
    )
    local w t state=done q=0
    IFS=$'\t' read -r _ w t <"$scratch/cache/tmuxai/state.tsv"
    [ "${w:-0}" -gt 0 ] && state=working
    [ "${t:-0}" -gt 0 ] && state=waiting
    [ -f "$scratch/opt-queries" ] && q=$(wc -l <"$scratch/opt-queries")
    printf '%s %s\n' "$state" "$q"
}

# _chr_fp FILE — the lister's fingerprint of a screen.
_chr_fp() {
    local c
    c=$(cat "$1")
    printf '%s' "$c" | cksum | cut -d' ' -f1
}

# _chr_preview_state OPTS CONTENT_FILE FP_IN_CACHE — runs preview.sh for
# claude pane %1 with state.tsv field 2 = FP_IN_CACHE (changed 100 s ago),
# prints the state word of the first output line.
_chr_preview_state() {
    local opts="$1" content="$2" cache_fp="$3" root scratch
    root=$(_chr_root)
    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN
    _chr_fake_tmux "$scratch"
    export TMUXAI_TEST_DIR="$scratch"
    cp "$content" "$scratch/content-1"
    printf '%s\n' "$opts" >"$scratch/opts-1"
    mkdir -p "$scratch/cache/tmuxai"
    printf '#counts\t0\t0\n%%1\t%s\t%s\n' "$cache_fp" "$(($(date +%s) - 100))" \
        >"$scratch/cache/tmuxai/state.tsv"
    (
        PATH="$scratch/bin:$PATH" XDG_CACHE_HOME="$scratch/cache" NO_COLOR=1
        export PATH XDG_CACHE_HOME NO_COLOR
        unset FZF_PREVIEW_LINES FZF_PREVIEW_COLUMNS
        "$root/scripts/preview.sh" '%1' 2>/dev/null | head -n1 | awk '{print $2}'
    )
}
