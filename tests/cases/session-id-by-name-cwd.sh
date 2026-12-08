#!/usr/bin/env bash
# RED (spec 006, case 21c): session_id_by_name_cwd NAME CWD reads the
# `claude agents --json --all` array on stdin and prints the id only when
# exactly one entry matches name and cwd and the id is 8 lowercase hex.

_sid() { # JSON NAME CWD
    printf '%s' "$1" | session_id_by_name_cwd "$2" "$3" 2>&1
}

expected() {
    printf 'one_match\t%s\n' 3c776427
    printf 'zero_matches\t\n'
    printf 'two_matches\t\n'
    printf 'wrong_cwd\t\n'
    printf 'id_uppercase\t\n'
    printf 'id_too_short\t\n'
    printf 'id_nine_chars\t\n'
    printf 'not_json\t\n'
}
actual() {
    local one two bad_up bad_short bad_long
    one='[{"id":"3c776427","name":"infra","cwd":"/w"},{"id":"aaaaaaaa","name":"infra","cwd":"/other"},{"id":"bbbbbbbb","name":"x","cwd":"/w"}]'
    two='[{"id":"3c776427","name":"infra","cwd":"/w"},{"id":"aaaaaaaa","name":"infra","cwd":"/w"}]'
    bad_up='[{"id":"3C776427","name":"infra","cwd":"/w"}]'
    bad_short='[{"id":"3c7764","name":"infra","cwd":"/w"}]'
    bad_long='[{"id":"3c7764271","name":"infra","cwd":"/w"}]'
    printf 'one_match\t%s\n' "$(_sid "$one" infra /w)"
    printf 'zero_matches\t%s\n' "$(_sid "$one" nobody /w)"
    printf 'two_matches\t%s\n' "$(_sid "$two" infra /w)"
    printf 'wrong_cwd\t%s\n' "$(_sid "$one" infra /nowhere)"
    printf 'id_uppercase\t%s\n' "$(_sid "$bad_up" infra /w)"
    printf 'id_too_short\t%s\n' "$(_sid "$bad_short" infra /w)"
    printf 'id_nine_chars\t%s\n' "$(_sid "$bad_long" infra /w)"
    printf 'not_json\t%s\n' "$(_sid 'oops' infra /w)"
}
