# RFC - {Feature name}

| | |
| --- | --- |
| **Author** | {name} |
| **Status** | {Draft / In review / Accepted} |
| **Date** | {YYYY-MM-DD} |
| **Reviewers** | {the meeting participants, by name and role} |
| **Related** | {links to the ADRs, FDD, PRD} |

## 1. Executive summary (TL;DR)

{5-8 lines. What we propose, the single sentence that makes it defensible, and
the headline constraint. A reader who stops here should be able to repeat the
proposal accurately.}

## 2. Context and problem

{2-4 paragraphs. Who is hurting, what they do today, and why the current system
cannot serve them. Cite the customer/stakeholder statements from the meeting.
This is the architecture-level framing, not the product case - the PRD owns the
business narrative.}

## 3. Technical proposal

### Shape of the solution

{A diagram and 3-6 paragraphs. Components, the direction data moves, where the
boundary of the change falls. Name the guarantee the design provides.

Keep it at the level of "an outbox row is written in the same transaction, a
separate worker polls and delivers". The row layout, the header names and the
payload schema belong to the FDD.}

```mermaid
{diagram}
```

### What we guarantee, and what we do not

{Explicit. Delivery semantics, ordering, latency. Stating the non-guarantees
here is what stops them being discovered during implementation.}

### Fit with the existing codebase

{One paragraph. Which existing patterns are reused and what structurally new
thing appears. Link the ADR that decided it. No file-by-file table - that is the
FDD's integration section.}

## 4. Alternatives considered

> At least 2, each one genuinely raised and rejected in the meeting, each with
> the trade-off that motivated rejecting it. Link the ADR that records it.

### 4.1 {Alternative}

{What it was, and the specific reason it lost. Cite `[hh:mm] Name`.}
-> [ADR-NNN](adrs/ADR-NNN-....md)

### 4.2 {Alternative}

{...}

## 5. Open questions

> At least 2. Points genuinely raised and left undecided, or explicitly deferred.
> Each names who raised it and what would settle it. An open question with an
> answer in it is not open - move it to the proposal.

| # | Question | Raised by | What would settle it |
| --- | --- | --- | --- |
| OQ-1 | {question} | {`[hh:mm] Name`} | {the decision or data needed} |

## 6. Impact and risks

### Impact on the existing system

{What changes for code already in production. Be specific about the one or two
places existing behaviour is touched.}

### Risks

| Risk | Probability | Impact | Mitigation |
| --- | --- | --- | --- |
| {risk} | {Low/Medium/High} | {consequence} | {mitigation, cited} |

### Timeline

{What was estimated in the meeting, and what the estimate includes. Cite it.}

## 7. Related decisions

| ADR | Decision |
| --- | --- |
| [ADR-001](adrs/ADR-001-....md) | {one line} |

---

<!-- Budget: 2-4 pages, roughly 150 lines. The RFC proposes and opens for
     review; the ADRs record each closed decision; the FDD details how to build.
     If a passage here would be equally at home in the FDD, it belongs in the
     FDD. See references/altitude-contract.md.

     Specifically absent from a correct RFC: endpoint payloads, the error-code
     matrix, header lists, table schemas, retry-state field design. -->
