#!/usr/bin/env bash
# Pins: hook flags OR'ed into the scraped flags before the unchanged
# classify_state: bg flag -> working flag (3rd arg), pending flag -> waiting
# flag (1st arg). All-zero hook flags leave today's result. Expected to
# already pass (classify_state is unchanged).
_co_row() { printf '%s\t%s\n' "$1" "$2"; }

expected() {
    _co_row bg_only working
    _co_row pending_only waiting
    _co_row none_idle done
    _co_row none_recent working
    _co_row none_scraped_waiting waiting
}

actual() {
    _co_row bg_only "$(classify_state 0 5 $((0 | 1)))"
    _co_row pending_only "$(classify_state $((0 | 1)) 5 0)"
    _co_row none_idle "$(classify_state $((0 | 0)) 5 $((0 | 0)))"
    _co_row none_recent "$(classify_state 0 0 0)"
    _co_row none_scraped_waiting "$(classify_state $((1 | 0)) 5 0)"
}
