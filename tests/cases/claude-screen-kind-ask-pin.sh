#!/usr/bin/env bash
# PIN (spec 007, plan case 12, FR-014 guard), not a RED case: claude_screen_kind
# is unchanged by this spec, so this passes on arrival and must keep passing.
# Over the live single-pick L fixtures it gives "question"; over the live
# multi-pick and tabbed L fixtures it gives "other".
source "$repo_root/tests/fixtures/claude-screen-shapes.sh"
_cka="$repo_root/tests/fixtures"

expected() {
    local l
    for l in single_2opt single_4opt_recommended single_4opt_cursor2 attached_background; do printf '%s\tquestion\n' "$l"; done
    for l in multi multi_submit tabs; do printf '%s\tother\n' "$l"; done
}
actual() {
    _css_rows \
        "single_2opt=cat '$_cka/claude-ask-single-2opt-2.1.339.txt'" \
        "single_4opt_recommended=cat '$_cka/claude-ask-single-4opt-recommended-2.1.339.txt'" \
        "single_4opt_cursor2=cat '$_cka/claude-ask-single-4opt-cursor2-2.1.339.txt'" \
        "attached_background=cat '$_cka/claude-ask-attached-bg-2.1.339.txt'" \
        "multi=cat '$_cka/claude-ask-multi-2.1.339.txt'" \
        "multi_submit=cat '$_cka/claude-ask-multi-submit-2.1.339.txt'" \
        "tabs=cat '$_cka/claude-ask-tabs-2.1.339.txt'"
}
