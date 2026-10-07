#!/usr/bin/env bash
# scripts/preview.sh — the preview/information composer (T006/T018-T021,
# tasks.md; contracts/interfaces.md sections 4 and 5; research.md R1, R4,
# R5, R10; data-model.md's Layout Region, Agent Detail and Memoized Git
# Lookup).
#
# Takes one pane reference as $1 and writes a single composed stream to
# standard output, in a fixed order: an information-area block (render_info,
# scripts/lib.sh), a one-line rule spanning $FZF_PREVIEW_COLUMNS, then the
# pane's recent content. fzf offers exactly one preview slot (research.md,
# given premise), which is why these are one stream rather than drawn in
# separate windows. Wired into scripts/popup.sh's fzf invocation (T035) as
# the command run for the row under the cursor.
#
# $FZF_PREVIEW_LINES/$FZF_PREVIEW_COLUMNS are exported by fzf itself to
# report the exact size of the preview window (research.md R2, confirmed
# directly against the installed fzf's own manual page), which is how the
# information area's height is sized without guessing at it. Both are
# tolerant of being absent or not a positive integer, the same convention
# render_display's own WIDTH argument already established
# (contracts/interfaces.md section 3, scripts/lib.sh) — a missing or
# malformed value degrades to the same 80x15 floor scripts/popup.sh already
# uses elsewhere.
#
# The information area's own height starts from "roughly 20% of
# $FZF_PREVIEW_LINES" (data-model.md's Layout Region, "roughly the top
# 20%"), but that proportion is a soft target, not the whole rule: FR-007
# (spec.md) requires every one of render_info's seven fixed fields to
# actually be shown, and spec.md's own Assumptions section calls the given
# proportions "approximate targets... not exact arithmetic," so the hard
# field requirement outranks the soft percentage whenever the two disagree
# (research.md R10's last bullet; "Notes for the owner" item 3 flags this
# exact tension and defers the resolution — the sizing block below,
# immediately after the cache-directory setup, is that resolution). Always
# clamped to zero, never negative (research.md R10's last bullet).
# render_info (lib.sh) always emits its own full fixed set of seven lines
# regardless of this figure (contracts/interfaces.md section 3, "LINES is
# advisory only") — trimming to whatever height actually fits is this
# script's own job, done below with `head -n`.
#
# DEFECT FIX (UI, owner-reported, 2026-09-23): this comment used to claim no
# preview-body line-count computation was needed because fzf's own display
# "clips whatever does not fit below the rule." True as far as it goes, but
# it clips from the BOTTOM of whatever this script prints — so a body
# captured far larger than the preview could ever show (up to a few hundred
# scrollback lines, back when the capture below was bounded that way —
# since removed as dead weight, see that capture's own comment) survived at
# its TOP, the oldest part, while the pane's actual current, live content
# sat past the clip and was never shown at all. Confirmed against
# screenshots: an AI agent's own long-printed metadata, and a project-init
# command's output from the very start of a session, both outlived their
# relevance and still displayed.
#
# Fixed by computing exactly how many lines the body gets — the preview's
# total height, minus the information block's own actual height, minus the
# one line the rule always takes below (FR-002) — via preview_body_height
# (scripts/lib.sh), so this pure arithmetic is where tests/run.sh can reach
# it (this script itself calls tmux and so cannot be exercised there). The
# body is then captured directly from tmux, bounded to exactly that many
# lines and anchored to the pane's current bottom rather than a fixed
# distance above its top — see that capture's own comment, near the end of
# this script, for the mechanism.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# shellcheck source=./lib.sh
source "$script_dir/lib.sh"

# _tmuxai_git_filter_scope_root PATH — DEFECT FIX (security audit,
# 2026-09-24), used by _tmuxai_git_has_clean_filter immediately below.
#
# MEASURED (tests/cases/preview-git-filter-detection-subtree-scope-
# bypass.sh): `ls-files`, run with `-C "$path"` where $path is a
# subdirectory of a repository, only ever lists paths reachable under that
# subtree — never a tracked path at the repository root or in a sibling
# directory. The `status` call this whole detection gates, by contrast, is
# an ordinary `status` invocation, which always refreshes and compares the
# WHOLE index regardless of which subdirectory it was run from. Detection
# scoped to $path's own subtree therefore misses a filter assigned anywhere
# outside it, while the comparison it is meant to gate still reaches (and
# runs the filter for) that same path.
#
# Fixed by resolving the repository's own toplevel directory first via
# `rev-parse --show-toplevel` — a pure ref/object-database lookup, same as
# _tmuxai_git_branch_only's own calls, not a content comparison — and
# scanning from there instead of from $path, so detection's scope always
# matches the whole-repository scope the status comparison itself actually
# has. A failed lookup (empty output: $path is not inside a git repository
# at all, or is a bare repository with no working tree to resolve) falls
# back to $path itself, the same directory `ls-files` was scoped to before
# this fix — status will fail identically for that same directory a few
# lines below, so this preserves that pre-existing degrade-safely behaviour
# rather than changing it.
_tmuxai_git_filter_scope_root() {
    local path="$1"
    local root

    root=$(git -c core.fsmonitor= -c core.hooksPath=/dev/null \
        -C "$path" rev-parse --show-toplevel 2>/dev/null)
    if [ -n "$root" ]; then
        printf '%s' "$root"
    else
        printf '%s' "$path"
    fi
}

# _tmuxai_git_configured_filter_driver_names ROOT — PERFORMANCE FIX
# (owner-reported regression, 2026-09-24) replacing the old
# _tmuxai_git_driver_configured (one `git config --get` round trip per
# DISTINCT attribute value found by walking every tracked path), used by
# _tmuxai_git_has_clean_filter immediately below.
#
# MEASURED against a 159,258-tracked-file repository: the per-file walk
# _tmuxai_git_has_clean_filter used to do — a bash `while read -r -d ''`
# loop over check-attr's own NUL-delimited output, three reads per
# iteration — took ~5.2s of the ~10.4s the whole preview took, even though
# the two git calls feeding it together took ~0.2s. Bash's own per-iteration
# overhead over hundreds of thousands of loop iterations, not git, was the
# cost (_tmuxai_git_has_submodule, fixed the identical way below, measured
# the other ~5.2s). The information area was empty until this finished, on
# every highlight change, since the last-lookup memo (T020, below) holds
# only one directory.
#
# THE FIX: a content filter can only ever run for a driver that has a clean
# command or a long-running process command actually configured
# (filter.<name>.clean / filter.<name>.process). Those are enumerable from
# git's own configuration alone — `git config --get-regexp`, a pure config
# read that never touches the index or a tracked file's content — cheaply,
# with no per-file cost at all. When nothing is configured (the ordinary
# case), no filter can possibly run for any path no matter what any
# .gitattributes assigns, so the caller can skip the per-file scan
# entirely. This function answers only that enumeration question; the
# per-file question ("is any tracked path actually assigned to one of these
# names") is asked once, cheaply, by the caller below via a single grep
# pass — never by asking git config once per distinct attribute value the
# way the old per-value round trip did.
#
# Writes each distinct driver name that has filter.<name>.clean or
# filter.<name>.process configured to standard output, one per line
# (newline-terminated — established safe by direct test: git itself
# refuses a config key containing a literal newline with "error: invalid
# key (newline)", so a driver name recovered from a config KEY can never
# legitimately contain one). Extracting NAME from each matched key
# `filter.<name>.clean` / `filter.<name>.process` strips the fixed literal
# prefix "filter." and the fixed literal suffix ".clean"/".process" from the
# key text itself — never splits the key on "." generally — so a name
# containing its own dots or spaces (this task's own explicit requirement)
# is recovered exactly, not truncated at the first dot.
#
# `git config -z --get-regexp` is used (not the non -z form) because its
# output separates each matched key from its value with a literal newline
# and each whole key/value record from the next with a NUL byte — the only
# way to read back a key unambiguously when a driver name may itself
# contain a literal space (as it may here), and the only way to
# reliably learn whether the command found nothing (that CALL's own exit
# status 1, git-config(1)) rather than guessing from empty output.
#
# DEFECT FIX (security audit, 2026-09-24): that NUL-delimited output used to
# be captured into a temporary file (`mktemp`), read back below with
# `read -r -d ''`, and removed with `rm -f` at every one of this function's
# own return points — a real file was reached for only because bash's own
# command substitution ("$(...)") silently drops embedded NUL bytes, which
# would corrupt the record boundaries between more than one configured
# driver. MEASURED as a genuine leak, not a theoretical one: the finder
# driving this preview command (fzf) kills and restarts it on every
# highlight change, so a kill landing between this function's own `mktemp`
# and its `rm -f` — reachable on every single invocation, not merely a rare
# race — left that file behind under $TMPDIR; over a long session with the
# popup open, these accumulate without bound.
#
# Fixed by never creating a file at all: the NUL-delimited output is piped
# directly into the `while read -r -d ''` loop below instead of being
# captured into a variable or a file first. A plain shell pipe carries NUL
# bytes intact, exactly like the file did, without "$(...)"'s stripping —
# so nothing about the NUL-safety this function still needs is lost by
# removing the file. There is now nothing here for a kill to strand: an
# anonymous pipe is torn down by the kernel the instant both of its ends
# close, including on SIGKILL — a signal no script, this one included, can
# ever trap or run cleanup code in response to — unlike a real file, which
# needs that cleanup code to actually run for it to leave nothing behind.
#
# NARROW REFINEMENT (security audit, 2026-09-24): the caller used to invoke
# this function TWICE — once with its output discarded, to learn from THIS
# call's own exit status alone whether anything is configured at all
# (exactly the reasoning the paragraph below still describes), and, only
# when that first call said "yes," a SECOND time streamed straight into the
# exact-match grep pass over tracked paths' attributes. That second call's
# own exit status was never examined. If it failed, or produced no names at
# all, after the first call had just confirmed a driver exists — a
# transient failure, the two calls racing a config change between them,
# anything short of the first call's own success repeating identically — the
# matcher was silently handed zero patterns, matched nothing, and detection
# concluded "no filter": fail-open, the exact class of defect this whole
# function exists to close.
#
# Fixed by enumerating once. The caller now makes exactly one call, captures
# this function's OWN stdout into a variable, and checks the exit status
# from that SAME call before trusting the captured text at all — no second,
# unchecked round trip. Capturing this function's own output into a variable
# is safe in a way the raw `git config -z` stream captured by mktemp/rm -f
# never was (see the DEFECT FIX above for why that raw stream needed NUL
# delimiters and could not go through "$(...)" at all): every name this
# function actually PRINTS is non-empty and newline-terminated, and git's
# own configuration parser refuses a driver name containing a literal
# newline (MEASURED: "error: invalid key (newline)"), so a name recovered
# from a config key can never itself collide with the newline this function
# uses to separate one name from the next — nothing here for "$(...)"'s own
# trailing-newline stripping to corrupt.
#
# A driver configured under the empty name is deliberately never one of
# those printed names (see below) — it is signalled purely through this
# function's own exit status, return 3, which lets the caller conclude
# "filtered" immediately without needing the empty string to survive being
# captured into a variable at all (an empty string is exactly the one value
# "$(...)"'s trailing-newline stripping cannot be trusted to preserve,
# per the DEFECT FIX two paragraphs above).
#
# Returns 0 when enumeration succeeded and found at least one NON-EMPTY
# configured driver name (printed to standard output, one per line, for the
# caller's own single capture — matching required). Returns 1 when
# enumeration succeeded and confirmed none are configured (git config
# --get-regexp's own documented "no matches" exit status, 1 — the ordinary
# case, distinguished from failure by exit status alone, never by an empty
# read). Returns 2 on any ambiguity: `git config --get-regexp` exiting with
# anything other than 0 (matches found) or 1 (no matches) — so the caller
# can fail closed exactly as this task's own instruction requires, never
# treat an unrecognised failure as "nothing configured." Returns 3 when a
# driver is configured under the EMPTY name — conclusive on its own (see
# below), so the caller never needs a per-file match to answer "filtered"
# for that case. This four-way split, rather than a plain two-way
# success/failure result, is what lets the caller learn "is anything
# configured," "does the empty name alone settle it," and "which names to
# match" from this ONE call's own exit status and output together.
_tmuxai_git_configured_filter_driver_names() {
    local root="$1"
    local record key name config_status loop_status
    local -a names_pipe_status
    local -A seen=()

    git -c core.fsmonitor= -c core.hooksPath=/dev/null \
        -C "$root" config -z --get-regexp \
        '^filter\..*\.(clean|process)$' 2>/dev/null \
        | while IFS= read -r -d '' record; do
            key="${record%%$'\n'*}"
            case "$key" in
                filter.*.clean)
                    name="${key#filter.}"
                    name="${name%.clean}"
                    ;;
                filter.*.process)
                    name="${key#filter.}"
                    name="${name%.process}"
                    ;;
                *)
                    continue
                    ;;
            esac

            # NARROW REFINEMENT (security audit, 2026-09-24): a driver
            # configured under the empty name ("filter..clean" /
            # "filter..process") used to be printed and deduplicated through
            # its own separate flag, `seen_empty`, precisely because bash
            # raises its own "bad array subscript" diagnostic for
            # `seen[$name]` when $name is the empty string specifically. That
            # bookkeeping is no longer needed: git's attribute syntax cannot
            # assign the empty string as a filter value (MEASURED), so an
            # empty-named driver can never actually be ASSIGNED to any
            # tracked path — its mere presence in this enumeration already
            # settles "filtered" on its own, with no per-file match required
            # to confirm it. This loop exits immediately, via the subshell's
            # own `exit 3` (this loop runs as a pipeline's last element,
            # hence a subshell — its exit status lands in
            # ${names_pipe_status[1]}, read below), the moment an empty name
            # is seen, letting the caller learn this without ever needing the
            # empty string itself to survive being printed, captured, or
            # deduplicated at all.
            if [ -z "$name" ]; then
                exit 3
            fi
            [ -z "${seen[$name]:-}" ] || continue
            seen[$name]=1
            printf '%s\n' "$name"
        done
    # DEFECT FIX (owner-reported, 2026-09-24): the whole ${PIPESTATUS[@]}
    # array must be captured by ONE statement, not two. `config_status=...`
    # is itself a simple command; running it replaces $? — and PIPESTATUS
    # along with it, collapsing it to that one assignment's own single-entry
    # status — before a following `loop_status=...` line ever gets to read
    # index 1, which is then unset under this script's own `set -u`. MEASURED
    # directly: this crashed every invocation with "PIPESTATUS[1]: unbound
    # variable" the instant this function was reached, taking the whole
    # preview down with it. Fixed by capturing the entire array in a single
    # array-assignment first — the same one-statement idiom
    # _tmuxai_git_has_clean_filter and _tmuxai_git_has_submodule (both below)
    # already use for their own PIPESTATUS reads — and only then reading the
    # individual indices back out of that already-captured copy, which is
    # plain array indexing and never touches PIPESTATUS itself again.
    names_pipe_status=("${PIPESTATUS[@]}")
    config_status="${names_pipe_status[0]}"
    loop_status="${names_pipe_status[1]}"

    if [ "$loop_status" -eq 3 ]; then
        return 3
    fi
    if [ "$config_status" -eq 1 ]; then
        return 1
    fi
    if [ "$config_status" -ne 0 ]; then
        return 2
    fi
    return 0
}

