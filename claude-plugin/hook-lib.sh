#!/usr/bin/env bash
# Helpers for the Claude Code hook. Deliberately self-contained: no
# dependency on scripts/lib.sh, jq or python, because the hook runs on every
# Stop and must stay fast and install-free.

# claude_stop_bg_state: reads a Claude Code Stop hook JSON payload on stdin and
# prints exactly one word: `running` when the background_tasks array has an
# entry with "type": "subagent" and "status": "running", `none` when the
# array exists without one, `absent` when the key is missing (older Claude
# Code, or text merely quoting it) or its value is not an array.
#
# One linear, string-aware awk pass. JSON strings (with \" and \\ escapes)
# are tokenised first, so brackets, braces and the key name inside message or
# description text never match; "background_tasks" counts only as a string
# token followed by ":" and "[". The search stops at the array's closing "]",
# so structure after the array is ignored. Whitespace around colons and
# newlines (pretty-printed payloads) are tolerated. type/status are read at
# entry level only. Input is capped at 400000 bytes: a payload truncated
# before the key is `absent`, and so is one cut (or ended) inside the array
# before its closing bracket without a complete running subagent entry seen
# (fail-safe: the bg signal stays untouched rather than being cleared). `none`
# is printed only when the whole array was seen: a closing brace at array
# depth (malformed) is `absent`. `absent` also covers a background_tasks value
# that is not an array (e.g. null). Never fails (also under set -e or
# pipefail: an early awk exit may SIGPIPE the reader, the answer is kept),
# nothing on stderr.
claude_stop_bg_state() {
    local out
    out=$(head -c 400000 2>/dev/null | awk '
    function ws(c) { return c == " " || c == "\t" || c == "\r" }
    function fin(w) { print w; done = 1; exit }
    {
        n = split($0, ch, ""); instr = 0; i = 1
        while (i <= n) {
            c = ch[i]
            if (instr) {
                if (c == "\\") { i += 2; continue }
                if (c == "\"") {
                    instr = 0
                    cur = ""
                    for (j = start; j < i && j - start < 20; j++) cur = cur ch[j]
                    if (!inarr) {
                        pend = (cur == "background_tasks") ? 1 : 0
                    } else if (d == 1 && expect) {
                        if (key == "type" && cur == "subagent") t = 1
                        else if (key == "status" && cur == "running") s = 1
                        expect = 0
                    } else {
                        last = cur; haslast = 1
                    }
                }
                i++; continue
            }
            if (ws(c)) { i++; continue }
            if (c == "\"") { instr = 1; start = i + 1; i++; continue }
            if (!inarr) {
                if (pend == 1 && c == ":") { pend = 2 }
                else if (pend == 2 && c == "[") { inarr = 1; d = 0; pend = 0; haslast = 0 }
                else pend = 0
            } else {
                if (c == ":" ) { key = haslast ? last : ""; expect = (d == 1); haslast = 0 }
                else {
                    expect = 0; haslast = 0
                    if (c == "{" || c == "[") { d++; if (c == "{" && d == 1) { t = 0; s = 0 } }
                    else if (c == "}" || c == "]") {
                        d--
                        if (d < 0) fin(c == "]" ? "none" : "absent")
                        if (c == "}" && d == 0 && t && s) fin("running")
                    }
                }
            }
            i++
        }
    }
    END { if (!done) print "absent" }
    ' 2>/dev/null) || :
    case $out in
        running | none | absent) printf '%s\n' "$out" ;;
        *) printf 'absent\n' ;;
    esac
    return 0
}
