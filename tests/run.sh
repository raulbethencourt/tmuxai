#!/usr/bin/env bash
# tests/run.sh — test runner (bash only; some cases need jq and GNU sed, see below).
#
# Takes no arguments. Exercises the pure functions in scripts/lib.sh against
# recorded fixtures with no tmux server reachable and with fzf absent from
# PATH (specs/001-agent-status-popup/research.md R10). Do not add a probe for
# either tool here: that would defeat the point of separating pure logic from
# tmux/fzf glue. The claude-restore cases also run scripts/claude-resume.sh in
# a sandbox with stub tmux/claude, and need jq and GNU sed installed.
#
# Case protocol: each file in tests/cases/*.sh is sourced after this script
# has sourced scripts/lib.sh, and must define two functions, expected() and
# actual(), each writing text to standard output. A case passes when their
# output is identical.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)

# shellcheck source=../scripts/lib.sh
source "$repo_root/scripts/lib.sh"

cases_dir="$repo_root/tests/cases"
case_count=0
fail_count=0

for case_file in "$cases_dir"/*.sh; do
    [ -e "$case_file" ] || continue
    case_count=$((case_count + 1))
    case_name=$(basename "$case_file")

    unset -f expected actual 2>/dev/null

    # shellcheck disable=SC1090
    source "$case_file"

    if ! declare -f expected >/dev/null || ! declare -f actual >/dev/null; then
        echo "FAIL $case_name (case did not define both expected() and actual())"
        fail_count=$((fail_count + 1))
        continue
    fi

    expected_output=$(expected)
    actual_output=$(actual)

    if [ "$expected_output" = "$actual_output" ]; then
        echo "PASS $case_name"
    else
        echo "FAIL $case_name"
        printf 'expected:\n%s\n' "$expected_output"
        printf 'actual:\n%s\n' "$actual_output"
        fail_count=$((fail_count + 1))
    fi
done

if [ "$case_count" -eq 0 ]; then
    echo "0 cases run"
else
    echo "$((case_count - fail_count))/$case_count cases passed"
fi

[ "$fail_count" -eq 0 ]