# _tmuxai_git_has_clean_filter PATH — DEFECT FIX (security audit,
# 2026-09-24), used by the T020 git block immediately below.
#
# A repository can assign a content filter to a tracked path through a
# COMMITTED .gitattributes file, then name that filter's actual clean
# command only in its own repository-LOCAL config (filter.<name>.clean).
# git runs that command itself, as this script's user, while deciding
# whether a filtered path is modified — during the ordinary `git status`
# call below. This is a THIRD, independent execution route through that
# call, alongside core.fsmonitor and the post-index-change/core.hooksPath
# hooks (both already closed, on git's own command line, in the block
# below). Unlike those two, NO command-line override closes this route:
# the filter's NAME is the attacker's own choice, so there is no fixed
# config key this script could blank out in advance the way
# `-c core.fsmonitor=` or `-c core.hooksPath=/dev/null` blank out a route
# with a fixed name. The owner's decision (recorded in full on git_dirty's
# "unknown" sentinel, scripts/lib.sh's render_info) is to close it by
# detection instead: never run the working-tree comparison at all once a
# repository assigns a filter to any tracked path.
#
# Detecting the assignment must not itself run anything the repository
# chose, so this asks git to RESOLVE the gitattributes it would use,
# rather than comparing any file's content or parsing .gitattributes by
# hand: `ls-files -z` is a pure index listing (no content read, no filter
# invoked), and `check-attr --stdin -z filter` resolves the "filter"
# attribute for each of those paths the way git itself would — following
# every place an attribute can be assigned (a top-level .gitattributes, a
# nested one in any subdirectory, and the repository's own private
# $GIT_DIR/info/attributes, per gitattributes(5)) rather than this script
# picking just one of those files to read. Neither call compares working
# tree content against anything, so neither can run a clean filter.
#
# Both are scoped to _tmuxai_git_filter_scope_root's OWN root, not $path
# directly (the subtree-scope fix above), and both carry the identical two
# command-line overrides the status call below already uses: this defect's
# own premise is that a hostile repository chooses what a git invocation
# runs through its own repository-LOCAL config, and that is exactly as true
# of `ls-files` and `check-attr` as it is of `status` — core.fsmonitor and
# core.hooksPath are not status-specific settings.
#
# PERFORMANCE FIX (owner-reported regression, 2026-09-24): the DISTINCT-
# driver-name walk used to happen here, one git-config round trip per
# distinct attribute value discovered by a bash loop over every tracked
# path (_tmuxai_git_driver_configured, removed — see
# _tmuxai_git_configured_filter_driver_names above for the measured cost and
# the replacement design). The question is answered the other way round
# now: _tmuxai_git_configured_filter_driver_names enumerates every driver
# NAME that actually has a clean or process command configured — cheap,
# config-only, no per-file cost — and when that list is empty (the ordinary
# case: no driver configured at all), no filter can possibly run for any
# path regardless of what any .gitattributes assigns, so the per-file scan
# below is skipped entirely. This is the identical ground-truth check the
# removed function performed (a name is real only when git config itself
# says filter.<name>.clean/.process is set, never git's own sentinel
# wording "unspecified"/"unset" for an unassigned attribute — the
# name-collision fix, tests/cases/preview-git-filter-name-collision-
# bypass.sh), just computed from the configured side first instead of the
# assigned side, which is what makes skipping the ordinary case possible.
#
# When at least one driver IS configured, this still must learn whether any
# tracked path is actually assigned to one of those names — the per-file
# question _tmuxai_git_configured_filter_driver_names does not answer on
# its own. That is now one single pass performed by grep (a compiled tool)
# over check-attr's own NUL-delimited output, in place of the bash
# `while read -r -d ''` loop measured to cost ~5.2s of the ~10.4s the whole
# preview took against a 159,258-tracked-file repository. `-z` keeps every
# record NUL-delimited exactly as check-attr writes it (confirmed by direct
# test: `^` in a `-z` pattern anchors to each record's own start, not just
# the whole stream's); `-F` matches every driver name as a literal whole
# string, never a pattern — driver names are attacker-controlled (this
# task's own explicit requirement) and are never interpolated into a glob
# or regex; `-x` requires a WHOLE record to equal a driver name exactly, so
# a driver name that merely happens to be a substring of some unrelated
# path or value can never match. This is matched against every field of
# each path/attribute-name/value triple, not the value field alone — a
# tracked PATH that happens to share text with a configured driver name is
# therefore also flagged, which only makes the result more conservative
# ("a spurious match... only makes the result more conservative, which is
# safe" — this task's own instruction), never less.
#
# ls-files, check-attr and grep are all three still scoped to
# _tmuxai_git_filter_scope_root's OWN root, not $path directly (the
# subtree-scope fix), and the two git calls still carry the identical two
# command-line overrides the status call below uses, for the same reason as
# before: a hostile repository chooses what a git invocation runs through
# its own repository-LOCAL config, exactly as true of `ls-files` and
# `check-attr` as of `status`.
#
# PERFORMANCE FIX's own exit-status handling folds in a FAIL-OPEN DEFECT
# FIX (independent security audit, 2026-09-24) found in the code this
# replaces: the old loop above simply never ran when `ls-files`/`check-attr`
# produced no output for ANY reason — a genuinely empty/non-existent
# repository, but equally a git process that errored or was killed
# mid-stream — and both cases fell through to the same `has_filter=1`
# ("no filter") default, so a genuine failure silently ran the real status
# comparison unguarded. This version distinguishes them explicitly, via
# ${PIPESTATUS[@]} captured immediately after the pipeline (before any
# other command can overwrite it): a non-zero exit from either git call, or
# from grep itself, that is not grep's own documented "no match" (1) is
# treated as ambiguous and resolves to "has a filter" (return 0) — fail
# closed, never open, exactly as _tmuxai_git_configured_filter_driver_names
# above already does for the config-enumeration step, and matching this
# task's own explicit instruction. Only a clean "config enumeration found
# nothing" or "both git calls exited 0 and grep found no exact match"
# resolves to "no filter."
#
# DEFECT FIX (security audit, 2026-09-24): this used to write
# _tmuxai_git_configured_filter_driver_names's own output to a second
# `mktemp` file (names_file), check `[ -s "$names_file" ]` for emptiness,
# and pass the file straight to `grep -f` below — removed with `rm -f` at
# every one of this function's own return points, the identical leak-on-
# kill exposure _tmuxai_git_configured_filter_driver_names itself had (see
# that function's own DEFECT FIX comment for the measurement). Fixed the
# same way: nothing is ever written to a file here either.
#
# NARROW REFINEMENT (security audit, 2026-09-24), superseding the paragraph
# a prior fix left here: this used to call
# _tmuxai_git_configured_filter_driver_names TWICE — once with its output
# discarded (>/dev/null), to learn from THAT call's own exit status alone
# whether anything is configured at all, and, only when it was, a SECOND
# time streamed directly into `grep -f`'s own argument via process
# substitution. That second call's own exit status was never inspected —
# only whatever text (if any) it happened to produce. A second call is a
# second, independent chance for `git config` to fail or be killed; if it
# did, after the FIRST call had just confirmed a driver exists, `grep -f`
# was silently handed an empty pattern file, matched nothing, and this
# function concluded "no filter" — fail-open, reopening precisely the
# defect the surrounding FAIL-OPEN DEFECT FIX above exists to close, just
# one call later than the one that fix already covers.
#
# Fixed by calling _tmuxai_git_configured_filter_driver_names exactly ONCE,
# capturing its own stdout into a variable and reading its exit status from
# that SAME call, per that function's own NARROW REFINEMENT comment above
# (which also explains why capturing its output into a variable is now
# safe: every name it prints is non-empty, newline-terminated, and
# guaranteed free of embedded newlines by git's own config-key grammar). The
# distinct "empty name configured" return value (3) that function now
# reports removes the need for this function to ever match an empty
# pattern: an empty-named driver's mere presence already settles "filtered"
# on its own (git's attribute syntax cannot assign the empty string as a
# filter value, so no tracked path could ever actually be assigned to it —
# see that function's own comment), which is also what removes the "two
# different questions from two different calls" split this paragraph used
# to describe — there is now only one call, and one set of answers, to keep
# in sync with each other. With only one call left, the prior paragraph's
# own "ACCEPTED, NARROW RESIDUAL" non-atomicity note no longer applies —
# there is no longer a second call for a repository's own configuration to
# race against.
_tmuxai_git_has_clean_filter() {
    local path="$1"
    local root names names_status

    root=$(_tmuxai_git_filter_scope_root "$path")

    names=$(_tmuxai_git_configured_filter_driver_names "$root")
    names_status=$?
    if [ "$names_status" -eq 2 ]; then
        # Enumeration itself failed ambiguously — fail closed exactly as
        # _tmuxai_git_configured_filter_driver_names's own contract
        # documents.
        return 0
    fi
    if [ "$names_status" -eq 1 ]; then
        # No driver anywhere in this repository's own configuration has a
        # clean or process command set. No content filter can possibly run
        # for any path regardless of what any .gitattributes assigns, so
        # there is nothing left to detect — the per-file scan is skipped
        # entirely, which is the whole performance win for the ordinary
        # case.
        return 1
    fi
    if [ "$names_status" -eq 3 ]; then
        # A driver is configured under the empty name. No tracked path can
        # ever actually be assigned to it (git's attribute syntax cannot
        # assign the empty string as a filter value), so its mere presence
        # in the enumeration already settles "filtered" — no per-file match
        # needed to confirm it.
        return 0
    fi

    # DEFECT FIX (owner-reported, 2026-09-24): $names_status -eq 0 is only
    # ever supposed to mean "at least one non-empty name was printed" —
    # _tmuxai_git_configured_filter_driver_names's own contract, and true
    # given git's own --get-regexp already filtered for exactly the two key
    # suffixes this function's case statement recognises. But trusting that
    # invariant blindly, with no check of its own here, is exactly the shape
    # of defect this whole narrow refinement exists to close: if $names ever
    # came back empty despite a reported success — lost, truncated, or
    # inconsistent with its own status for any reason, including a defect in
    # this file no one has found yet — the grep call below would be handed a
    # single empty pattern, which cannot exact-match any of check-attr's own
    # non-empty path/attribute/value records, so it would match nothing and
    # this function would conclude "no filter": fail-open. Guarded instead:
    # an empty $names paired with a reported success is treated the same as
    # any other enumeration inconsistency, fail closed, never trusted at face
    # value.
    if [ -z "$names" ]; then
        return 0
    fi

    git -c core.fsmonitor= -c core.hooksPath=/dev/null \
        -C "$root" ls-files -z 2>/dev/null \
        | git -c core.fsmonitor= -c core.hooksPath=/dev/null \
            -C "$root" check-attr --stdin -z filter 2>/dev/null \
        | grep -z -F -x -q -f <(printf '%s\n' "$names")
    local pipe_status=("${PIPESTATUS[@]}")

    local ls_status="${pipe_status[0]}" attr_status="${pipe_status[1]}" \
        grep_status="${pipe_status[2]}"

    if [ "$ls_status" -ne 0 ] || [ "$attr_status" -ne 0 ]; then
        return 0
    fi
    if [ "$grep_status" -eq 1 ]; then
        return 1
    fi
    return 0
}

