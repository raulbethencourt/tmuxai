#!/usr/bin/env bash
# focus-guard.sh — which row did the user deliberately choose (T022, research.md R13).
#   mark REF   record REF as the chosen row
#   first REF  record REF only when nothing is recorded yet
#   focus REF  the fzf focus event: record REF when nothing is recorded, keep it when
#              equal, else overwrite it with "-", which matches no pane ref (disarmed; only mark re-arms)
#   check REF  succeed only when exactly REF is recorded (fails closed)
# State lives in $TMUXAI_STATE_DIR. REF must be a pane id (%digits). Silent.
# Does not source lib.sh: it runs on every key press.
mode=$1 ref=$2
dir=${TMUXAI_STATE_DIR:-}
[[ $ref =~ ^%[0-9]+$ ]] || ref=
case $mode in
    mark)  [ -n "$ref" ] && [ -d "$dir" ] && printf '%s' "$ref" > "$dir/ref" ;;
    first) [ -n "$ref" ] && [ -d "$dir" ] && [ ! -e "$dir/ref" ] && printf '%s' "$ref" > "$dir/ref" ;;
    focus) if [ -z "$ref" ] || [ ! -d "$dir" ]; then :; elif [ ! -e "$dir/ref" ]; then printf '%s' "$ref" > "$dir/ref"
           elif [ "$(cat "$dir/ref")" != "$ref" ]; then printf %s - > "$dir/ref"; fi ;;
    check) [ -n "$ref" ] && [ -d "$dir" ] && [ "$(cat "$dir/ref" 2>/dev/null)" = "$ref" ]; exit ;;
esac 2>/dev/null
exit 0
