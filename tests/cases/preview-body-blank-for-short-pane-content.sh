#!/usr/bin/env bash
# tests/cases/preview-body-blank-for-short-pane-content.sh — regression
# test for a defect in scripts/preview.sh's preview-body capture (see that
# script's own comment near its final `tmux capture-pane ... -S
# "$_tmuxai_body_start" -E "$_tmuxai_content_end_row"` call, and its
# `_tmuxai_body_start` assignment immediately above it).
#
# THE DEFECT: the body's capture start is computed as
# `pane_height - body_height`, a fixed offset counted back from the TOP of
# the pane's fixed-size screen, which silently assumes the pane's own
# content reaches all the way down to the bottom of that screen. When a
# pane has produced only a few lines of output, everything below those few
# lines is blank (an ordinary, unfilled terminal screen), and that fixed
# offset lands inside the blank remainder rather than anywhere the pane's
# real content sits — so the captured body comes back empty even though
# the pane plainly has output to show. Nothing in this calculation anchors
# to where the content itself actually ends (its last non-blank line, or
# the cursor's own row); it is purely `pane_height - body_height`, with no
# regard for how much of the screen is actually used.
#
# THIS TEST proves the user-visible symptom directly, by observed rendered
# output, not by inspecting scripts/preview.sh's own source text:
# scripts/preview.sh is run for real, unmodified, against a fake pane
# reporting a screen 45 rows tall with only 2 real lines of content, and a
# generously sized preview window (50 lines) that gives the body region 42
# lines to work with (preview_body_height 50 7 = 42, scripts/lib.sh) —
# vastly more room than 2 lines of real content need, so a correctly
# anchored capture would show both of them regardless of exactly how it
# anchors. The assertion is whether that real content actually appears in
# the rendered preview body.
#
# TMUX: as with tests/cases/preview-fsmonitor-hook-not-executed.sh (an
# existing test file, not modified by this one, whose PATH-shim idiom this
# case follows), no tmux server is ever started or reachable, isolated or
# otherwise — the project forbids both starting one that could reach the
# owner's live session and attaching to one. A throwaway, executable
# `tmux` shim is placed first on PATH for the duration of each invocation,
# standing in only for the slice of tmux behaviour scripts/preview.sh
# depends on: `display-message` for the seven-field pane metadata line and
# for `#{pane_height}`, and `capture-pane` for pane content — modelling a
# REAL pane's own screen shape, a fixed number of rows (`#{pane_height}`)
# where only the first few rows hold real text and every row past that is
# blank, exactly like an unfilled terminal screen, and honouring `-S`/`-E`
# the same way real tmux documents for capture-pane: an absolute,
# zero-based row offset counted from the top of that fixed-size screen,
# through to its bottom. This lets scripts/preview.sh's real, unmodified
# capture logic run for real against a faithful stand-in, with no tmux
# server started or reachable anywhere.
#
# ISOLATION: every path this case creates or touches — the fake `tmux`
# binary, the reported pane working directory, and the cache directory —
# lives under one mktemp -d scratch directory, removed via a RETURN trap
# inside actual(), the same pattern tests/cases/preview-fsmonitor-hook-not-
# executed.sh and tests/cases/write-cache-atomic.sh already use, so
# cleanup happens even if an assertion fails. $XDG_CACHE_HOME is overridden
# (not the real user cache directory) so this case never reads or writes
# anything under the user's actual $HOME/.cache. The reported pane path is
# a fresh, non-repository scratch directory this case owns, so this
# script's own git lookup degrades to its "not available" sentinel and
# plays no part in this defect. No fixture value here is a real client
# name, project name or home path.