# _tmuxai_git_has_submodule PATH — DEFECT FIX (security audit, 2026-09-24),
# used by the T020 git block immediately below alongside
# _tmuxai_git_has_clean_filter.
#
# MEASURED (tests/cases/preview-git-submodule-filter-executed.sh): ordinary
# `status` at a superproject's own root, or any of its ordinary
# subdirectories, also checks each of the superproject's submodules for
# their own dirty state — which means git running INSIDE the submodule's own
# working tree and consulting the submodule's OWN attributes and OWN local
# configuration, exactly as it would for any ordinary repository. A
# submodule can therefore carry its own committed .gitattributes assigning a
# content filter to one of its own tracked paths, with its own
# repository-LOCAL filter.<name>.clean naming an external command — and
# _tmuxai_git_has_clean_filter, scoped to the superproject's own tracked
# paths, never sees it: `ls-files` reports a submodule as one opaque gitlink
# entry, never the submodule's own tracked file contents, no matter how wide
# that detection's own scope is (the whole-repository fix above still does
# not reach inside a submodule).
#
# No detection scheme closes the execution route itself the way the
# filter-name and subtree-scope fixes do — that would mean recursing into
# the submodule's own repository and repeating the entire filter-detection
# check there, the same problem `status` itself has, just moved one layer
# up, and this task's own instruction is explicit: don't improvise that.
# The execution route is closed below, on the status call itself, with
# `--ignore-submodules=all` — a command-line flag, MEASURED to stop the
# route outright (that test case's own not-executed assertions), which
# needs no knowledge of what any submodule contains.
#
# This function's only job is the RENDERING question `--ignore-submodules`
# leaves open, not the execution one: once submodule inspection is turned
# off wholesale, a `status` compares only the superproject's own tracked
# files and can come back "clean" even though an entire submodule's worth of
# state was never looked at — a true claim about the files it checked, but
# a misleading one about the directory as a whole, for exactly the same
# reason the owner already rejected a false "clean" claim for the
# content-filter route (git_dirty's "unknown" sentinel, scripts/lib.sh's
# render_info). So this asks one more, non-recursive, non-executing
# question — does the repository (from _tmuxai_git_filter_scope_root's own
# whole-repository root, for the identical subtree-scope reason as the
# filter check above) contain ANY submodule at all — via `ls-files -z -s`,
# a pure index listing (mode, object id, stage, path; no content read, no
# filter invoked) whose leading MODE field is the fixed, well-known gitlink
# value "160000" for a submodule entry and something else for every ordinary
# file. Finding one routes this call through _tmuxai_git_branch_only exactly
# like a detected content filter does, regardless of whether that submodule
# itself assigns any filter — this script cannot tell the difference without
# the recursion it was told not to build, so it renders the same honest
# "branch shown, dirty unknown" outcome for either case.
#
# PERFORMANCE FIX (owner-reported regression, 2026-09-24): the record-by-
# record bash `while read -r -d ''` loop this function used to run over
# `ls-files -z -s` measured as the OTHER ~5.2s of the ~10.4s the whole
# preview took against a 159,258-tracked-file repository (see
# _tmuxai_git_configured_filter_driver_names's own comment, above, for the
# sibling measurement and the shared root cause — bash's own per-iteration
# loop overhead over hundreds of thousands of records, not git, which
# produced this call's own output in a fraction of a second). Unlike the
# filter check, there is no config-side shortcut available here — whether a
# repository contains a submodule is an index fact, not a configuration
# one — so this still has to look at every record, but does so with a
# single grep pass (a compiled tool) instead of a shell loop: `-z` keeps
# `ls-files -z -s`'s own NUL-delimited records intact, `^160000 ` anchors to
# the fixed, well-known gitlink mode at each record's own start (confirmed
# by direct test that `^` in a `-z` pattern anchors per-record, not just to
# the whole stream), and `-q` asks only for a yes/no exit status, never
# reading further than the first match.
#
# FAIL-OPEN DEFECT FIX (independent security audit, 2026-09-24): the code
# this replaces returned "no submodule" (1) whenever the loop below never
# ran — which happens identically whether `ls-files` legitimately produced
# no records (this directory is not a git repository, or a repository with
# no tracked files) or whether it errored or was killed partway through, an
# ambiguity indistinguishable from the loop's own vantage point. A silent
# "no submodule" for the latter case would let the status comparison below
# run unguarded exactly as the sibling filter-detection fail-open would.
# Fixed by checking `ls-files`'s own exit status directly (via
# ${PIPESTATUS[@]}, captured immediately after the pipeline, before any
# other command can overwrite it) rather than inferring success from the
# mere absence of a match: a non-zero exit is treated as ambiguous and
# resolves to "has a submodule" (return 0) — fail closed, never open,
# exactly as this task's own instruction requires. Only a clean "ls-files
# exited 0 and grep found no gitlink record" (grep's own documented "no
# match" exit status, 1) resolves to "no submodule."
_tmuxai_git_has_submodule() {
    local path="$1"
    local root

    root=$(_tmuxai_git_filter_scope_root "$path")

    git -c core.fsmonitor= -c core.hooksPath=/dev/null \
        -C "$root" ls-files -z -s 2>/dev/null \
        | grep -zqE '^160000 '
    local pipe_status=("${PIPESTATUS[@]}")

    local ls_status="${pipe_status[0]}" grep_status="${pipe_status[1]}"

    if [ "$ls_status" -ne 0 ]; then
        return 0
    fi
    if [ "$grep_status" -eq 1 ]; then
        return 1
    fi
    return 0
}

# _tmuxai_git_branch_only PATH — DEFECT FIX (security audit, 2026-09-24),
# used by the T020 git block immediately below whenever
# _tmuxai_git_has_clean_filter reports a filter assignment. Writes
# "branch\tunknown\n" to standard output, the same "branch\tdirty" shape
# parse_git_status writes, so its caller can treat the result identically
# either way — except dirty is always the fixed "unknown" sentinel here,
# since no comparison was ever run to produce a real "0" or "1"
# (scripts/lib.sh's render_info documents the third rendering this
# sentinel gets).
#
# Obtaining the branch here must likewise not compare working tree content
# against anything, so this never calls `status`: `symbolic-ref --short
# HEAD` reads HEAD's own symbolic target, and `rev-parse --short HEAD`
# (the fallback, for a detached HEAD) resolves a ref to an object id —
# both pure ref/object-database lookups, neither one reads a tracked
# file's content or can invoke a clean filter. Same two command-line
# overrides as every other git call in this file, for the same reason.
_tmuxai_git_branch_only() {
    local path="$1"
    local branch

    branch=$(git -c core.fsmonitor= -c core.hooksPath=/dev/null \
        -C "$path" symbolic-ref --quiet --short HEAD 2>/dev/null)
    if [ -z "$branch" ]; then
        branch=$(git -c core.fsmonitor= -c core.hooksPath=/dev/null \
            -C "$path" rev-parse --short HEAD 2>/dev/null)
    fi

    if [ -z "$branch" ]; then
        printf 'not available\t\n'
    else
        printf '%s\tunknown\n' "$branch"
    fi
}

