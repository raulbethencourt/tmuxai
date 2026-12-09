#!/usr/bin/env bash
# tests/fixtures/actions-fzf.sh — fake fzf + pty runner for `answer` cases (spec 007).
# Sourced after actions-sandbox.sh and as_setup. Not itself a case.
#   as_fake_fzf [PICKED_LINE]  fake fzf first on the sandbox PATH; records its args (one per
#                              line, fzf.args) and stdin (fzf.in); prints PICKED_LINE and exits 0,
#                              or with no argument exits 130 (Esc / Ctrl-C).
#   as_run_tty VERB ...        like as_run but actions.sh gets a pseudo-terminal on stdin (via script(1)).
as_fake_fzf() {
    [ $# -eq 0 ] || printf '%s\n' "$1" >"$AS_SB/fzf.pick"
    cat >"$AS_SB/bin/fzf" <<'STUB'
#!/usr/bin/env bash
sb=${AS_SB:?}
printf '%s\n' "$@" >"$sb/fzf.args"
cat >"$sb/fzf.in"
[ -f "$sb/fzf.pick" ] || exit 130
cat "$sb/fzf.pick"
STUB
    chmod +x "$AS_SB/bin/fzf"
}

as_run_tty() {
    local cmd
    cmd=$(printf '%q ' env -i LC_ALL=C.UTF-8 PATH="$AS_SB/bin:/usr/bin:/bin" HOME="$AS_SB/tmp" \
        TMUX_TMPDIR="$AS_SB/tmp" AS_SB="$AS_SB" bash "$repo_root/scripts/actions.sh" "$@")
    # the child's stdin must be the pty; keep script's own stdin empty so it never waits
    script -qec "$cmd" /dev/null </dev/null >"$AS_SB/stdout" 2>"$AS_SB/stderr"
    AS_RC=$?
}

# as_fzf_report — what the fake fzf saw
as_fzf_report() {
    printf 'fzf-stdin:\n'; cat "$AS_SB/fzf.in" 2>/dev/null
    printf 'header-has-question=%s\n' "$(grep -c 'Which color?' "$AS_SB/fzf.args" 2>/dev/null)"
    printf 'prompt-has-project=%s\n' "$(grep -c "myproj" "$AS_SB/fzf.args" 2>/dev/null)"
    local d
    for d in 1 2 3; do
        printf 'bind-%s=%s\n' "$d" "$(grep -cE "(^|[=,])$d:" "$AS_SB/fzf.args" 2>/dev/null)"
    done
}
