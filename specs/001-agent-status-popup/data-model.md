# Data Model: AI Agent Status Popup

There is no persistent application data. Everything below is either derived fresh on each
refresh tick or held in a single disposable cache file.

## Agent Instance

One recognised agent observed running in one pane. Built fresh each tick; never stored.

| Field | Meaning | Source |
|---|---|---|
| pane_ref | Stable unique reference to the pane. Serves as the row's identity across refreshes and as the target of both preview and jump. | tmux pane listing |
| agent | Which recognised agent this is: claude, pi or opencode | Name match against the pane's reported command (R2) |
| session | Name of the session the pane belongs to | tmux pane listing |
| window | Index and name of the window | tmux pane listing |
| pane | Index of the pane within its window | tmux pane listing |
| path | Working directory of the pane, shown as context | tmux pane listing |
| title | Pane title, carrying the agent's own last task description where it sets one | tmux pane listing |
| state | Exactly one of working, waiting, done | Classifier (R9) |
| quiet_for | Seconds since the pane's content last changed | Cache file compared against the current time |

**Validation rules**

- pane_ref must be present and unique within a tick. A row without one is dropped rather than displayed.
- agent must be one of the three recognised names. Anything else means the Recognised Agent Set and the classifier disagree, and the row is dropped.
- state must be exactly one of the three values. There is no unknown state: anything unclassifiable falls through to done, which is R9's safe direction.
- Panes tmux reports as dead are excluded before classification. FR-012 concerns panes that die between ticks and is handled at jump time, not here.

## Recognised Agent Set

The fixed table naming the three agents and how to recognise each. Lives in exactly one place,
as FR-005 requires.

| Field | Meaning |
|---|---|
| name | Display name and match value: claude, pi or opencode |
| waiting_match | Tail-of-content signature meaning this agent is blocked on the user (R9) |

Recognition is an exact match of the pane's reported foreground command against name. All
three supported agents were measured reporting their own name, so no second matching strategy
exists (R2). Adding an agent means adding one row and verifying it against a live pane.

## Activity State

An enumeration with exactly three values and no unknown member.

| Value | Meaning | Determined by |
|---|---|---|
| waiting | Blocked asking the user something | Tail of content matches this agent's waiting signature. Checked first. |
| working | Producing output | Fingerprint changed within the last two ticks |
| done | Alive but at rest | Neither of the above |

**Transitions**: any state may follow any other. The classifier holds no state beyond the
fingerprint history, so no ordering constraint exists or is enforced. The only smoothing is
the two-tick window on working, which exists solely to stop rapid alternation between working
and done during bursty output. Because the fingerprint is only sampled once a second, and a
pane's last real change can land just after a sample is taken, that window's worst case is not
two seconds but three: up to one second before the change is even sampled, plus the two-tick
grace once it is (research.md R9). Three seconds is the figure the rest of the spec checks
against.

## Sample Record

One line of the cache file. This is the only thing that persists between refresh ticks.

| Field | Meaning |
|---|---|
| pane_ref | Which pane this fingerprint belongs to |
| fingerprint | A short digest of that pane's captured content at the last tick |
| changed_at | The moment at which the fingerprint last differed from its predecessor |

**Lifecycle**: rewritten in full each tick from the panes observed during that tick, so records
for vanished panes disappear on their own. An absent or unreadable file means every pane has no
cache entry on the tick that discovers this. A pane with no cache entry — either the first tick
it is ever seen, or the first tick following a lost or deleted cache file — is treated exactly
like a pane whose fingerprint just changed: it reads as working for the same two-tick grace
window described above (about two seconds), unless its content already matches its agent's
waiting signature, in which case waiting still wins (classify_state checks waiting first
regardless of tick count). This is a cosmetic, self-correcting degradation and does not trigger
FR-017's error path.

## Overview Selection

Which single Agent Instance the cursor is on. Held by fzf rather than by the plugin, and
identified by pane_ref so it survives a refresh (R5). It is the argument to both the preview
and the jump.