# _tmuxai_read_length_prefixed_path FILE — pure read, no tmux/git call.
# Reads back a file whose first line is a byte length followed by that many
# raw path bytes (the lock file's own format below, and the git-status
# memo's — same technique, same reason: a path may legally contain a tab or
# newline, so it is never split on either). Writes the recovered path to
# standard output; writes nothing (and the caller sees an empty string) when
# FILE is absent or its header does not parse.
#
# $header, once captured via command substitution, has had its own trailing
# newline stripped — its length is the header LINE's length minus one. The
# path's first byte therefore sits at header-line-length + 1, i.e. two past
# $header's own (already-stripped) length, which is what `tail -c "+N"`
# needs as N (tail's own "+N" starts AT byte N, 1-indexed, not after it).
_tmuxai_read_length_prefixed_path() {
    local file="$1"
    local header pathlen header_bytes

    [ -f "$file" ] || return 1
    header=$(head -n 1 -- "$file" 2>/dev/null)
    case "$header" in
        '' | *[!0-9]*) return 1 ;;
    esac
    pathlen="$header"
    header_bytes=$(($(printf '%s' "$header" | wc -c) + 2))
    tail -c "+$header_bytes" -- "$file" 2>/dev/null | head -c "$pathlen"
}

# --git-worker mode: the background half of T020's dispatch, below. A real
# pane reference always starts with "%" (tmux's own #{pane_id} format), so
# this literal can never collide with one. Dispatched via `tmux run-shell
# -b` (see T020's own comment for why), never invoked directly by a user.
# Runs the identical lookup the ordinary path below runs, then publishes to
# the memo ONLY if the lock still names this exact worker's own path —
# otherwise a newer dispatch has already superseded it, and this worker
# abandons silently rather than clobbering the fresher result (data-
# model.md's Memoized Git Lookup). Never calls tmux.
#
# SECURITY FIX (code review, 2026-09-25): the target directory path used to
# be this mode's own third argv word — but a `tmux run-shell -b "<command
# string>"` invocation is passed through tmux's own FORMATS expansion
# before tmux ever executes it (tmux(1), run-shell), and shell_quote (T020,
# below) only defends against the SHELL parsing that command string; it
# does nothing against tmux's own "#"-based format syntax. MEASURED against
# a real tmux 3.7b server: a directory literally containing "#Home" was
# silently rewritten to "<hostname>ome" before this worker ever received
# it, "a##b" became "a#b", and "x#{y}" became "x" — so the lock-ownership
# check below (comparing the path this worker was actually given against
# the lock's own recorded path) correctly refused to publish for a path it
# was never actually given, and nothing ever redispatched a corrected
# attempt, so that directory stayed on "pending" forever, redispatching and
# failing identically roughly every 30 seconds. `#(shell command)` syntax
# is a related, narrower risk — tmux can run an embedded command during
# format expansion — not reproduced under `-b` in 60 trials, but not
# something to rely on as safe either.
#
# Fixed by never putting the path on the dispatched command line at all:
# this mode's own argv now carries only the two fixed, non-directory-
# derived cache file paths (both always under $_tmuxai_cache_dir, never
# derived from directory or pane content, so neither is subject to this
# risk in the first place). The target path is instead read back from the
# lock file — the exact bytes the dispatcher (T020, below) wrote,
# length-prefixed, immediately before dispatch — using the same
# length-prefixed reader the lock-ownership check already relies on.
if [ "${1:-}" = '--git-worker' ]; then
    _tmuxai_worker_memo_file="${2:-}"
    _tmuxai_worker_lock_file="${3:-}"

    _tmuxai_worker_path=$(_tmuxai_read_length_prefixed_path \
        "$_tmuxai_worker_lock_file")

    if [ -n "$_tmuxai_worker_path" ]; then
        if _tmuxai_git_has_clean_filter "$_tmuxai_worker_path" \
            || _tmuxai_git_has_submodule "$_tmuxai_worker_path"; then
            _tmuxai_worker_result=$(_tmuxai_git_branch_only \
                "$_tmuxai_worker_path")
        else
            _tmuxai_worker_result=$(git -c core.fsmonitor= \
                -c core.hooksPath=/dev/null -C "$_tmuxai_worker_path" \
                status --porcelain --branch --ignore-submodules=all \
                2>/dev/null | parse_git_status)
        fi
        IFS=$'\x1f' read -r _tmuxai_worker_branch _tmuxai_worker_dirty \
            <<<"${_tmuxai_worker_result//$'\t'/$'\x1f'}"

        # Re-read the lock rather than reuse the value already captured
        # above: this is the self-abandon check (data-model.md's Memoized
        # Git Lookup) — if a newer dispatch has since overwritten the lock
        # with a DIFFERENT path, this worker's own result is stale and must
        # never be published.
        _tmuxai_worker_lock_path=$(_tmuxai_read_length_prefixed_path \
            "$_tmuxai_worker_lock_file")
        if [ -n "$_tmuxai_worker_lock_path" ] \
            && [ "$_tmuxai_worker_lock_path" = "$_tmuxai_worker_path" ]; then
            _tmuxai_worker_path_len=$(printf '%s' "$_tmuxai_worker_path" \
                | wc -c)
            {
                printf '%s\t%s\t%s\n' "$_tmuxai_worker_path_len" \
                    "$_tmuxai_worker_branch" "$_tmuxai_worker_dirty"
                printf '%s\n' "$_tmuxai_worker_path"
            } | write_cache "$_tmuxai_worker_memo_file"
            rm -f -- "$_tmuxai_worker_lock_file" 2>/dev/null
        fi
    fi

    exit 0
fi

# CONSISTENCY FIX (code review, 2026-09-23): the digit-only guards below
# check character class, not magnitude — the same class of contract breach
# format_duration's own SECONDS guard was given an explicit digit-count
# limit for (scripts/lib.sh, T039), and preview_body_height (scripts/lib.sh)
# now carries the identical guard. $FZF_PREVIEW_COLUMNS/$FZF_PREVIEW_LINES
# are, in production, always fzf's own reported terminal dimensions, so an
# absurdly long digit string is not reachable in normal operation, but left
# unchecked here it would still reach the inline arithmetic below
# ($_tmuxai_info_height in particular) and wrap or make the shell emit an
# arithmetic error into the preview window — exactly what the digit-count
# guard elsewhere in this codebase exists to prevent. 18 digits, the same
# ceiling used at both of those other call sites, stays comfortably below
# bash's 64-bit signed overflow boundary (19 digits) for every value either
# variable could actually hold.
_tmuxai_preview_columns="${FZF_PREVIEW_COLUMNS:-}"
case "$_tmuxai_preview_columns" in
    '' | *[!0-9]*) _tmuxai_preview_columns=80 ;;
esac
if [ "${#_tmuxai_preview_columns}" -gt 18 ]; then
    _tmuxai_preview_columns=80
fi
if [ "$_tmuxai_preview_columns" -le 0 ]; then
    _tmuxai_preview_columns=80
fi

_tmuxai_preview_lines_total="${FZF_PREVIEW_LINES:-}"
case "$_tmuxai_preview_lines_total" in
    '' | *[!0-9]*) _tmuxai_preview_lines_total=15 ;;
esac
if [ "${#_tmuxai_preview_lines_total}" -gt 18 ]; then
    _tmuxai_preview_lines_total=15
fi
if [ "$_tmuxai_preview_lines_total" -le 0 ]; then
    _tmuxai_preview_lines_total=15
fi

# DEFECT FIX (security audit, 2026-09-23): a flat floor($FZF_PREVIEW_LINES
# * 20 / 100) was measured giving only 2 of render_info's 7 lines at the
# popup's own 15-row minimum terminal (scripts/popup.sh's
# _tmuxai_popup_min_height), 5 at a 30-row terminal, 6 at 40 rows, and all
# 7 only around 50 rows — silently dropping the working directory, title,
# git branch and pid at every terminal size people actually use, though
# FR-007 requires all seven to be shown.
#
# Fix: reserve a fixed minimum for what must stay visible beneath the
# information area — one line for the rule (FR-002) plus one line of
# actual pane content, so the preview area is never entirely crowded out
# (no spec'd minimum for "a little" pane content, so kept to the smallest
# amount that still reads as "there is content down there") — and give the
# information area every remaining line, up to render_info's fixed 7 lines
# but never more (asking for more buys nothing: render_info's own output
# is only ever 7 lines long, contracts/interfaces.md section 3). At a
# generously-sized terminal this already converges to "roughly a fifth"
# once 7 lines is itself less than a fifth of the preview height — the
# departure from a flat fifth only matters, and only triggers, on the
# smaller terminals where that flat proportion was the thing cutting
# fields the spec requires.
#
# Which fields give way first when even this cannot be honoured (a
# terminal shorter than 7 + the 2-line reserve) is decided entirely by
# render_info's own fixed emission order (contracts/interfaces.md section
# 3) — status+duration, name, session/window/pane, working directory,
# title, git, pid+command last — since `head -n` below keeps only that
# many lines from the front. The fields dropped under pressure are always
# the ones render_info already lists last; nothing here re-orders or
# re-prioritises them.
_tmuxai_info_full_lines=7
_tmuxai_info_reserve=2
_tmuxai_info_height=$((_tmuxai_preview_lines_total - _tmuxai_info_reserve))
if [ "$_tmuxai_info_height" -gt "$_tmuxai_info_full_lines" ]; then
    _tmuxai_info_height=$_tmuxai_info_full_lines
fi
if [ "$_tmuxai_info_height" -lt 0 ]; then
    _tmuxai_info_height=0
fi

# See this script's own top-of-file comment for why this figure exists at
# all (the UI defect it fixes) and preview_body_height's own comment
# (scripts/lib.sh) for the arithmetic itself.
_tmuxai_body_height=$(preview_body_height "$_tmuxai_preview_lines_total" \
    "$_tmuxai_info_height")

# The same two cache files scripts/list-agents.sh (state.tsv) and this
# script (git-status.tsv, new) share under the user's cache directory
# (contracts/interfaces.md section 5; research.md R4's "why this is a
# second cache file, deliberately"). This script never writes state.tsv —
# only reads it, via read_cache, gaining a reader relationship it did not
# have before (data-model.md's "Relationship to existing entities"). It is
# the only writer of git-status.tsv. mkdir -p mirrors list-agents.sh's own
# defensive creation, in case this script is ever the first thing to run
# against a fresh cache directory.
_tmuxai_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/tmuxai"
_tmuxai_state_cache_file="$_tmuxai_cache_dir/state.tsv"
_tmuxai_git_cache_file="$_tmuxai_cache_dir/git-status.tsv"
# In-flight/staleness marker for the background git dispatch below (T020) —
# a sibling of the memo, same directory, same length-prefixed path format
# (_tmuxai_read_length_prefixed_path, above).
_tmuxai_git_lock_file="$_tmuxai_cache_dir/git-status.lock"
mkdir -p "$_tmuxai_cache_dir" 2>/dev/null

# Format for the three Claude hook pane options; see scripts/list-agents.sh
# for the sanitising it performs and why its ranges are spelled that way
# (the pin keeps digits, colon, semicolon and bytes >= 0x80; the reader checks
# it by exact equality, and "|" and newline never survive).
_tmuxai_claude_opts_format=$'#{s![^0-9]!!:@tmuxai-claude-pending}|#{s![\x01-/<-\x7f]!!:@tmuxai-claude-pin}|#{s![^0-9]!!:@tmuxai-claude-bg}'

pane_ref="${1:-}"

if [ -z "$pane_ref" ]; then
    echo "tmuxai: no pane selected"
    exit 0
fi

