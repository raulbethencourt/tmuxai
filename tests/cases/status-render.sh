#!/usr/bin/env bash
# tests/cases/status-render.sh — T008 (tasks.md), Phase 3 User Story 1:
# `status_render STATE` against the Status Role table
# (specs/002-popup-visual-redesign/data-model.md):
#
#   | State   | Glyph (UTF-8) | ASCII fallback | Colour role | Attribute |
#   |---------|---------------|-----------------|-------------|-----------|
#   | working | ▶             | >               | cyan        | none      |
#   | waiting | ◆             | ?               | yellow      | none      |
#   | done    | ○             | .               | none        | dim       |
#
# contracts/interfaces.md section 3: status_render "writes the ANSI-wrapped
# (or, under a non-UTF-8 locale, unwrapped ASCII) glyph for STATE ...
# resetting SGR state at the end of what it writes so colour never bleeds
# into text written after it." It reads NO_COLOR and the active locale's
# charmap as its only inputs beyond its argument.
#
# Properties asserted here, each the thing most likely to be broken by a
# future change rather than an incidental spelling:
#   - the three glyphs, read against the table, are exactly right, and are
#     pairwise distinct in BOTH the UTF-8 and the ASCII form -- so no two
#     states are ever distinguishable only by colour (FR-002), the
#     property that matters most because colour alone is not always
#     available or perceivable;
#   - working and waiting each carry a colour, the two colours differ from
#     each other, and neither is red or green (FR-002), while done carries
#     no colour code at all (table: "none (terminal default)") but does
#     carry the dim/faint attribute;
#   - every call ends with an SGR reset, so colour/attribute state never
#     bleeds into whatever is written after it;
#   - the ASCII fallback (>, ?, .) is used instead of the UTF-8 glyphs
#     under a non-UTF-8 locale (LC_ALL=C), checked independently of
#     NO_COLOR;
#   - no colour-setting escape is written when NO_COLOR is set, checked
#     independently of locale.
#
# Colour is asserted by *family* (standard or bright ANSI foreground code)
# rather than one exact numeric literal, since data-model.md fixes the
# colour ROLE name ("cyan", "yellow") but never a specific SGR number, and
# interfaces.md/data-model.md both require every colour to be drawn from
# "the sixteen base ANSI colours" -- i.e. one of the standard (3x) or
# bright (9x) foreground codes for that colour name, either being a valid
# implementation choice.
#
# Reads no file and never invokes tmux or fzf, per research.md R10.

_ansi_re=$'\x1b\[([0-9;]*)m'

# Extracts every individual SGR parameter (each ';'-separated token inside
# every \e[...m sequence found in $1) as one line per code.
_status_codes() {
    local s="$1" raw token
    local -a codes=() parts=()
    while [[ "$s" =~ $_ansi_re ]]; do
        raw="${BASH_REMATCH[1]}"
        s="${s/${BASH_REMATCH[0]}/}"
        IFS=';' read -ra parts <<<"$raw"
        for token in "${parts[@]}"; do
            [ -n "$token" ] && codes+=("$token")
        done
    done
    printf '%s\n' "${codes[@]}"
}

# Removes every \e[...m sequence from $1, leaving only the glyph/text.
_strip_ansi() {
    local s="$1"
    while [[ "$s" =~ $_ansi_re ]]; do
        s="${s/${BASH_REMATCH[0]}/}"
    done
    printf '%s' "$s"
}

_codes_contain_any() {
    local codes="$1"
    shift
    local target
    for target in "$@"; do
        printf '%s\n' "$codes" | grep -qx -- "$target" && return 0
    done
    return 1
}

expected() {
    printf 'working_glyph_utf8\t%s\n' '▶'
    printf 'waiting_glyph_utf8\t%s\n' '◆'
    printf 'done_glyph_utf8\t%s\n' '○'
    printf 'glyphs_distinct_utf8\t%s\n' 'yes'

    printf 'working_has_cyan_family\t%s\n' 'yes'
    printf 'waiting_has_yellow_family\t%s\n' 'yes'
    printf 'working_waiting_colors_differ\t%s\n' 'yes'
    printf 'working_not_red_or_green\t%s\n' 'yes'
    printf 'waiting_not_red_or_green\t%s\n' 'yes'
    printf 'done_has_no_color_code\t%s\n' 'yes'
    printf 'done_has_dim_attribute\t%s\n' 'yes'

    printf 'working_ends_with_reset\t%s\n' 'yes'
    printf 'waiting_ends_with_reset\t%s\n' 'yes'
    printf 'done_ends_with_reset\t%s\n' 'yes'

    printf 'working_glyph_ascii\t%s\n' '>'
    printf 'waiting_glyph_ascii\t%s\n' '?'
    printf 'done_glyph_ascii\t%s\n' '.'
    printf 'glyphs_distinct_ascii\t%s\n' 'yes'

    printf 'working_no_color_when_NO_COLOR\t%s\n' 'yes'
    printf 'waiting_no_color_when_NO_COLOR\t%s\n' 'yes'
}

