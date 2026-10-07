#!/usr/bin/env bash
# Pins: claude_pending_flag NOW PENDING PIN FP — 1 iff PENDING and NOW are
# digit-only epochs and either 0 <= NOW-PENDING <= 2 (draw grace) or PIN is
# exactly "PENDING:FP" with FP non-empty digits.
_cp_row() { printf '%s\t%s\n' "$1" "$2"; }

_cp_cases() {
    # name now pending pin fp want
    cat <<'T'
empty_pending|1000||||0
alpha_pending|1000|abc|||0
age0_no_pin|1000|1000|||1
age1_no_pin|1000|999|||1
age2_no_pin|1000|998|||1
age3_no_pin|1000|997|||0
age10_pin_match|1000|990|990:555|555|1
pin_other_fp|1000|990|990:556|555|0
pin_older_epoch_same_fp|1000|990|980:555|555|0
pin_no_colon|1000|990|990555|555|0
pin_extra_field|1000|990|990:555:1|555|0
pin_letters|1000|990|990:55a|55a|0
future_pending_pin_match|1000|1005|1005:555|555|0
empty_fp_after_grace|1000|990|990:||0
empty_fp_nonempty_pin_fp|1000|990|990:555||0
invalid_now|abc|990|990:555|555|0
empty_now|''|990|990:555|555|0
T
}

expected() {
    local line name rest
    while IFS='|' read -r name rest; do
        _cp_row "$name" "${rest##*|}"
    done < <(_cp_cases)
}

actual() {
    local name now pending pin fp want
    while IFS='|' read -r name now pending pin fp want; do
        [ "$now" = "''" ] && now=""
        _cp_row "$name" "$(claude_pending_flag "$now" "$pending" "$pin" "$fp" 2>&1)"
    done < <(_cp_cases)
}