# T018 (tasks.md; contracts/interfaces.md section 4): the seven metadata
# fields FR-007 needs beyond state/duration/git, gathered with one
# tmux display-message call, not one per field — the same
# single-format-string-per-call discipline scripts/list-agents.sh and
# scripts/popup.sh already use elsewhere. An empty session_name in the
# result is the same "pane is gone" signal scripts/popup.sh's own T030
# vanished-pane check already established (measured live: a missing target
# exits zero with every field expanded empty, so exit status alone cannot
# signal "gone") — checked here before anything else is attempted, and
# reused for both regions of the composed stream, replacing the
# capture-pane-only vanished check the Story 1 placeholder relied on
# (FR-014, research.md R10 — one combined check, not two independently-
# derived ones that could disagree).
#
# DEFECT FIX (security audit, 2026-09-23): the format string above used to
# join these seven fields with a literal tab, then convert tabs to the
# Unit Separator (0x1F) afterwards, the same idiom _tmuxai_split_tab_line's
# own comment (scripts/lib.sh) describes for a record this script already
# controls the shape of (a cache line). MEASURED, this metadata line is a
# different case: #{pane_current_path} is filesystem-supplied free text this
# plugin does not control, and a directory name may legally contain a
# literal tab on this platform — a tab inside an EARLIER field (title, in
# the reproduction) is indistinguishable from the format string's own field
# separator once both are the same byte, so the split-after-the-fact shifted
# every later field left by one: attacker-chosen text was measured landing
# on the line labelled "pane pid ... command", and the real command and pid
# were measured concatenated into a single field. Sanitising inside
# render_info (scripts/lib.sh, T035/T036) runs too late to help: it operates
# on whichever variable already ended up holding the wrong text.
#
# Fixed by asking tmux itself to join the seven fields with 0x1F rather than
# a tab: 0x1F is not tab, space or newline, so it does not fall into bash
# read's "IFS whitespace" collapsing behaviour _tmuxai_split_tab_line's own
# comment warns about, and unlike a tab it is not a byte any of these seven
# fields could plausibly contain in ordinary use (no real session name,
# window name, pane title, command name or filesystem path is expected to
# contain a raw Unit Separator). "Plausibly" is doing real work in that
# sentence, not "impossibly" — a path is still free text this plugin does
# not control, so the fix does not stop at picking an unlikelier byte: the
# number of 0x1F bytes actually returned is counted and compared against the
# 6 separators seven fields must produce. A count of exactly 6 is the only
# input this script can split unambiguously; any other count means at least
# one field's own content still collided with the separator, and per the
# constitution ("User-facing errors MUST be a single readable line... never
# a raw stack trace or shell trace dump") the fields are not displayed with
# unknown-but-possibly-wrong assignments — this script already has exactly
# this precedent for a metadata problem it cannot resolve, the vanished-pane
# message a few lines below, so the same shape of message is used here
# rather than inventing a second way to fail.
#
# This narrows contracts/interfaces.md section 4's documented format
# string — that document's own separate update to show the Unit Separator
# join instead of a literal tab between placeholders has since been made,
# so no further documentation update is pending here.
_tmuxai_meta_format=$'#{session_name}\x1f#{window_index}:#{window_name}\x1f#{pane_index}\x1f#{pane_current_path}\x1f#{pane_title}\x1f#{pane_current_command}\x1f#{pane_pid}'
_tmuxai_meta=$(tmux display-message -p -t "$pane_ref" "$_tmuxai_meta_format" 2>/dev/null)

# A totally failed display-message call (no tmux server, for instance)
# produces no output at all, exactly as before this fix: treated the same
# "pane is gone" way it always was (research.md R10's own note that exit
# status alone cannot signal "gone" already covers this case, since a
# missing target's own successful-but-empty-fields output reaches the same
# message via the session-empty check below).
if [ -z "$_tmuxai_meta" ]; then
    echo "tmuxai: that pane is gone"
    exit 0
fi

# DEFECT FIX (code review, 2026-09-23): the separator count below is taken
# over the whole of $_tmuxai_meta, but the `read -r ... <<<"$_tmuxai_meta"`
# split further down only ever consumes ONE physical line — a here-string
# still hands `read` a stream `read` stops reading at the first literal
# newline it finds, exactly like the outer loops elsewhere in this file and
# in lib.sh. #{pane_current_path} and #{pane_title} are free text this
# plugin does not control and can legally contain an embedded newline.
# MEASURED: a newline inside an early field (path, in the reproduction)
# left the 0x1F count still exactly 6 — the newline does not add or remove
# a single 0x1F byte, so the count check alone passed it — while the
# `read` below then silently stopped at that newline: the field carrying it
# came out truncated, and every field after it (title, command, pid) came
# out empty, with no error at all. An empty command in particular then made
# waiting_matched read as "not waiting" regardless of the pane's real
# state, and the truncated path was handed straight to `git -C`.
#
# Fixed by treating an embedded newline anywhere in the metadata as the
# same unusable input the separator count already guards against, reusing
# the one message that already exists here rather than adding a second one
# — a newline can never be part of a well-formed metadata line to begin
# with, so this needs no separate count of its own.
case "$_tmuxai_meta" in
    *$'\n'*)
        echo "tmuxai: pane metadata could not be read"
        exit 0
        ;;
esac