actual() {
    local out_working out_waiting out_done
    local glyph_working glyph_waiting glyph_done
    local codes_working codes_waiting codes_done

    out_working=$(status_render working)
    out_waiting=$(status_render waiting)
    out_done=$(status_render done)

    glyph_working=$(_strip_ansi "$out_working")
    glyph_waiting=$(_strip_ansi "$out_waiting")
    glyph_done=$(_strip_ansi "$out_done")

    printf 'working_glyph_utf8\t%s\n' "$glyph_working"
    printf 'waiting_glyph_utf8\t%s\n' "$glyph_waiting"
    printf 'done_glyph_utf8\t%s\n' "$glyph_done"

    if [ "$glyph_working" != "$glyph_waiting" ] \
        && [ "$glyph_working" != "$glyph_done" ] \
        && [ "$glyph_waiting" != "$glyph_done" ]; then
        printf 'glyphs_distinct_utf8\t%s\n' 'yes'
    else
        printf 'glyphs_distinct_utf8\t%s\n' 'no'
    fi

    codes_working=$(_status_codes "$out_working")
    codes_waiting=$(_status_codes "$out_waiting")
    codes_done=$(_status_codes "$out_done")

    if _codes_contain_any "$codes_working" 36 96; then
        printf 'working_has_cyan_family\t%s\n' 'yes'
    else
        printf 'working_has_cyan_family\t%s\n' 'no'
    fi
    if _codes_contain_any "$codes_waiting" 33 93; then
        printf 'waiting_has_yellow_family\t%s\n' 'yes'
    else
        printf 'waiting_has_yellow_family\t%s\n' 'no'
    fi

    if [ "$(printf '%s\n' "$codes_working" | sort -u)" \
        != "$(printf '%s\n' "$codes_waiting" | sort -u)" ]; then
        printf 'working_waiting_colors_differ\t%s\n' 'yes'
    else
        printf 'working_waiting_colors_differ\t%s\n' 'no'
    fi

    if _codes_contain_any "$codes_working" 31 91 32 92; then
        printf 'working_not_red_or_green\t%s\n' 'no'
    else
        printf 'working_not_red_or_green\t%s\n' 'yes'
    fi
    if _codes_contain_any "$codes_waiting" 31 91 32 92; then
        printf 'waiting_not_red_or_green\t%s\n' 'no'
    else
        printf 'waiting_not_red_or_green\t%s\n' 'yes'
    fi

    if _codes_contain_any "$codes_done" \
        30 31 32 33 34 35 36 37 90 91 92 93 94 95 96 97; then
        printf 'done_has_no_color_code\t%s\n' 'no'
    else
        printf 'done_has_no_color_code\t%s\n' 'yes'
    fi
    if _codes_contain_any "$codes_done" 2; then
        printf 'done_has_dim_attribute\t%s\n' 'yes'
    else
        printf 'done_has_dim_attribute\t%s\n' 'no'
    fi

    if [[ "$out_working" == *$'\x1b[0m' ]]; then
        printf 'working_ends_with_reset\t%s\n' 'yes'
    else
        printf 'working_ends_with_reset\t%s\n' 'no'
    fi
    if [[ "$out_waiting" == *$'\x1b[0m' ]]; then
        printf 'waiting_ends_with_reset\t%s\n' 'yes'
    else
        printf 'waiting_ends_with_reset\t%s\n' 'no'
    fi
    if [[ "$out_done" == *$'\x1b[0m' ]]; then
        printf 'done_ends_with_reset\t%s\n' 'yes'
    else
        printf 'done_ends_with_reset\t%s\n' 'no'
    fi

    local out_working_ascii out_waiting_ascii out_done_ascii
    local glyph_working_ascii glyph_waiting_ascii glyph_done_ascii

    out_working_ascii=$(LC_ALL=C status_render working)
    out_waiting_ascii=$(LC_ALL=C status_render waiting)
    out_done_ascii=$(LC_ALL=C status_render done)

    glyph_working_ascii=$(_strip_ansi "$out_working_ascii")
    glyph_waiting_ascii=$(_strip_ansi "$out_waiting_ascii")
    glyph_done_ascii=$(_strip_ansi "$out_done_ascii")

    printf 'working_glyph_ascii\t%s\n' "$glyph_working_ascii"
    printf 'waiting_glyph_ascii\t%s\n' "$glyph_waiting_ascii"
    printf 'done_glyph_ascii\t%s\n' "$glyph_done_ascii"

    if [ "$glyph_working_ascii" != "$glyph_waiting_ascii" ] \
        && [ "$glyph_working_ascii" != "$glyph_done_ascii" ] \
        && [ "$glyph_waiting_ascii" != "$glyph_done_ascii" ]; then
        printf 'glyphs_distinct_ascii\t%s\n' 'yes'
    else
        printf 'glyphs_distinct_ascii\t%s\n' 'no'
    fi

    local out_working_nocolor out_waiting_nocolor
    local codes_working_nocolor codes_waiting_nocolor

    out_working_nocolor=$(NO_COLOR=1 status_render working)
    out_waiting_nocolor=$(NO_COLOR=1 status_render waiting)

    codes_working_nocolor=$(_status_codes "$out_working_nocolor")
    codes_waiting_nocolor=$(_status_codes "$out_waiting_nocolor")

    if _codes_contain_any "$codes_working_nocolor" \
        30 31 32 33 34 35 36 37 90 91 92 93 94 95 96 97; then
        printf 'working_no_color_when_NO_COLOR\t%s\n' 'no'
    else
        printf 'working_no_color_when_NO_COLOR\t%s\n' 'yes'
    fi
    if _codes_contain_any "$codes_waiting_nocolor" \
        30 31 32 33 34 35 36 37 90 91 92 93 94 95 96 97; then
        printf 'waiting_no_color_when_NO_COLOR\t%s\n' 'no'
    else
        printf 'waiting_no_color_when_NO_COLOR\t%s\n' 'yes'
    fi
}
