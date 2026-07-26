# Classification Rubric

How to sort what was said into buckets that have different futures. Read by
`transcript-analyst` and `action-extractor`.

The single most common failure when turning a meeting into documentation is
flattening everything mentioned into "requirements". A transcript contains at
least four different kinds of statement, and three of them are not requirements.

---

## 1. Read the whole transcript first

**Read start to finish before classifying anything. Do not keyword-search.**

This is not a style preference. Meetings revise themselves: a number is proposed
at minute 14 and changed at minute 17; a mechanism is agreed and then abandoned
when someone raises a constraint. A search for "retry" returns the proposal and
the revision with equal confidence and no ordering, and the proposal usually
reads more quotably. Sequence is data, and search discards it.

---

## 2. The four buckets

Every substantive point goes in **exactly one**.

| Bucket | Test | Destination |
| --- | --- | --- |
| **DECIDED** | Someone stated a conclusion, and nothing later contradicts it | ADR (if architectural) or FDD (if a detail) |
| **DISCARDED** | Actively rejected, with a reason given | PRD "Out of scope", labelled *discarded* |
| **DEFERRED** | Postponed to a later phase; not rejected on its merits | PRD "Out of scope", labelled *deferred* |
| **OPEN** | Raised, discussed, no conclusion reached | RFC "Open questions" |

### Detection cues

**DECIDED** - "let's do X", "okay, X then", "agreed", a number stated and not
challenged, or the facilitator summarising and nobody objecting. Silence
following a clear proposal from the person with authority is assent; silence
following a question is not.

**DISCARDED** - "no, because...", "that won't work since...", "we're not doing
X". The reason is part of the record: an alternative rejected *for a stated
reason* is what makes an ADR's Alternatives section real rather than decorative.

**DEFERRED** - "phase 2", "not now", "later", "out of scope for this one", "let's
revisit". Deferral is a scheduling decision, not a judgement of merit.

**OPEN** - a question asked and left hanging; two positions stated with no
resolution; "we need to find out". If you can write the answer, it was not open.

### The three must never merge

They look similar in a summary and behave completely differently downstream:

- A **discarded** item resurfacing as a requirement means the document
  contradicts the meeting.
- A **deferred** item resurfacing as a requirement means the team builds
  something it agreed not to build yet.
- An **open** item written as decided means an unresolved question ships as a
  commitment.

---

## 3. Reversals

**A point that was proposed and later revised must be recorded at its final
value, citing the revision.** The proposal is history; the reversal is the
decision.

Detection - for every point, scan all *later* turns for:

1. A direct contradiction of the earlier statement.
2. A revised number for the same parameter.
3. Acceptance of a counter-proposal ("fair, let's do it your way").
4. A constraint raised that invalidates the earlier approach.

Reversals get their own section in the ledger, not just a corrected row:

| # | Point | Proposed | Reversed | Final position |
| --- | --- | --- | --- | --- |
| R-1 | {parameter} | {value} `[hh:mm] Name` | {value} `[hh:mm] Name` | {final} |

Recording the reversal explicitly serves two purposes: it stops a later reader
"correcting" the document back to the proposal, and it is the evidence that the
transcript was read rather than searched.

**A point with a reversal may not be filed as DECIDED at its proposal
timestamp.** That row would cite a real speaker saying a real sentence, and
still be wrong - which is why no citation check can catch it.

---

## 4. `not-an-ADR`

Some DECIDED items are real decisions but too small to deserve their own record:
a header name, a byte ceiling, a timeout value, a payload field. Flag these
`not-an-ADR`.

Test: would a reader ever need the *rationale* for this in isolation? A retry
schedule with a stated justification earns an ADR. `Content-Type:
application/json` does not - it belongs in the FDD's contracts section.

Guideline: aim for 5-8 ADR-worthy decisions from a substantial meeting. If you
have 20 candidates, most are `not-an-ADR`. If you have 2, look again for
decisions that were made so smoothly nobody argued.

---

## 5. Code hooks

Where the meeting names a place in the existing system ("inside the
`changeStatus` transaction", "reuse the error classes"), find the real file and
record its path. Verify it exists before writing it down.

Paths for files the feature will *create* are marked `(new)` - never presented as
existing. Both this rubric and `scripts/verify-citations.*` treat that marker as
the declaration.

---

## 6. Claim IDs

Assign an ID to every ledger row as you write it (`L-001`, `L-002`, ...) and
carry it into every document that uses the claim.

This exists so the tracker is not built retroactively. Swept at the end,
traceability becomes a formatting exercise over finished prose. Assigned at read
time, it forces the question "where did this come from?" at the moment the answer
is still cheap - which is the only moment it is cheap.