_tmuxai_meta_no_unit_sep="${_tmuxai_meta//$'\x1f'/}"
_tmuxai_meta_sep_count=$((${#_tmuxai_meta} - ${#_tmuxai_meta_no_unit_sep}))
if [ "$_tmuxai_meta_sep_count" -ne 6 ]; then
    echo "tmuxai: pane metadata could not be read"
    exit 0
fi

IFS=$'\x1f' read -r session window pane path title command pid <<<"$_tmuxai_meta"

if [ -z "$session" ]; then
    echo "tmuxai: that pane is gone"
    exit 0
fi

# `tmux capture-pane -p -e -t "$pane_ref"` is a pure read (confirmed at the
# level of tmux's own source, 001/002): it sends no input, does not move the
# pane's own scroll position, and does not affect the running program. -p
# prints to stdout instead of a paste buffer; -e preserves the SGR colour
# and attribute escape sequences the contract asks for. No -S/-E: exactly
# one screenful, never scrollback — the same bound scripts/list-agents.sh's
# own capture already uses, for the same reason (that file's own comment
# above `_tmuxai_pane_format`).
#
# DEAD-WEIGHT FIX (code review, 2026-09-23): this capture used to be bounded
# with `-S "-N"` to a few hundred lines of scrollback (N=200), on the
# premise that it might back a useful "peek." MEASURED: this capture has
# exactly two remaining consumers, neither of which reads more than the
# visible screen — the vanished-pane existence check immediately below
# (capture-pane either succeeds or it does not; how much scrollback was
# requested is irrelevant to that), and waiting_matched (scripts/lib.sh) via
# strip_sgr, which only ever inspects the last 5 lines of whatever is
# passed to it. Since tail -n 5 reads from the END of the captured content
# regardless of how far back capture-pane reached, the 200-line bound never
# changed either consumer's result — it only made this capture pull and
# transfer up to 200 extra scrollback lines, once a second, per agent pane,
# for nothing. Removed rather than shrunk: with no consumer reading beyond
# the visible screen, list-agents.sh's own no-bound convention is exactly
# right here too, not a smaller magic number.
#
# T034 (001/002), retained as the fallback vanished-pane signal for the rare
# race where a pane disappears between the display-message call above and
# this one: capture-pane against a missing target exits non-zero and prints
# nothing to standard output (only "can't find pane: ..." to standard
# error, discarded here in favour of the one readable line the constitution
# requires).
#
# T019 (tasks.md; research.md R5, data-model.md's Agent Detail): this
# capture backs the vanished-pane check immediately below and, via
# waiting_matched, the current Activity State. It no longer backs the
# printed body directly — DEFECT FIX (UI, 2026-09-23, see this script's
# top-of-file comment): a fixed-size, top-anchored capture like this one is
# exactly the wrong shape for "what is the pane doing right now," so the
# body is captured separately near the end of this script, bounded to the
# space actually available and anchored to the pane's current bottom. This
# capture stays as it was for the two jobs it still does: existence
# (capture-pane against a missing target fails, handled below) and Activity
# State, which only ever inspects the last 5 lines anyway (waiting_matched,
# scripts/lib.sh) and so needs no more than this already provides.
if ! content=$(tmux capture-pane -p -e -t "$pane_ref" 2>/dev/null); then
    echo "tmuxai: that pane is gone"
    exit 0
fi

# T019: state and its duration, reusing work already done above rather than
# a new capture. The agent name waiting_matched needs is the reported
# command field (#{pane_current_command}) T018 already gathered; read_cache
# (lib.sh, unchanged) looks up this pane_ref's changed_at from the same
# state.tsv scripts/list-agents.sh already writes every tick; classify_state
# (lib.sh, unchanged) turns the two into the same working/waiting/done value
# list-agents.sh would have computed. now - changed_at is the elapsed
# duration, the same convention list-agents.sh's own ticks_since_change
# already uses (this plugin refreshes once a second, so a tick count and a
# second count are the same figure). No cache entry yet for this pane_ref
# (the file is missing, or this pane simply has not been through a
# list-agents.sh tick since the popup opened) degrades the same tolerant
# way classify_state and format_duration already do for a blank input,
# rather than inventing a new fallback: an empty duration_seconds reads as
# "done" and "n/a", never an error.
#
# Because this script already re-runs on every every(1) reload tick,
# regardless of whether the selection moved (research.md R1), the elapsed
# figure computed here is simply fresher on every invocation — the whole
# information area stays live for free, with no new bind of any kind.
#
# DEFECT FIX (security audit, 2026-09-23): unlike scripts/list-agents.sh,
# which only ever reaches waiting_matched with an agent name
# filter_valid_rows has already validated against the recognised three-name
# table (contracts/interfaces.md section 3), this script passes $command
# straight through unvalidated. waiting_matched's own contract
# (scripts/lib.sh) promises it degrades safely for "an agent name not in
# the table at all" — but that promise does not hold for the specific case
# of the empty string: MEASURED directly, `${_tmuxai_agents[$agent]:-}`
# with agent="" raises bash's own "bad array subscript" diagnostic naming
# lib.sh and a line number, to standard error, even under `:-`'s
# suppression. fzf routes a preview command's standard error into the same
# preview pane (research.md, given premise), so that raw shell diagnostic
# was measured landing on screen — the exact "raw shell trace" the
# constitution forbids. #{pane_current_command} was measured reporting
# empty for a pane that has died between refreshes under tmux's
# remain-on-exit option, so this is reachable with no attacker involved,
# not merely a theoretical input.
#
# STALE (corrected, code review, 2026-09-23): this paragraph used to say the
# guard is implemented here because "this script may only edit itself, not
# lib.sh." That constraint no longer holds and, per this same repository's
# own history, was never permanent: waiting_matched (scripts/lib.sh) has
# since gained this exact guard itself (that function's own "T033
# convergence" comment, lib.sh), skipping its table lookup for an empty
# agent name the same way the block below does. lib.sh's own comment
# already describes this script's copy correctly — redundant, kept as
# harmless defence in depth, not evidence lib.sh still lacks the fix. The
# guard below stays for the same reason: skip the call entirely for an
# empty name (which can never match any agent's waiting signature anyway)
# and read straight as "not waiting," the same outcome a non-empty
# unrecognised name already gets from waiting_matched itself today
# (confirmed: only the empty string triggers the diagnostic, any other
# unrecognised name degrades safely exactly as documented) — this script's
# own guard simply no longer needs crediting as the only place the empty-
# name case is handled.
#
# DEFECT FIX (code review, 2026-09-23): $content above is captured with
# `-e`, preserving colour/attribute escape sequences, because the preview
# BODY (printed near the end of this script) needs those bytes for display.
# scripts/list-agents.sh's own capture (`tmux capture-pane -p -t
# "$pane_ref"`, no `-e`) has no such need and so never carries them.
# waiting_matched's fixed-string match (lib.sh) is exact, not styling-aware,
# so any in-band styling an agent's own renderer wraps around its waiting
# marker's characters defeats the match here while the lister's plain
# capture still matches it unstyled — MEASURED: the two regions disagreed
# on the same pane's Activity State at the same moment whenever a marker
# happened to be drawn with colour or another SGR attribute, which is
# exactly the kind of structural UI text a terminal interface styles in
# sub-spans (_tmuxai_agents' own waiting_match comment, lib.sh, already
# documents this as expected of these markers).
#
# Fixed by giving waiting_matched the same PLAIN basis the lister already
# uses, derived from a copy of the already-captured content rather than a
# second `tmux capture-pane` call: SGR sequences (`ESC [ ... <letter>`) are
# stripped from that copy before it reaches waiting_matched, via strip_sgr
# (scripts/lib.sh), while $content itself — and therefore the preview body
# printed below — keeps every styling byte exactly as captured. Matching
# input and display input need not be the same thing; only the matching
# basis needs to agree with the lister's.
#
# MOVED (code review, 2026-09-23): this used to be an inline `sed` transform
# in this script, the entire mechanism behind the fix described above while
# living somewhere tests/run.sh cannot reach (it only sources and exercises
# scripts/lib.sh). Now a named, directly-tested function in lib.sh
# (strip_sgr, tests/cases/strip-sgr.sh) — see that function's own comment for
# the rest of this rationale. No change to what is computed here, only to
# where it is defined and proven.
_tmuxai_content_plain=$(strip_sgr "$content")

if [ -n "$command" ]; then
    waiting=$(printf '%s' "$_tmuxai_content_plain" | waiting_matched "$command")
    working=$(printf '%s' "$_tmuxai_content_plain" | working_matched "$command")
else
    waiting=0
    working=0
fi

changed_at=""
cached_fingerprint=""
while IFS= read -r _tmuxai_cache_line; do
    IFS=$'\x1f' read -r _tmuxai_cache_pane _tmuxai_cache_fingerprint \
        _tmuxai_cache_changed <<<"${_tmuxai_cache_line//$'\t'/$'\x1f'}"
    if [ "$_tmuxai_cache_pane" = "$pane_ref" ]; then
        changed_at="$_tmuxai_cache_changed"
        cached_fingerprint="$_tmuxai_cache_fingerprint"
        break
    fi
done < <(read_cache "$_tmuxai_state_cache_file")

_tmuxai_now=$(date +%s)
case "$changed_at" in
    '' | *[!0-9]*) duration_seconds='' ;;
    *) duration_seconds=$((_tmuxai_now - changed_at)) ;;
esac

# Claude hook signals, OR-only exactly as in scripts/list-agents.sh (see the
# comment there for the option format and why it is fetched per pane). The
# pin is compared against the lister's cached fingerprint for this pane, not
# a fresh capture: the pin was matched against the lister's own plain
# capture, whereas $content here carries styling bytes. No cache entry means
# an empty fingerprint, so pending is then honoured only inside its grace.
if [ "$command" = "claude" ]; then
    _tmuxai_claude_opts=$(tmux display-message -p -t "$pane_ref" \
        "$_tmuxai_claude_opts_format" 2>/dev/null)
    IFS='|' read -r _tmuxai_claude_pending _tmuxai_claude_pin \
        _tmuxai_claude_bg <<<"$_tmuxai_claude_opts"
    if [ "$(claude_pending_flag "$_tmuxai_now" \
        "${_tmuxai_claude_pending:-}" "${_tmuxai_claude_pin:-}" \
        "$cached_fingerprint")" = 1 ]; then
        waiting=1
    fi
    if [ "$(claude_bg_flag "$_tmuxai_now" "${_tmuxai_claude_bg:-}")" = 1 ]; then
        working=1
    fi
fi

state=$(classify_state "$waiting" "$duration_seconds" "$working")

# T020 (tasks.md; research.md R4, data-model.md's "Memoized Git Lookup"):
# the memo-gated git lookup, the only place this feature invokes git and
# invoked at most once per selection change, never once per tick. This
# gate is load-bearing, not an optimisation (research.md R1 measured
# directly that the preview command re-runs once a second regardless of
# selection) — an ungated git call here would run once a second forever,
# exactly the cost FR-009 forbids.
#
# git-status.tsv is a single memo line, path\tbranch\tdirty, read
# directly rather than through read_cache: read_cache's own contract
# requires all three of its fields to be non-empty, but dirty is
# deliberately empty here whenever branch already carries parse_git_status's
# "not available" sentinel (contracts/interfaces.md section 3), so this
# file's shape does not fit read_cache's. A missing file reads exactly the
# same as "no memo yet" (data-model.md).
#
# DEFECT FIX (security audit, 2026-09-24): dirty also now carries a third
# possible value, the fixed string "unknown", written by
# _tmuxai_git_branch_only whenever _tmuxai_git_has_clean_filter finds a
# content filter assigned (below) — round-trips through this same memo
# line exactly like "0"/"1" already do, since it is still just the
# printf/write_cache call a few lines down and read back the same way on
# the next selection change; nothing about the memo's own shape had to
# change for a third dirty value to fit it.
#
# DEFECT FIX (owner-reported, 2026-09-24): the first field used to be
# $pane_ref, not $path — but a pane reference does not identify a
# directory, and the same pane can report a different
# #{pane_current_path} across invocations simply because the program
# running inside it changed directory. Keyed that way, a directory change
# under an unchanged pane, or a memo left over from an earlier popup
# session, both matched on the unchanged pane_ref and served a stale
# branch/dirty reading in place of the current directory's real one.
# Keying on $path instead ties the memo, and its invalidation, to the
# thing this lookup is actually about: which directory was last inspected.
# A memo written by the pre-fix format has a pane reference (e.g. "%2") in
# this field, which cannot equal a real filesystem path, so it is safely
# treated as "no memo yet" rather than misread.
#
# DEFECT FIX (owner-reported, 2026-09-24): "no memo has been recorded yet"
# and "the recorded memo is for the same directory as this time" used to be
# collapsed into one comparison, `$_tmuxai_memo_path != $path`. A pane kept
# on screen by tmux's remain-on-exit reports an EMPTY #{pane_current_path}
# (the empty-path branch below); on the very first invocation for such a
# pane, before any memo file exists, $_tmuxai_memo_path reads back empty
# too — the same empty string a missing/fresh cache file always yields.
# Comparing "" to "" is equal, so the gate wrongly read this as "memo
# already matches" and skipped the whole block, including the empty-path
# branch that sets the "not available" sentinel: git_branch and git_dirty
# were left exactly as the empty memo read them, both empty, which
# render_info (scripts/lib.sh) then renders as a blank branch next to the
# word "clean" — a false claim about a directory that was never examined.
# Fixed by tracking, separately, whether a memo file was actually read
# (_tmuxai_have_memo) rather than inferring "no memo yet" from an empty
# path string that a real memo can also legitimately hold.
#
# DEFECT FIX (security audit, 2026-09-24): the field-splitting above — every
# literal tab converted to 0x1F, then split into exactly three variables —
# is sound only as long as $path itself never contains a tab, and a
# directory name may legally contain one (the same fact this script's own
# T018 comment already records for #{pane_current_path} generally). MEASURED
# (tests/cases/preview-git-memo-tab-embedded-path-no-false-branch.sh): a
# directory literally named "<some OTHER real directory's own full path>" +
# TAB + "<forged branch>" + TAB + "<forged dirty flag>" writes a memo whose
# read-back FIRST field is byte-identical to that OTHER, unrelated
# directory's own real path — the extra tab(s) already inside $path shift
# where the split lands, spilling the rest of $path plus the real branch and
# dirty flag into the wrong variables. The gate below then reads the NEXT
# invocation, for that OTHER ordinary directory, as "memo already matches,"
# serving the attacker's forged branch text for a directory this script
# never actually inspected on that call. A newline embedded in $path is the
# same defect one layer up: `read -r <file` (the form this used before this
# fix) only ever reads ONE physical line, so a newline partway through
# $path can make that truncated first line alone masquerade as an entirely
# well-formed, but forged, record for some other directory.
#
# Fixed by never treating $path as one of several tab-separated fields at
# all. The memo's header line now holds $path's own BYTE LENGTH — a plain
# non-negative integer, which cannot itself contain a tab or a newline —
# alongside branch and dirty (both of which git guarantees are free of
# control characters: git-check-ref-format(1) forbids ASCII control bytes,
# tab and newline included, in a ref name, and the "not available"/"unknown"
# sentinels are fixed literals with no such byte either), followed by
# $path's own raw bytes, read back by EXACT BYTE COUNT (tail -c/head -c)
# rather than by splitting on any separator byte $path's own content could
# collide with. A directory whose name contains a tab is therefore read back
# correctly — its recorded length still names exactly its own byte count,
# tab included, and no split is ever attempted inside it — satisfying this
# task's own "a directory whose name contains a tab must still get correct
# information" requirement, not merely stop misattributing to a DIFFERENT
# directory.
#
# $path is never written into, or matched against, the memo at all when it
# contains an embedded newline (the write side, a few lines below, carries
# the rest of this rationale) — per this task's own explicit allowance,
# "acceptable simply not to use the memo" for a name whose bytes the memo's
# own format cannot carry faithfully: a byte-exact capture via command
# substitution unconditionally strips ANY trailing newline byte(s) from what
# it captures, which could otherwise shorten a stored value ending in a
# newline into something that spuriously matches a different, shorter,
# ordinary path — a live, if narrower, restatement of the exact false-match
# failure mode this whole fix exists to close. Skipping the round trip
# entirely for such a path removes that risk outright rather than trying to
# out-clever command substitution's own stripping behaviour.
case "$path" in
    *$'\n'*) _tmuxai_path_has_newline=1 ;;
    *) _tmuxai_path_has_newline=0 ;;
esac

