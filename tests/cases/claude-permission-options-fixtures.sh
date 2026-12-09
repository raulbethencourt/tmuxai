#!/usr/bin/env bash
# RED (Alt+A picker): claude_permission_options prints the question on line 1, then one
# "N<TAB>label" line per option, for each permission fixture ("~" stands for the TAB).
_cpo_dir="$repo_root/tests/fixtures"
_cpo_row() { printf '== %s\n' "$1"; claude_permission_options <"$_cpo_dir/claude-permission-dialog-$1.txt" 2>&1 | tr '\t' '~'; }

expected() {
    cat <<'OUT'
== bash
Do you want to proceed?
1~Yes
2~Yes, and don't ask again for rm commands in /home/rabeta/git_apps/tmuxai
3~No, and tell Claude what to do differently (esc)
== edit
Do you want to make this edit to lib.sh?
1~Yes
2~Yes, allow all edits during this session (shift+tab)
3~No, and tell Claude what to do differently (esc)
== fetch
Do you want to allow Claude to fetch this content?
1~Yes
2~Yes, and don't ask again for example.org
3~No, and tell Claude what to do differently (esc)
== fetch-2.1.339
Do you want to allow Claude to fetch this content?
1~Yes
2~Yes, and don't ask again for example.org
3~No, and tell Claude what to do differently (esc)
== write
Do you want to create probe2.txt?
1~Yes
2~Yes, and allow Claude to edit files in its ~/.claude folder for this session
3~No
== write-2.1.339
Do you want to create probe2.txt?
1~Yes
2~Yes, and allow Claude to edit files in its ~/.claude folder for this session
3~No
== bash-live
Do you want to proceed?
1~Yes
2~Yes, and don’t ask again for: curl *
3~Yes, and switch to auto mode · auto mode handles these prompts for you
4~No
OUT
}
actual() {
    local f
    for f in bash edit fetch fetch-2.1.339 write write-2.1.339 bash-live; do _cpo_row "$f"; done
}
