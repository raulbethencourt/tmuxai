#!/usr/bin/env bash
# RED (spec 007 security audit): under a UTF-8 locale such as en_US.UTF-8 the bash range [1-9] in
# answer() also matches ５ ¹ ١; the pick is refused but bash writes "integer expected" to stderr.
# On the 2-option capture each is refused with the usual refusal, nothing sent, stderr empty.
source "$repo_root/tests/fixtures/actions-sandbox.sh"

fix="$repo_root/tests/fixtures/claude-ask-single-2opt-2.1.339.txt"
inputs=('５' '¹' '١')

# First installed non-C UTF-8 locale (en_US preferred); the sandbox's C.UTF-8 would hide the bug.
as_locale=$(locale -a | grep -iE '^en_US\.utf-?8$' | head -n1)
[ -n "$as_locale" ] || as_locale=$(locale -a | grep -iE '\.utf-?8$' | grep -viE '^C\.' | head -n1)

# Local override of the sandbox's as_run: same call, but with the locale chosen above.
as_run() {
    local in=/dev/null
    [ "$AS_STDIN_SET" = 1 ] && in="$AS_SB/stdin"
    env -i LC_ALL="$as_locale" PATH="$AS_SB/bin:/usr/bin:/bin" HOME="$AS_SB/tmp" TMUX_TMPDIR="$AS_SB/tmp" \
        AS_SB="$AS_SB" bash "$repo_root/scripts/actions.sh" "$@" \
        <"$in" >"$AS_SB/stdout" 2>"$AS_SB/stderr"
    AS_RC=$?
}

expected() {
    local i
    for i in "${!inputs[@]}"; do
        echo "== $i"
        as_expected_refusal "refused: that is not one of the listed option numbers; nothing sent"
    done
}

actual() {
    local i
    if [ -z "$as_locale" ]; then echo 'no non-C UTF-8 locale installed'; return 1; fi
    for i in "${!inputs[@]}"; do
        as_setup || return 1
        as_capture "$fix"
        as_stdin "${inputs[i]}"$'\n'
        as_run answer %1 "$(pane_fingerprint <"$fix")" /dev/pts/9
        echo "== $i"
        as_summary
    done
}