_tmuxai_have_memo=0
_tmuxai_memo_path=''
if [ "$_tmuxai_path_has_newline" -eq 0 ] \
    && [ -f "$_tmuxai_git_cache_file" ]; then
    # DEFECT FIX (code review, 2026-09-25): this used to open
    # $_tmuxai_git_cache_file TWICE — once via `head -n 1` for the header
    # line, once via `tail -c`/`head -c` for the path bytes. write_cache
    # publishes a fresh memo via an atomic rename (its own header comment),
    # so a worker (--git-worker mode, below) can complete and publish a NEW
    # memo in the gap between those two separate opens; if the old and new
    # files' header lengths happen to coincide, the header read here could
    # come from the OLD file while the path bytes come from the NEW one,
    # splicing an old branch/dirty reading onto an unrelated path for one
    # tick. Fixed by opening the file exactly once, capturing its entire
    # contents into a single in-memory copy, and parsing both the header and
    # the path bytes from that one copy — a rename that happens after this
    # one open can no longer change what either parse sees.
    #
    # $(cat ...) strips the file's own single trailing newline (the write
    # side, below, always writes the path followed by exactly one, per its
    # own printf '%s\n' "$path"); re-added by the `printf '%s\n'` calls
    # below before parsing so the header/path offsets are computed against
    # the same bytes as before this fix — never lossy here, since the write
    # side already excludes any path that itself ends in a newline (the
    # embedded-newline case a few lines up), so there is exactly one
    # trailing newline to strip and restore, never more.
    _tmuxai_memo_content=$(cat -- "$_tmuxai_git_cache_file" 2>/dev/null)
    _tmuxai_memo_header=$(printf '%s\n' "$_tmuxai_memo_content" | head -n 1)
    IFS=$'\x1f' read -r _tmuxai_memo_pathlen git_branch git_dirty \
        <<<"${_tmuxai_memo_header//$'\t'/$'\x1f'}"
    case "$_tmuxai_memo_pathlen" in
        '' | *[!0-9]*) _tmuxai_memo_pathlen='' ;;
    esac
    if [ -n "$_tmuxai_memo_pathlen" ]; then
        # +2 for the header line's own trailing newline, which `head -n 1`
        # consumed but did not include in $_tmuxai_memo_header once command
        # substitution stripped it, PLUS one: `tail -c "+N"` starts AT byte
        # N (1-indexed), so landing exactly on $path's own first byte needs
        # N = (header text length) + (1 for the newline) + 1.
        #
        # DEFECT FIX (background-dispatch feature, 2026-09-25): this used to
        # read "+1", not "+2" — off by one, MEASURED to make
        # $_tmuxai_memo_path start with a stray leading newline byte and
        # lose its own last byte to `head -c`'s fixed budget, so it could
        # never equal $path for any ordinary directory and this memo never
        # actually produced a cache HIT (a miss here still falls through to
        # the same synchronous lookup below, which is still correct — just
        # never cached — so this stayed invisible to every existing test,
        # none of which exercises an actual same-path second call). The new
        # background dispatch below depends on a real hit here to ever
        # transition a directory from "pending" back to its resolved
        # branch/dirty on a later tick, which is what surfaced this.
        _tmuxai_memo_header_bytes=$(printf '%s' "$_tmuxai_memo_header" \
            | wc -c)
        _tmuxai_memo_header_bytes=$((_tmuxai_memo_header_bytes + 2))
        _tmuxai_memo_path=$(printf '%s\n' "$_tmuxai_memo_content" \
            | tail -c "+$_tmuxai_memo_header_bytes" \
            | head -c "$_tmuxai_memo_pathlen")
        _tmuxai_have_memo=1
    fi
fi

if [ "$_tmuxai_have_memo" -eq 0 ] || [ "$_tmuxai_memo_path" != "$path" ]; then
    if [ -n "$path" ]; then
        _tmuxai_git_need_sync=1

        # Dispatch to a background worker instead of running this lookup
        # inline: fzf kills and restarts this script roughly once a second
        # (research.md R1), so an inline lookup slower than that cadence
        # never survives to print anything (this script's own top-of-file
        # comment). Skipped for a path with an embedded newline: the lock
        # shares the memo's own command-substitution/trailing-newline
        # ambiguity for such a path (see the memo write's own comment
        # below), so this falls straight through to the synchronous lookup
        # unchanged, exactly as before this feature.
        if [ "$_tmuxai_path_has_newline" -eq 0 ]; then
            _tmuxai_git_lock_path=$(_tmuxai_read_length_prefixed_path \
                "$_tmuxai_git_lock_file")
            _tmuxai_git_lock_mtime=$(stat -c %Y -- "$_tmuxai_git_lock_file" \
                2>/dev/null)
            _tmuxai_git_lock_age=999999
            if [ -n "$_tmuxai_git_lock_mtime" ]; then
                _tmuxai_git_lock_age=$(($(date +%s) - _tmuxai_git_lock_mtime))
            fi

            if [ -n "$_tmuxai_git_lock_path" ] \
                && [ "$_tmuxai_git_lock_path" = "$path" ] \
                && [ "$_tmuxai_git_lock_age" -lt 30 ]; then
                # A worker is already in flight for this exact directory —
                # no second, redundant dispatch (data-model.md's Memoized
                # Git Lookup).
                _tmuxai_git_result=$'pending\t'
                _tmuxai_git_need_sync=0
            else
                _tmuxai_git_lock_path_len=$(printf '%s' "$path" | wc -c)
                {
                    printf '%s\n' "$_tmuxai_git_lock_path_len"
                    printf '%s\n' "$path"
                } | write_cache "$_tmuxai_git_lock_file"

                # PATH/HOME are passed explicitly: a `run-shell -b` command
                # is re-parented to and executed by the tmux SERVER, not
                # this client process, so it does not inherit this
                # invocation's own environment.
                #
                # SECURITY FIX (code review, 2026-09-25): $path is
                # deliberately never one of these arguments — see the
                # --git-worker mode's own comment, above, for why (tmux
                # FORMATS expansion of a "#"-containing path, MEASURED
                # against a real tmux 3.7b server). The worker reads the
                # path back from the lock file just written above instead.
                # Every value that DOES still appear on this command line is
                # fixed/trusted — PATH, HOME, this script's own path, and
                # the two cache file paths, all always under
                # $_tmuxai_cache_dir, never derived from directory or pane
                # content — but every literal "#" is still doubled just
                # below as cheap defense in depth: tmux treats a doubled "#"
                # in a format as one literal "#", so this is a no-op for
                # every value here today and a hard stop should that ever
                # change.
                #
                # `>/dev/null 2>&1 || true` on the DISPATCHED command itself
                # (distinct from the redirect on the `tmux run-shell -b`
                # call below, which only silences that call's own output):
                # a non-zero exit from the command run-shell backgrounds is
                # treated by tmux as an error from run-shell, which by
                # default puts the TARGET pane — the user's own currently
                # attached pane, not something disposable — into copy/view
                # mode as a side effect. Forcing the worker's own exit
                # status to always be 0, with its own stderr discarded,
                # keeps a worker failure (permissions changed, script moved)
                # from ever disrupting the user's live pane.
                _tmuxai_git_worker_cmd=$(printf \
                    'PATH=%s HOME=%s %s --git-worker %s %s >/dev/null 2>&1 || true' \
                    "$(shell_quote "${PATH:-}")" \
                    "$(shell_quote "${HOME:-}")" \
                    "$(shell_quote "$script_dir/preview.sh")" \
                    "$(shell_quote "$_tmuxai_git_cache_file")" \
                    "$(shell_quote "$_tmuxai_git_lock_file")")
                _tmuxai_git_worker_cmd="${_tmuxai_git_worker_cmd//#/##}"

                if tmux run-shell -b "$_tmuxai_git_worker_cmd" \
                    >/dev/null 2>&1; then
                    _tmuxai_git_result=$'pending\t'
                    _tmuxai_git_need_sync=0
                else
                    # No dispatch mechanism available (no tmux server, a
                    # rejecting shim, an unreachable socket) — degrade to
                    # the synchronous lookup below so the git line is never
                    # stuck; the lock this branch just wrote will never be
                    # resolved by any worker, so it is removed here rather
                    # than left to expire on its own.
                    rm -f -- "$_tmuxai_git_lock_file" 2>/dev/null
                fi
            fi
        fi

        if [ "$_tmuxai_git_need_sync" -eq 1 ]; then
            # DEFECT FIX (security audit, 2026-09-24): a repository can set
            # core.fsmonitor in its own repository-LOCAL config to an
            # arbitrary external command, which git runs itself, as this
            # script's user, during ordinary `status`. MEASURED directly: an
            # untrusted repository with core.fsmonitor pointed at a marker
            # script had that script run by the identical `git -C <path>
            # status --porcelain --branch` invocation below, from both the
            # repository root and a nested subdirectory. Two apparent fixes
            # were also MEASURED not to work: `--no-optional-locks` and
            # redirecting global/system config to an empty file — neither
            # touches repository-local config. `-c core.fsmonitor=` must be
            # on git's own command line (not in the environment, e.g.
            # GIT_CONFIG_*) because that is the only place repository-local
            # config cannot override in turn — git's own config precedence
            # puts command-line -c values above every config file, local
            # included.
            #
            # DEFECT FIX (security audit, 2026-09-24): a second, independent
            # route stayed open even with core.fsmonitor overridden — git's
            # own `post-index-change` hook, run whenever this `status` call
            # itself writes an updated index (MEASURED: fires on the very next
            # status after a commit, and again once a tracked file's mtime
            # changes and status performs its own stat-refresh index write).
            # This is not gated by core.fsmonitor at all. Reachable two ways
            # with no command-line closure yet: git's default hook directory,
            # .git/hooks/, lives inside the repository, so a hostile owner
            # need not touch any config to place a hook there; separately, the
            # repository's own LOCAL core.hooksPath can redirect git to any
            # other repository-owned directory. Every hook name — including
            # post-index-change, and every other hook git might run during
            # this same call — resolves through that one core.hooksPath root,
            # so overriding it once on the command line (again: not the
            # environment, for the identical reason core.fsmonitor above must
            # be a -c value — repository-local config cannot outrank it there)
            # closes every hook by name rather than naming them one at a time.
            # Pointed at /dev/null, guaranteed to hold nothing executable;
            # MEASURED output byte-identical to the unpatched call on ordinary
            # repositories (clean and dirty, on a non-default branch), and
            # MEASURED to behave the same even when pointed at a path that
            # does not exist.
            #
            # DEFECT FIX (security audit, 2026-09-24): a THIRD, independent
            # route through this same call — a repository-LOCAL
            # filter.<name>.clean command, assigned to a tracked path via a
            # COMMITTED .gitattributes file — cannot be closed by a
            # command-line override at all, unlike the two above, because the
            # filter's name is the attacker's own choice (see
            # _tmuxai_git_has_clean_filter's own comment, above, for the full
            # account). Closed instead by detection: when the repository
            # assigns a filter to any tracked path, this status comparison is
            # never run for it at all — only the branch is still obtained, via
            # _tmuxai_git_branch_only, which cannot compare content either.
            #
            # DEFECT FIX (security audit, 2026-09-24): a FOURTH, independent
            # route — MEASURED (tests/cases/preview-git-submodule-filter-
            # executed.sh) — through this same call, not closed by any of the
            # three fixes above: ordinary `status` at a superproject's own root
            # (or any of its ordinary subdirectories) also checks each of its
            # submodules for their own dirty state, which means git running
            # INSIDE the submodule's own working tree and consulting the
            # submodule's OWN attributes and OWN local configuration — a
            # content filter assigned there is invisible to
            # _tmuxai_git_has_clean_filter, since `ls-files` reports a
            # submodule as one opaque gitlink entry, never its own tracked
            # file contents, no matter how far detection's own scope is
            # widened (the subtree-scope fix above widens it to the whole
            # superproject, which still does not reach inside a submodule).
            #
            # No detection scheme closes this the way the filter-name and
            # subtree-scope fixes do, because detection would have to descend
            # into the submodule's own repository and repeat the entire
            # filter-name-collision-safe check there — the same recursive
            # problem `status` itself has, just moved one layer up. The
            # simplest SOUND closure instead stops `status` from descending
            # into any submodule at all: `--ignore-submodules=all`, on the
            # command line (never repository-local config, for the identical
            # reason `-c core.fsmonitor=` and `-c core.hooksPath=/dev/null`
            # above must be command-line values — a submodule's own
            # `.gitmodules` `ignore=` setting, or the superproject's local
            # `submodule.<name>.ignore`, cannot outrank a command-line flag).
            # MEASURED to close the route (that test case's own
            # `submodule_filter_not_executed_at_superproject_root` and
            # `..._at_superproject_subdir` assertions): with this flag, `status`
            # never enters the submodule's working tree at all, so it never
            # reads a filtered file's content there and never runs the
            # submodule's own clean filter.
            #
            # THE COST (accepted, per this task's own instruction): a change
            # made INSIDE a submodule's own working tree — content edited,
            # staged, or committed there — no longer makes `status` report the
            # superproject itself as having uncommitted changes; only the
            # superproject's OWN tracked paths (never any submodule's content)
            # are compared now. The already-existing positive control
            # (tests/cases/preview-git-clean-filter-not-executed.sh's
            # ordinary_repo_reports_uncommitted case, and this same suite's own
            # ordinary, filter-free, non-submodule repositories) is unaffected:
            # this flag changes only how submodules are treated, not how a
            # repository's own tracked files are.
            #
            # RENDERING (see _tmuxai_git_has_submodule's own comment for the
            # full account): `--ignore-submodules=all` above closes the
            # EXECUTION route on its own — confirmed by measurement — but once
            # submodule inspection is turned off wholesale, a `status` limited to
            # the superproject's own tracked files can legitimately come back
            # "clean" while an entire submodule's worth of state was never
            # examined. That is a true claim about the files actually compared,
            # but a misleading one about the directory as a whole, so a
            # repository containing any submodule is routed through
            # _tmuxai_git_branch_only exactly like a detected content filter —
            # regardless of whether that particular submodule assigns one —
            # rather than let this render an unqualified "clean" the owner would
            # reasonably read as "nothing changed anywhere."
            if _tmuxai_git_has_clean_filter "$path" \
                || _tmuxai_git_has_submodule "$path"; then
                _tmuxai_git_result=$(_tmuxai_git_branch_only "$path")
            else
                _tmuxai_git_result=$(git -c core.fsmonitor= \
                    -c core.hooksPath=/dev/null -C "$path" status \
                    --porcelain --branch --ignore-submodules=all \
                    2>/dev/null | parse_git_status)
            fi
        fi
    else
        # DEFECT FIX (security audit, 2026-09-23): `git -C ""` does not
        # fail on an empty directory argument — MEASURED directly, from
        # inside this repository's own checkout: git silently ignores an
        # empty `-C` value entirely and inspects whatever directory this
        # script itself inherited (this plugin's own repository), rather
        # than erroring or refusing. Left unguarded, a pane reporting an
        # empty #{pane_current_path} would show that unrelated
        # repository's branch/dirty state in the information area as
        # though it were the selected pane's — wrong output with no
        # failure signal at all. MEASURED reachable: a pane kept around by
        # tmux's remain-on-exit after the program inside it has died
        # reports a non-empty session_name (so the existing "pane is gone"
        # guard above, keyed on session_name, never fires) together with
        # an empty pane_current_path. Treated the same as "lookup
        # unavailable" — parse_git_status's own sentinel shape,
        # branch="not available" with dirty left empty
        # (contracts/interfaces.md section 3, section 5's "dirty ... empty
        # when branch is the sentinel") — without ever invoking git with a
        # directory argument that does not actually identify the selected
        # pane.
        _tmuxai_git_result=$'not available\t'
    fi
    IFS=$'\x1f' read -r git_branch git_dirty \
        <<<"${_tmuxai_git_result//$'\t'/$'\x1f'}"

    # DEFECT FIX (security audit, 2026-09-24): see the read-side comment
    # above (this same T020 block) for the full account of why $path can no
    # longer be one of three tab-separated fields. Written here as
    # length-prefix\tbranch\tdirty\n followed by $path's own raw bytes —
    # $path's byte length is measured with `wc -c`, not bash's own
    # character-counting ${#path}, so a multibyte path is measured in
    # exactly the same unit `head -c`/`tail -c` use to read it back on the
    # next invocation; a length recorded in characters would misalign that
    # read-back the moment a non-ASCII byte appeared in the path.
    #
    # Skipped entirely (no write at all, existing memo left untouched) when
    # $path contains an embedded newline: this call already ran the real,
    # live lookup for it above, so the pane in front of the user right now
    # still shows correct, freshly-obtained information regardless — only
    # the NEXT invocation for this same unencodable path loses the memo's
    # usual one-call saving, exactly the "cache miss is harmless" outcome
    # this task calls for, never a false hit.
    #
    # Also skipped when GIT_BRANCH is the "pending" sentinel (a dispatch was
    # already in flight, or was just made, above): nothing was actually
    # looked up on THIS call, so there is nothing real yet to memoize — the
    # background worker (--git-worker mode, above) is the one that
    # eventually publishes the real result, once it resolves.
    if [ "$_tmuxai_path_has_newline" -eq 0 ] && [ "$git_branch" != 'pending' ]
    then
        _tmuxai_path_len=$(printf '%s' "$path" | wc -c)
        {
            printf '%s\t%s\t%s\n' "$_tmuxai_path_len" "$git_branch" \
                "$git_dirty"
            printf '%s\n' "$path"
        } | write_cache "$_tmuxai_git_cache_file"
    fi
