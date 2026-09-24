#!/usr/bin/env bash
# tests/cases/write-cache-atomic.sh — pins write_cache's atomic-replace
# behaviour (scripts/lib.sh), added alongside the pre-existing
# tests/cases/cache-roundtrip.sh rather than editing it (existing test files
# are immutable in this project without the owner's sign-off; the roundtrip/
# rewrite-not-append contract that file already asserts is unaffected by
# this change and is not repeated here). Added, and now rewritten, in this
# same working session, so it is not one of those protected pre-existing
# files itself.
#
# BACKGROUND: write_cache used to truncate its target path in place and then
# stream standard input into the now-empty file — not atomic, so a reader of
# that same path could observe it mid-write: truncated to zero bytes, or
# holding only a partial write. scripts/preview.sh now reads the very file
# scripts/list-agents.sh writes (state.tsv) on its own, independent
# once-a-second timer, so the two are phase-correlated rather than reading
# at some rarely-colliding offset — see write_cache's own comment in
# scripts/lib.sh for the measured detail. Fixed by writing to a temporary
# file in the SAME directory as the target and renaming it into place
# (`mv`, same-filesystem rename), so a reader only ever sees the complete
# previous file or the complete new one.
#
# CORRECTED CLAIM (code review, 2026-09-23): this file used to assert only
# write_cache's incidental side effects — content correct after a
# successful write, no leftover temporary sibling, a readable error and
# non-zero status on a failed write. Every one of those already held for
# the pre-fix, non-atomic version too (MEASURED: reverting write_cache to
# its exact pre-fix body, a plain `cat >"$path"`, left every assertion
# below PASSING except the one added by this rewrite). None of them pin the
# atomicity fix at all. Rewritten to assert the actual property instead: a
# reader concurrent with the writer must never observe the target file
# holding anything other than one of two distinct, complete contents,
# never a truncated or mixed one. A writer subshell alternates write_cache
# calls between two same-length, byte-distinguishable complete contents
# while a reader subshell repeatedly samples the target's whole content and
# records any sample that is not byte-identical to one of the two — the
# direct test for "a reader never observes a partial file" the atomicity
# fix exists to satisfy, not a proxy for it.
#
# PROVEN TO HAVE TEETH: temporarily reverting write_cache to its exact
# pre-fix, non-atomic body (`cat >"$path"`, no temporary file, no rename)
# was confirmed, by hand, to turn this file's concurrent-reader assertion
# from PASS to FAIL, reliably and repeatedly, with every other assertion in
# this file still passing (they hold for the non-atomic form too, which is
# exactly why they were not evidence of the fix on their own).
#
# Uses a scratch directory made with mktemp -d, never the real cache
# directory under the user's cache directory, and removes it with a RETURN
# trap inside actual(), the same pattern tests/cases/cache-roundtrip.sh
# already uses. The writer/reader race runs entirely against files under
# that scratch directory; the reader subshell is always waited on before
# actual() returns, so no stray background process outlives this case.
#
# Reads and writes only files under that scratch directory and never
# invokes tmux, per specs/001-agent-status-popup/research.md R10.

_wca_record=$'%70\tfp-atomic\t1700000099'

# Two distinct, same-length, complete contents for the concurrent-reader
# race: same length so a non-atomic truncate-then-write's partial-content
# window cannot be mistaken for "the other complete value" by accident, and
# large enough (well past a pipe's buffer size) that streaming content
# through `cat` takes measurably longer than an instant, widening whatever
# window the pre-fix implementation left open. Filled with a single
# repeated, distinguishing character rather than random bytes, so equality
# against either full value is a plain string comparison with no ambiguity.
_wca_len=262144
_wca_content_a=$(printf "%${_wca_len}s" '' | tr ' ' 'A')
_wca_content_b=$(printf "%${_wca_len}s" '' | tr ' ' 'B')

_wca_writer() {
    local target="$1" iterations="$2" i
    for ((i = 0; i < iterations; i++)); do
        if ((i % 2 == 0)); then
            printf '%s' "$_wca_content_a" | write_cache "$target" 2>/dev/null
        else
            printf '%s' "$_wca_content_b" | write_cache "$target" 2>/dev/null
        fi
    done
}

_wca_reader() {
    # $1 = target, $2 = stop-signal file, $3 = result file. Runs until the
    # stop file appears, sampling the target's whole content every
    # iteration; any non-empty sample that is not byte-identical to either
    # complete value is recorded, once, to the result file.
    local target="$1" stop_file="$2" result_file="$3" content
    while [ ! -e "$stop_file" ]; do
        content=$(cat "$target" 2>/dev/null)
        if [ -n "$content" ] && [ "$content" != "$_wca_content_a" ] \
            && [ "$content" != "$_wca_content_b" ]; then
            printf 'partial-or-mixed-read observed\n' >>"$result_file"
        fi
    done
}

expected() {
    printf 'content\t%s\n' "$_wca_record"
    printf 'no_leftover_temp_file\t%s\n' 'yes'
    printf 'no_partial_read_observed\t%s\n' 'yes'

    printf 'failure_status\t%s\n' 1
    printf 'failure_target_absent\t%s\n' 'yes'
}

actual() {
    local scratch
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' RETURN

    local target status content leftover_count

    # Successful write: target holds the content, nothing else is left in
    # the directory.
    target="$scratch/state.tsv"
    printf '%s\n' "$_wca_record" | write_cache "$target"

    content=$(cat "$target" 2>/dev/null)
    printf 'content\t%s\n' "$content"

    leftover_count=$(find "$scratch" -mindepth 1 ! -name "$(basename "$target")" 2>/dev/null | wc -l)
    if [ "$leftover_count" -eq 0 ]; then
        printf 'no_leftover_temp_file\t%s\n' 'yes'
    else
        printf 'no_leftover_temp_file\t%s\n' 'no'
    fi

    # Concurrent-reader race: the actual atomicity property under test.
    local race_target stop_file result_file reader_pid
    race_target="$scratch/race.tsv"
    stop_file="$scratch/race.stop"
    result_file="$scratch/race.result"
    : >"$result_file"

    _wca_reader "$race_target" "$stop_file" "$result_file" &
    reader_pid=$!

    _wca_writer "$race_target" 60

    : >"$stop_file"
    wait "$reader_pid"

    if [ -s "$result_file" ]; then
        printf 'no_partial_read_observed\t%s\n' 'no'
    else
        printf 'no_partial_read_observed\t%s\n' 'yes'
    fi

    # Failure path: the target's own directory does not exist, so the write
    # itself fails before any rename is attempted. Same one-readable-line/
    # non-zero-status contract as before this fix, and no target file
    # appears where none existed.
    local bad_target="$scratch/does-not-exist-dir/state.tsv"
    printf '%s\n' "$_wca_record" | write_cache "$bad_target" 2>/dev/null
    status=$?
    printf 'failure_status\t%s\n' "$status"

    if [ -e "$bad_target" ]; then
        printf 'failure_target_absent\t%s\n' 'no'
    else
        printf 'failure_target_absent\t%s\n' 'yes'
    fi
}
