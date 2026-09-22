#!/usr/bin/env bash
# tests/cases/filter-valid-rows-hostile-titles.sh — characterization test
# locking in how filter_valid_rows, the function scripts/list-agents.sh
# actually calls in production, handles awkward pane title shapes. Written
# ahead of the deletion of tests/cases/parse-pane-list.sh and the dead
# parse_pane_list function it tests — parse_pane_list is unused in
# production (scripts/list-agents.sh does its own field handling and then
# calls filter_valid_rows directly), so the title-shape coverage that test
# provides must be replicated against the real production path before it
# is removed.
#
# Contract exercised here (see tests/cases/drop-invalid-rows.sh for the
# full field-order contract of filter_valid_rows, copied from
# scripts/lib.sh's own comment above the function): it reads one
# tab-separated candidate record per line on standard input, eight fields
# in this order — pane_ref, dead, agent, session, window, pane, title,
# path — and, for every record whose pane_ref is non-empty, whose agent is
# one of claude/pi/opencode, and whose dead field is "0", writes that
# record to standard output completely unchanged.
#
# These four hostile title shapes are exactly the ones
# tests/cases/parse-pane-list.sh asserted before its imminent deletion:
#   - a title containing a multi-byte character, which must survive intact
#     rather than being mangled;
#   - a title containing embedded spaces, which must not be truncated at
#     the first space;
#   - a title containing a literal pipe character, which must survive as
#     ordinary text and never be treated as a field separator or a shell
#     pipeline;
#   - a title that is itself shaped like an ellipsis-truncated path, while
#     that same row's real path field holds a different, untruncated path
#     — both must land in their own fields unchanged, neither one
#     displacing or contaminating the other. This assertion exists nowhere
#     else in the suite.
#
# All four rows are otherwise valid (present pane_ref, recognised agent,
# alive), so the only thing under test is whether the title/path fields
# survive intact — not whether validation itself works, which
# drop-invalid-rows.sh already covers. Rows are hand-built here, not drawn
# from a fixture, following drop-invalid-rows.sh's own pattern, and use
# neutral synthetic session/path/title values, no real project or client
# names.
#
# Reads no file and never invokes tmux, per
# specs/001-agent-status-popup/research.md R10.

# Valid, live, recognised-agent row with a multi-byte character in the
# title. Must survive filter_valid_rows byte-identical.
_row_multibyte=$'%40\t0\tclaude\tsession-b\t1:agent\t1\t✳ implement export feature\t/home/user/work/multibyte'

# Valid row whose title has embedded spaces. Must not be truncated at the
# first space.
_row_spaces=$'%41\t0\tclaude\tsession-b\t1:agent\t2\tssh host1\t/home/user/work/spaces'

# Valid row whose title contains a literal pipe character. Must survive as
# ordinary text, never treated as a field separator or a shell pipeline.
_row_pipe=$'%42\t0\tclaude\tsession-b\t1:agent\t3\ttail -f app.log | ccze -A\t/home/user/work/pipe'

# Valid row whose title is itself shaped like an ellipsis-truncated path,
# while the real path field holds a different, untruncated path. Neither
# field may displace or contaminate the other.
_row_truncated_path=$'%43\t0\tclaude\tsession-b\t1:agent\t4\t…/tools/lib\t/home/user/dev/tools/lib'

expected() {
    printf 'multibyte_survives\t%s\n' 'yes'
    printf 'spaces_survive\t%s\n' 'yes'
    printf 'pipe_survives\t%s\n' 'yes'
    printf 'truncated_path_row_survives\t%s\n' 'yes'
    printf 'truncated_path_title\t%s\n' '…/tools/lib'
    printf 'truncated_path_real_path\t%s\n' '/home/user/dev/tools/lib'
    printf 'survivor_count\t%s\n' 4
}

actual() {
    local input result

    input=$(printf '%s\n' \
        "$_row_multibyte" "$_row_spaces" "$_row_pipe" "$_row_truncated_path")
    result=$(printf '%s\n' "$input" | filter_valid_rows)

    if printf '%s\n' "$result" | grep -qF -- "$_row_multibyte"; then
        printf 'multibyte_survives\t%s\n' 'yes'
    else
        printf 'multibyte_survives\t%s\n' 'no'
    fi

    if printf '%s\n' "$result" | grep -qF -- "$_row_spaces"; then
        printf 'spaces_survive\t%s\n' 'yes'
    else
        printf 'spaces_survive\t%s\n' 'no'
    fi

    if printf '%s\n' "$result" | grep -qF -- "$_row_pipe"; then
        printf 'pipe_survives\t%s\n' 'yes'
    else
        printf 'pipe_survives\t%s\n' 'no'
    fi

    if printf '%s\n' "$result" | grep -qF -- "$_row_truncated_path"; then
        printf 'truncated_path_row_survives\t%s\n' 'yes'
    else
        printf 'truncated_path_row_survives\t%s\n' 'no'
    fi

    printf 'truncated_path_title\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%43" { print $7 }')"
    printf 'truncated_path_real_path\t%s\n' \
        "$(printf '%s\n' "$result" | awk -F'\t' '$1 == "%43" { print $8 }')"

    printf 'survivor_count\t%s\n' "$(printf '%s\n' "$result" | grep -c .)"
}