# _pbc_make_fake_tmux DIR PANE_HEIGHT CONTENT_LINES — writes an executable
# `tmux` shim into DIR. `display-message` answers either the seven-field
# metadata line (path taken from $TMUXAI_TEST_PATH, read at call time) or
# `#{pane_height}` (answered with PANE_HEIGHT, whichever is the final
# argument of the call). `capture-pane` models a fixed PANE_HEIGHT-row
# screen where only the first CONTENT_LINES rows hold real, distinctive
# text ("tmuxai-test-output-line-N") and every row after that is blank,
# honouring both `-S N` (an absolute row offset from the top, clamped to 0
# when negative, non-numeric or absent) and `-E N` (an absolute row offset
# for the LAST row returned, clamped to the screen's own bottom row when
# non-numeric, absent, or tmux's own "-" bottom-of-pane token) — the
# bounded range this defect's fix depends on, not merely the start of it,
# so a wrongly computed end row (too small, silently dropping real content;
# too large, silently reaching past it) changes what this shim returns
# rather than being absorbed unnoticed. Never starts any real tmux process
# or server.
_pbc_make_fake_tmux() {
    local dir="$1" pane_height="$2" content_lines="$3"
    cat >"$dir/tmux" <<EOF
#!/usr/bin/env bash
pane_height=$pane_height
content_lines=$content_lines

case "\${1:-}" in
    display-message)
        fmt="\${*: -1}"
        if [ "\$fmt" = '#{pane_height}' ]; then
            printf '%s\n' "\$pane_height"
        else
            printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \\
                'sess' '0:win' '0' "\$TMUXAI_TEST_PATH" 'title' 'bash' '12345'
        fi
        ;;
    capture-pane)
        start=0
        end=\$((pane_height - 1))
        prev=''
        for arg in "\$@"; do
            if [ "\$prev" = '-S' ]; then
                start="\$arg"
            elif [ "\$prev" = '-E' ]; then
                end="\$arg"
            fi
            prev="\$arg"
        done
        case "\$start" in
            '' | *[!0-9-]*) start=0 ;;
        esac
        if [ "\$start" -lt 0 ] 2>/dev/null; then
            start=0
        fi
        case "\$end" in
            '' | *[!0-9]*) end=\$((pane_height - 1)) ;;
        esac
        if [ "\$end" -gt \$((pane_height - 1)) ] 2>/dev/null; then
            end=\$((pane_height - 1))
        fi
        i=\$start
        while [ "\$i" -le "\$end" ]; do
            if [ "\$i" -lt "\$content_lines" ]; then
                printf 'tmuxai-test-output-line-%d\n' "\$i"
            else
                printf '\n'
            fi
            i=\$((i + 1))
        done
        ;;
    *)
        exit 1
        ;;
esac
EOF
    chmod +x "$dir/tmux"
}

expected() {
    printf 'body_shows_real_output\t%s\n' 'yes'
}

actual() {
    local script_dir repo_root scratch
    script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
    repo_root=$(cd -- "$script_dir/../.." && pwd)

    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' RETURN

    local target_path fake_bin cache_dir
    target_path="$scratch/pane-cwd"
    fake_bin="$scratch/fake-bin"
    cache_dir="$scratch/cache"
    mkdir -p "$target_path" "$fake_bin" "$cache_dir"

    # A short-content pane: 45 reported screen rows, only 2 of them real.
    _pbc_make_fake_tmux "$fake_bin" 45 2

    local full_output body
    full_output=$(
        PATH="$fake_bin:$PATH"
        TMUXAI_TEST_PATH="$target_path"
        XDG_CACHE_HOME="$cache_dir"
        FZF_PREVIEW_LINES=50
        FZF_PREVIEW_COLUMNS=80
        export PATH TMUXAI_TEST_PATH XDG_CACHE_HOME FZF_PREVIEW_LINES \
            FZF_PREVIEW_COLUMNS
        "$repo_root/scripts/preview.sh" '%1' 2>/dev/null
    )

    # The body sits after the one-line rule (a row of "-" spanning
    # $FZF_PREVIEW_COLUMNS, FR-002) — split there rather than grepping the
    # whole stream, so a coincidental match inside the information area
    # above it could never count as evidence.
    body=$(printf '%s\n' "$full_output" | awk '/^-+$/{found=1; next} found')

    if printf '%s\n' "$body" | grep -qF 'tmuxai-test-output-line-0' \
        && printf '%s\n' "$body" | grep -qF 'tmuxai-test-output-line-1'
    then
        printf 'body_shows_real_output\t%s\n' 'yes'
    else
        printf 'body_shows_real_output\t%s\n' 'no'
    fi
}