fi

# T021 (tasks.md): compose the information area from every field gathered
# above, sized to $FZF_PREVIEW_COLUMNS and however many of render_info's
# lines fit within the height budget computed near the top of this script
# (full 7 lines whenever the terminal leaves room, degrading gracefully
# otherwise — see that block's own comment for the measured numbers behind
# the formula) — render_info itself always emits its full fixed set of
# lines (contracts/interfaces.md section 3, "LINES is advisory only"), so
# trimming to the actual height budget happens here, not there.
# name and command are the same #{pane_current_command} field, per
# data-model.md's Agent Detail ("one tmux call, two uses").
render_info "$_tmuxai_preview_columns" "$_tmuxai_info_height" \
    "$command" "$session" "$window" "$pane" "$path" "$title" \
    "$state" "$duration_seconds" "$git_branch" "$git_dirty" "$pid" \
    "$command" | head -n "$_tmuxai_info_height"

# The rule (FR-002): a one-line boundary spanning the full preview width,
# drawn here since no fzf mechanism draws a boundary inside a single
# preview window (research.md, given premise; data-model.md's Layout
# Region). The stream's ordering — information block, then rule, then
# preview body — is unchanged from Story 1 (T006); Story 3 only fills in
# what used to be a blank-lines placeholder.
printf '%*s\n' "$_tmuxai_preview_columns" '' | tr ' ' '-'

# No output yet: unchanged from 001/002 — an empty (but successfully
# captured) pane content still yields this message for the preview body
# specifically, with the real information area still rendered above it,
# since the pane existing and the pane being silent are different facts
# (Story 4's third acceptance scenario).
if [ -z "$content" ]; then
    echo "tmuxai: that pane has produced no output yet"
    exit 0
fi

# DEFECT FIX (UI, owner-reported, 2026-09-23): the body used to be $content
# above, printed verbatim — back when that capture was bounded to a few
# hundred scrollback lines (since removed as dead weight, see that
# capture's own comment), up to that many history lines plus
# the entire visible screen, anchored to a fixed distance above the TOP of
# the screen with no end bound. fzf renders a preview from its first line
# downward and clips whatever does not fit, so whatever this script printed
# past the preview's own height was always the OLDEST part of that range;
# the pane's current, live content sat below the fold and was never seen.
#
# Fixed by capturing the body separately, bounded to exactly
# $_tmuxai_body_height lines (computed above via preview_body_height,
# scripts/lib.sh) and anchored to where the pane's content currently ends
# rather than a fixed distance above its top. tmux's own -S/-E line
# numbering (tmux(1), capture-pane) is zero at the top of the visible
# screen and negative into history.
#
# SUPERSEDED (owner-reported, 2026-09-24, see that DEFECT FIX below): this
# paragraph originally anchored -E to "-", the pane's own current bottom,
# on the premise that the pane's content always reaches the bottom of its
# screen — true only for a busy pane, and the exact assumption the
# 2026-09-24 fix below replaces with the content's own end row.
#
# This is a second, independently bounded capture-pane call — both a pure
# read, per the first capture's own comment above — rather than a substring
# of $content DELIBERATELY: slicing text that already carries SGR/attribute
# escape sequences (captured with -e, same as here) is this codebase's own
# documented defect class (strip_sgr's and _tmuxai_sanitize_field's header
# comments, scripts/lib.sh) — a cut mid-sequence drops the closing reset
# and bleeds styling into whatever is drawn after it. Asking tmux itself
# for the right slice keeps every opening/closing pair intact, since tmux
# computes each captured line's own escape sequences fresh for the
# requested range rather than continuing one severed mid-sequence.
#
# $_tmuxai_body_height of 0 (an information block plus rule that already
# consumes the whole preview window) is handled by skipping this capture
# entirely: nothing is printed below the rule, the same "no room, no
# content" outcome the information area's own head -n trimming already
# produces under the identical pressure (see this script's own sizing
# comment near the top).
#
# DEFECT FIX (UI, owner-reported, 2026-09-24): pane_height - body_height,
# above, is a fixed offset counted back from the TOP of the pane's
# fixed-size screen — it silently assumes the pane's own content reaches
# all the way down to the bottom of that screen. A pane that has produced
# only a few lines leaves everything below them blank (an ordinary,
# unfilled terminal screen), so that offset landed inside the blank
# remainder instead of anywhere the real content sits, and the captured
# body came back empty even though the pane plainly has output.
#
# Fixed by anchoring to where the content genuinely ends instead of to the
# screen's own bottom: the last line that is not blank. $_tmuxai_content_plain
# (above) already holds exactly one full screenful, top-anchored at row 0 —
# the very capture that backs the vanished-pane check and waiting_matched —
# so no second tmux round trip is needed to find it. Bash's own command
# substitution already stripped every wholly-blank TRAILING line when
# $content was captured (a blank line contributes nothing but a newline,
# and $() strips trailing newlines), so counting the newlines left in
# $_tmuxai_content_plain — the same length-difference idiom this script
# already uses for $_tmuxai_meta_sep_count, above — gives exactly the
# 0-based row of the last non-blank line. A pane whose content already
# fills the screen still ends at the same row this used to compute
# (pane_height - 1), so the normal, already-correct case is unchanged.
#
# TRAP (already hit and fixed once in this file, see the DEAD-WEIGHT FIX
# above): -S must stay a non-negative offset from the top of the pane's
# visible screen, never negative, or it reaches back into scrollback
# history and shows old output in place of current. Clamped to 0 below.
# -E is now the content's own end row rather than "-" (the pane's actual
# bottom), so the requested region (end - start + 1) can never exceed
# $_tmuxai_body_height either — a fixed "-E -" together with a clamped -S
# could otherwise ask for more lines than the body actually has room for.
if [ "$_tmuxai_body_height" -gt 0 ]; then
    _tmuxai_content_plain_no_newlines="${_tmuxai_content_plain//$'\n'/}"
    _tmuxai_content_end_row=$(( ${#_tmuxai_content_plain} \
        - ${#_tmuxai_content_plain_no_newlines} ))

    _tmuxai_body_start=$((_tmuxai_content_end_row - _tmuxai_body_height + 1))
    if [ "$_tmuxai_body_start" -lt 0 ]; then
        _tmuxai_body_start=0
    fi

    body_content=$(tmux capture-pane -p -e -t "$pane_ref" \
        -S "$_tmuxai_body_start" -E "$_tmuxai_content_end_row" 2>/dev/null)

    if [ -n "$body_content" ]; then
        printf '%s\n' "$body_content"
    fi
fi
