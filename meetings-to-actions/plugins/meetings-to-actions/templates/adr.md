# ADR-{NNN} - {Decision in one line, stated as the decision, not the topic}

> Title states what was decided ("Outbox pattern in MySQL for order status
> events"), never the question ("How to publish events"). A reader scanning
> filenames must learn the decision without opening the file.

## Status

{Accepted | Proposed | Superseded by [ADR-NNN](ADR-NNN-....md) | Deprecated}

Decided {`[hh:mm] Name`}. Participants: {names}.

> `Status` is a heading, not a metadata bullet. Both are valid MADR; only one is
> visibly the section a reviewer is looking for.

## Context

{2-3 paragraphs, 250-300 words maximum. The forces in play at the time: the
constraint, the existing system, what made this a decision rather than an
obvious default. Every factual claim carries `[hh:mm] Name` or a real file path.

Name the existing code this decision has to live with. An ADR that could have
been written without reading the codebase is not yet specific enough.}

## Decision

{1-2 paragraphs. The decision in the active voice: "We insert the event into an
outbox table inside the existing transaction." Include the concrete parameters
that were actually settled - numbers, names, algorithms - each cited.

If a parameter was proposed and then revised during the meeting, record the
final value and cite the revision, not the proposal. The reversal is the
decision.}

## Alternatives Considered

> Maximum 3. Only alternatives that were genuinely on the table.

### 1. {Alternative} - *discussed in the meeting*

{What it was, who raised it, and the trade-off that killed it. Cite the
rejection: `[hh:mm] Name`.}

### 2. {Alternative} - *plausible, not debated*

{An alternative a reader would reasonably expect to see considered, which nobody
actually raised. Label it exactly like this and never place it first. A reader
must be able to tell a quoted rejection from your reasoning at a glance.}

## Consequences

### Positive

- {What this buys, concretely. Not "better maintainability".}

### Negative

- {What it costs. A decision with no listed cost has not been thought through.}

### Explicit trade-off

{One sentence naming what was given up to get what was gained. This is the
sentence a future reader will come back for.}

## References

- {`src/path/file.ts`} - {why this file matters to the decision}
- {Related: [ADR-NNN](ADR-NNN-....md)}

---

<!-- Budget: 60-120 lines total. Max 3 alternatives, max 5 file references.
     No code snippets - cite file paths, optionally with line numbers.
     Anything that is implementation detail rather than rationale belongs in the
     FDD. See references/altitude-contract.md. -->
