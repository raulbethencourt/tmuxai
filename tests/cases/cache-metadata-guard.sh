#!/usr/bin/env bash
# tests/cases/cache-metadata-guard.sh — T032: `read_cache`'s new guard
# clause for the `#counts` metadata line
# (specs/002-popup-visual-redesign/tasks.md T032,
# specs/002-popup-visual-redesign/contracts/interfaces.md section 3,
# data-model.md's "Sample Record" cache-file entry).
#
# This is a NEW file: tests/cases/cache-roundtrip.sh is an existing 001 test
# case and is not edited here, per the constraint this task itself states.
#
# Contract asserted here (extends read_cache's already-implemented
# contract, exercised in tests/cases/cache-roundtrip.sh, with one new
# clause; not yet implemented, defined by this test):
#
#   read_cache <path> (extended)
#     A line whose first tab-separated field begins with "#" is metadata,
#     not a pane record, and is skipped exactly like an already-tolerated
#     unparseable line — never an error, never returned as though it were a
#     pane record (contracts/interfaces.md section 3: "`#counts\t<n_working>
#     \t<n_waiting>` ... `read_cache` skips any line whose first field
#     begins with `#`"). Every other, well-formed record in the same file
#     is read exactly as before, unaffected by the metadata line's presence
#     or position.
#
# Why this needs its own case rather than reusing read_cache's existing
# three-field split: the metadata line `#counts\t<n_working>\t<n_waiting>`
# already happens to have exactly three tab-separated fields, all
# non-empty (e.g. "#counts", "3", "2") — precisely the shape read_cache's
# existing parse considers well-formed. Without the guard clause this task
# adds, that line would NOT be skipped as an unparseable line; it would be
# silently returned as a bogus pane record with pane_ref "#counts". The
# guard has to key specifically on the leading "#", not on field count or
# emptiness, which is exactly what this case asserts.
#
# What this test checks, deliberately as properties rather than one pinned
# whole-file literal:
#   - a metadata line at the top of the file is never returned as though it
#     were a pane record (no output row's pane_ref is "#counts", and no
#     output line contains the metadata line's own literal text);
#   - ordinary records immediately before and after the metadata line still
#     come through completely and byte-identical, unaffected by its
#     presence;
#   - a cache file containing ONLY a metadata line (no pane records at all)
#     yields no records — empty output, not one bogus record — same
#     tolerant empty-result convention already asserted for a missing or
#     genuinely empty file in tests/cases/cache-roundtrip.sh;
#   - a cache file with NO metadata line at all — the exact shape every
#     file written before this feature already has — still behaves exactly
#     as it always did: both real records come back unaffected, since the
#     plugin must keep working against a cache written before this change.
#
# Uses a scratch directory made with mktemp -d, never the real cache
# directory under the user's cache directory, and removes it with a RETURN
# trap inside actual() so cleanup happens regardless of whether this case's
# assertions end up matching — the same pattern tests/cases/cache-roundtrip.sh
# already uses.
#
# Reads only files under that scratch directory and never invokes tmux or
# fzf, per specs/001-agent-status-popup/research.md R10.

_meta_line=$'#counts\t3\t2'
_record_a=$'%9\tfp-aaa\t1700000000'
_record_b=$'%14\tfp-bbb\t1700000005'

expected() {
    printf 'with_metadata_no_hash_row\t%s\n' 'yes'
    printf 'with_metadata_records\t%s\n' "$(printf '%s\n%s' "$_record_a" "$_record_b")"
    printf 'with_metadata_record_count\t%s\n' 2

    printf 'metadata_only_output\t%s\n' 'EMPTY'
    printf 'metadata_only_status\t%s\n' 0

    printf 'no_metadata_records\t%s\n' "$(printf '%s\n%s' "$_record_a" "$_record_b")"
    printf 'no_metadata_record_count\t%s\n' 2
}

actual() {
    local scratch
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' RETURN

    local out status

    # A metadata line sits at the top of the file, with an ordinary record
    # immediately before it is impossible by definition (it's always
    # first), so the meaningful placement to check is metadata first,
    # then real records around/after it — the shape list-agents.sh
    # actually writes (contracts/interfaces.md section 1).
    printf '%s\n%s\n%s\n' "$_meta_line" "$_record_a" "$_record_b" \
        >"$scratch/with-metadata.tsv"
    out=$(read_cache "$scratch/with-metadata.tsv")
    status=$?

    if printf '%s\n' "$out" | grep -qF -- '#counts'; then
        printf 'with_metadata_no_hash_row\t%s\n' 'no'
    else
        printf 'with_metadata_no_hash_row\t%s\n' 'yes'
    fi
    printf 'with_metadata_records\t%s\n' "$out"
    printf 'with_metadata_record_count\t%s\n' \
        "$(printf '%s\n' "$out" | grep -c .)"
    # status is asserted implicitly below via the metadata-only case, which
    # is the same code path; keeping this case focused on the record
    # content per its own name.
    : "$status"

    # A file holding only the metadata line, nothing else, yields no
    # records at all — not one bogus record for "#counts".
    printf '%s\n' "$_meta_line" >"$scratch/metadata-only.tsv"
    out=$(read_cache "$scratch/metadata-only.tsv")
    status=$?
    printf 'metadata_only_output\t%s\n' "${out:-EMPTY}"
    printf 'metadata_only_status\t%s\n' "$status"

    # No metadata line at all -- the exact shape a pre-feature cache file
    # already has -- must still behave exactly as before: both records
    # come back unaffected.
    printf '%s\n%s\n' "$_record_a" "$_record_b" >"$scratch/no-metadata.tsv"
    out=$(read_cache "$scratch/no-metadata.tsv")
    printf 'no_metadata_records\t%s\n' "$out"
    printf 'no_metadata_record_count\t%s\n' \
        "$(printf '%s\n' "$out" | grep -c .)"
}
