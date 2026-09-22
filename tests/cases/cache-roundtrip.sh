#!/usr/bin/env bash
# tests/cases/cache-roundtrip.sh — T020: the cache file's record format and
# rewrite-not-append discipline fixed by contracts/interfaces.md section 6
# and data-model.md's "Sample Record" (specs/001-agent-status-popup/
# tasks.md T020, specs/001-agent-status-popup/research.md R8).
#
# Contract asserted here (not yet implemented, defined by this test):
#
#   read_cache <path>
#     Reads the cache file at <path> and writes one tab-separated record per
#     line to standard output: pane_ref, fingerprint, changed_at — the same
#     three fields and order the file itself holds (contracts/interfaces.md
#     section 6, data-model.md "Sample Record"). A path that does not exist,
#     a path that exists but is empty, and a line that does not parse into
#     exactly those three non-empty tab-separated fields are none of them an
#     error: the function still returns success (exit status 0), the
#     unreadable line is simply skipped and produces no output row, and any
#     other, well-formed lines in the same file still come through
#     unaffected. A pane whose record could not be read this way therefore
#     has no row in read_cache's output — exactly what a first sighting of
#     that pane looks like to whatever consults this output next.
#
#   write_cache <path>
#     Reads tab-separated pane_ref/fingerprint/changed_at triples on
#     standard input — the complete set of records for the current tick —
#     and writes them to <path>, replacing the file's entire prior content.
#     Never appends. A pane_ref present in a prior write and absent from the
#     current one is therefore simply not in the file after write_cache
#     returns; that, not an explicit prune step, is what keeps the file from
#     growing without bound (research.md R8).
#
# Uses a scratch directory made with mktemp -d, never the real cache
# directory under the user's cache directory, and removes it with a RETURN
# trap inside actual() so cleanup happens regardless of whether this case's
# assertions end up matching.
#
# Reads and writes only files under that scratch directory and never
# invokes tmux, per specs/001-agent-status-popup/research.md R10.

_record_a=$'%9\tfp-aaa\t1700000000'
_record_b=$'%14\tfp-bbb\t1700000005'

expected() {
    printf 'roundtrip\t%s\n' "$_record_a"

    printf 'missing_file_output\t%s\n' 'EMPTY'
    printf 'missing_file_status\t%s\n' 0

    printf 'empty_file_output\t%s\n' 'EMPTY'
    printf 'empty_file_status\t%s\n' 0

    printf 'unparseable_status\t%s\n' 0
    printf 'unparseable_good_survives\t%s\n' 'yes'
    printf 'unparseable_bad_absent\t%s\n' 'yes'

    printf 'rewrite_not_append\t%s\n' "$_record_a"
    printf 'rewrite_count\t%s\n' 1
}

actual() {
    local scratch
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' RETURN

    local out status

    # Round trip: write one record, read it back unchanged.
    out=$(printf '%s\n' "$_record_a" | write_cache "$scratch/roundtrip.tsv" \
        && read_cache "$scratch/roundtrip.tsv")
    printf 'roundtrip\t%s\n' "$out"

    # Absent file: read_cache must not error and must produce nothing.
    out=$(read_cache "$scratch/does-not-exist.tsv")
    status=$?
    printf 'missing_file_output\t%s\n' "${out:-EMPTY}"
    printf 'missing_file_status\t%s\n' "$status"

    # Empty file: same tolerance.
    : >"$scratch/empty.tsv"
    out=$(read_cache "$scratch/empty.tsv")
    status=$?
    printf 'empty_file_output\t%s\n' "${out:-EMPTY}"
    printf 'empty_file_status\t%s\n' "$status"

    # Unparseable line beside a good one: the good record survives, the bad
    # line is silently skipped, and the read is still not an error.
    printf '%s\n%s\n' "$_record_a" 'this-line-has-no-tabs-at-all' \
        >"$scratch/mixed.tsv"
    out=$(read_cache "$scratch/mixed.tsv")
    status=$?
    printf 'unparseable_status\t%s\n' "$status"
    if printf '%s\n' "$out" | grep -qF -- "$_record_a"; then
        printf 'unparseable_good_survives\t%s\n' 'yes'
    else
        printf 'unparseable_good_survives\t%s\n' 'no'
    fi
    if printf '%s\n' "$out" | grep -qF 'this-line-has-no-tabs-at-all'; then
        printf 'unparseable_bad_absent\t%s\n' 'no'
    else
        printf 'unparseable_bad_absent\t%s\n' 'yes'
    fi

    # Rewrite, not append: writing records A and B, then writing A alone,
    # must leave only A behind — B does not survive the second write.
    printf '%s\n%s\n' "$_record_a" "$_record_b" \
        | write_cache "$scratch/rewrite.tsv"
    printf '%s\n' "$_record_a" | write_cache "$scratch/rewrite.tsv"
    out=$(read_cache "$scratch/rewrite.tsv")
    printf 'rewrite_not_append\t%s\n' "$out"
    printf 'rewrite_count\t%s\n' "$(printf '%s\n' "$out" | grep -c .)"
}
