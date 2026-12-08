# Specification Quality Checklist: Popup Actions for Agents

**Purpose**: Validate the quality of `spec.md` for feature 006 before planning starts
**Created**: 2026-12-07
**Updated**: 2026-12-07, after the plan-phase amendments (restart deferred, owner decisions, live evidence) and the critic's re-review (owner decisions B1 and W2)
**Feature**: [spec.md](../spec.md)

**Note**: This checklist is a reviewer-owned requirements-quality review. An item is ticked `[x]` only when the criterion passes against the spec as written. Unticked items are explained under Notes.

## Content Quality

- [x] CHK001 No implementation details: the spec names no commands, key choices or code structure. "tmux message line" names the host's own messaging channel, which the constitution requires (Notes N9).
- [x] CHK002 Focused on user value and the reason for each action (Problem Statement and per-story "Why this priority")
- [x] CHK003 Written for a non-technical reader: terms such as session, pane and dialog are used as in specs 001 to 005 and are defined in Key Entities or by those specs
- [x] CHK004 All mandatory sections are completed (User Scenarios & Testing, Requirements, Success Criteria, Assumptions); template-only sections were removed

## Requirement Completeness

- [x] CHK005 No `[NEEDS CLARIFICATION]` markers remain
- [x] CHK006 Each functional requirement is testable as a yes/no check (for example, FR-003 "sends nothing and shows one line", FR-008 "default answer no", FR-021 "refused in copy mode")
- [x] CHK007 Requirements are unambiguous. "The screen the user last saw" is defined in FR-013 and Assumptions. The permission-versus-question distinction is resolved by the plan (Notes N2).
- [x] CHK008 Success criteria are measurable (keystroke counts, 2-second visibility, zero-leak counts, one-line outcomes, default-no confirmations)
- [x] CHK009 Success criteria are technology-agnostic (no tool or key names)
- [x] CHK010 Acceptance scenarios are defined for the three active user stories, including refusal and default-no paths. User Story 4 is deferred.
- [x] CHK011 Edge cases are identified: closed pane, pane that stopped running Claude, selection moved by a refresh, dialog vanishing, screen change after the reply entry opened (including footer churn), unsafe reply text, non-Claude entries, copy mode and mirrored input, unidentifiable session, ended session, other panes on the same session, small terminal, unexpected failure
- [x] CHK012 Scope is bounded by an explicit Out of Scope section, which now includes the deferred restart
- [x] CHK013 Dependencies and assumptions are stated (specs 001, 004; owner decisions; detection capability resolved; session identification and its re-check on Claude upgrades)
- [x] CHK014 The relationship to spec 001 is explicit: FR-018 states which FR-015/FR-016 parts are superseded and that gathering stays observational (FR-017)

## Feature Readiness

- [x] CHK015 Every active functional requirement is covered by an acceptance scenario or a success criterion. FR-017 (observational gathering) is inherited from spec 001 SC-007 and checked by the same test. FR-020 is covered by SC-009. FR-021 to FR-023 are covered by SC-003 and the plan's sandbox cases. FR-024 by SC-003 and SC-005.
- [x] CHK016 User scenarios cover the primary flows: reply, approve, kill and refusals
- [x] CHK017 Safety requirements are stated as verifiable outcomes (SC-003, SC-004, SC-006) and are not left as intent
- [x] CHK018 Each user story can be tested and delivered on its own, in priority order
- [x] CHK019 No implementation detail leaks into success criteria or acceptance scenarios

## Notes

- **N1 (resolved)**: "The screen the user last saw" is the pane's visible content as shown at the popup's most recent refresh before the keypress. Quick approve checks it at the keypress, and reply checks it when the entry opens and at the confirming key (FR-013 as amended).
- **N2 (resolved 2026-12-07)**: the existing detection cannot tell a permission dialog from a question dialog. The plan adds an action-only screen reading, so state detection is unchanged. FR-006 and FR-007 now refer to what the screen shows (owner decision).
- **N3 (owner review)**: kill has no screen-unchanged check, only the explicit yes, the default-no answer and the identity checks. This is recorded as a deliberate choice in Assumptions. The confirmation now names the session and project (FR-008 as amended).
- **N4 (closed 2026-12-07)**: the inference that restart replaces the running instance is moot: restart is deferred (Out of Scope).
- **N5 (resolved 2026-12-07, owner decision)**: a Claude pane whose screen is not recognised as a permission dialog is treated as having no pending prompt (Assumptions as amended).
- **N6 (added during review)**: SC-009 was added so that FR-020 (no leftover settings on disable) has a measurable outcome.
- **N7 (closed 2026-12-07)**: the spec 005 reference for restart identification went away with FR-011's withdrawal.
- **N8 (amendments 2026-12-07)**:
  - FR-001, FR-005, FR-006, FR-007, FR-008, FR-009, FR-012, FR-013, FR-014, FR-016, FR-017 and FR-018 amended;
  - FR-010 and FR-011 withdrawn;
  - FR-021 to FR-024 added;
  - FR-012, FR-013, FR-022 and FR-023 and SC-005 amended again after the critic's re-review (N11 to N13);
  - SC-002, SC-003 and SC-004 amended;
  - User Story 4 deferred;
  - edge cases and Assumptions extended.

  The original wording of each amended item is kept inline or in the repository history.
- **N9**: FR-016 and SC-002 name the tmux message line by owner decision. The plugin is a tmux plugin and the constitution requires tmux's own messaging, so this is a scope fact rather than an implementation leak.
- **N10 (owner review)**: the whole-screen comparison can refuse a reply when only Claude's footer changed while the user typed (Assumptions). The owner may later ask for a narrower comparison as a separate change.
- **N11 (owner decision B1, 2026-12-07)**: approve and reply do not identify the Claude session. Their identity proof is the whole-screen check (FR-013), made at the keypress and, for reply, also when the entry opens and on confirm. FR-022 and the "same session" clause of FR-012 apply to kill only. Kill identifies the session from the pane's process line, else by spec 005's unambiguous rule, and refuses a pane in the agent view. The spec stays free of command names; the process-line and title mechanics are in `research.md` R5.
- **N12 (owner decision W2, 2026-12-07)**: FR-023 now keeps the action keys off after an automatic selection move until the user moves the cursor. The edge case and the guard's live check (L9, including the reorder step) follow it.
- **N13 (critic re-review, 2026-12-07)**: SC-005 was reworded to "every action that starts produces exactly one line", so a key pressed under the guard, which starts nothing, is not a violation. An edge case was added for a reply whose text is typed but whose Enter fails (the outcome says the text may remain).
