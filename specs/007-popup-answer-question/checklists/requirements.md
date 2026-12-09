# Specification Quality Checklist: Answer Claude Questions from the Popup

**Purpose**: Validate the quality of `spec.md` for feature 007 before planning starts
**Created**: 2026-12-08
**Feature**: [spec.md](../spec.md)

**Note**: This checklist is a reviewer-owned requirements-quality review. An item is ticked `[x]` only when the criterion passes against the spec as written. Unticked items are explained under Notes.

## Content Quality

- [x] CHK001 No implementation details: the spec names no commands or code structure. The answer key (`alt-q`, FR-001) and the typed digit are named because the owner approved them on 2026-12-08.
- [x] CHK002 Focused on user value and the reason for each action (Problem Statement and per-story "Why this priority")
- [x] CHK003 Written for a non-technical reader: terms such as session, pane and dialog are used as in specs 001 to 006 and are defined in Key Entities or by those specs
- [x] CHK004 All mandatory sections are completed (User Scenarios & Testing, Requirements, Success Criteria, Assumptions); template-only sections were removed

## Requirement Completeness

- [x] CHK005 No `[NEEDS CLARIFICATION]` markers remain
- [x] CHK006 Each functional requirement is testable as a yes/no check (for example, FR-003 "sends nothing and shows one line", FR-009 "screen changed outcome", FR-010 "refused with nothing sent")
- [x] CHK007 Requirements are unambiguous. "The screen the user last saw" is defined by spec 006 FR-013, and the single-question, single-pick rule is stated in FR-004
- [x] CHK008 Success criteria are measurable (keystroke counts, 2-second visibility, zero-leak counts, one-line outcomes)
- [x] CHK009 Success criteria are technology-agnostic (no tool or key names)
- [x] CHK010 Acceptance scenarios are defined for both user stories, including the cancel, screen-change and refusal paths
- [x] CHK011 Edge cases are identified: closed or non-Claude panes, copy mode and mirrored input, moved selections, answered or re-asked questions, unreadable options, long labels, small terminal, failed send
- [x] CHK012 Scope is bounded by an explicit Out of Scope section (tabbed questions, multi-pick, free text, list view)
- [x] CHK013 Dependencies and assumptions are stated (specs 001 and 006, question layouts captured for 006, planning-time live captures)
- [x] CHK014 The relationship to spec 006 is explicit: FR-008, FR-009 and FR-014 name the spec 006 requirements they extend or keep unchanged

## Feature Readiness

- [x] CHK015 Every functional requirement is covered by an acceptance scenario, an edge case or a success criterion
- [x] CHK016 User scenarios cover the primary flow (pick and confirm) and the refusal flows
- [x] CHK017 Safety requirements are stated as verifiable outcomes (SC-003, SC-004, SC-005) and are not left as intent
- [x] CHK018 Each user story can be tested and delivered on its own, in priority order
- [x] CHK019 No implementation detail leaks into success criteria or acceptance scenarios

## Notes

- **N1**: Version numbers and on-screen labels appear only in Assumptions and as user-visible text, which is deliberate, as in spec 006.
