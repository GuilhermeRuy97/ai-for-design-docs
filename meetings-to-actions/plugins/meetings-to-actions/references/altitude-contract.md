# Altitude Contract

Which document says what. Read by `design-doc-writer` before it writes anything.

Duplicated content across documents is the single most reliable sign that
something is in the wrong place. Each document answers a different question, and
a passage that answers two of them belongs to one and is trespassing in the
other.

---

## The altitudes

| Document | Answers | Register | Length |
| --- | --- | --- | --- |
| **PRD** | Why, and what | Product / business | As long as the requirements need |
| **RFC** | What we propose, and what is still open | Architecture | 2-4 pages |
| **ADR** | Why exactly this, and not the alternative | One point decision | 60-120 lines each |
| **FDD** | How to build it | Implementation | Deep; length is not a fault |
| **Tracker** | Where each item came from | Cross-cutting | One row per claim |

In one sentence: **the RFC proposes and opens for review, the ADRs record each
closed decision, the FDD details how to build.**

---

## The duplication test

Before keeping a paragraph, ask: *would this sit equally well in another document
in this package?*

- If yes, it belongs in exactly one of them - decide which and delete the other.
- If it must be referenced from two places, put it in one and **link** to it.
- A restatement is not a summary. "See ADR-003 for the retry schedule" is a
  summary. Reprinting the schedule is duplication.

---

## Belongs elsewhere

| Content | Home | Not in |
| --- | --- | --- |
| Business case, customer names, revenue risk | PRD | RFC, FDD |
| Success metrics and targets | PRD | RFC |
| Functional / non-functional requirements | PRD | RFC, FDD |
| High-level component shape, data direction | RFC | PRD |
| Guarantees and non-guarantees | RFC | PRD |
| Alternatives with the trade-off that killed them | ADR (summarised in RFC) | FDD |
| Rationale for a decision | ADR | RFC, FDD |
| Open questions | RFC | PRD, FDD |
| Endpoint payloads, request/response examples | FDD | RFC |
| Error-code matrix | FDD | RFC, ADR |
| HTTP header names, content types | FDD | RFC |
| Table schemas, columns, indexes | FDD | RFC |
| Retry state fields, persistence detail | FDD | RFC, ADR |
| File-by-file integration table | FDD | RFC, ADR |
| Observability metric names and labels | FDD | RFC |
| Provenance of every claim | Tracker | everywhere else |

The RFC is where altitude discipline usually fails, and it fails in a specific
way: with detailed ADRs already written, restating them in the RFC feels like
being thorough. A correct RFC contains **no** payloads, **no** error table, **no**
header list, **no** schema. It says what was decided and links to why.

---

## Cross-document consistency

- A number stated in two documents must be the same number. When in doubt, the
  FDD holds the authoritative value and the others link to it.
- Every decision named in the PRD's trade-offs section has an ADR.
- Every ADR is linked from the RFC's related-decisions section.
- Every path named in the FDD's integration section exists, or is marked `(new)`.
- Wave order matters: ADRs must exist on disk before the RFC, FDD or PRD link
  them, or the link check fails on a wound the pipeline inflicted on itself.

---

## Production order

ADRs -> RFC -> FDD -> PRD -> Tracker.

Decisions are the skeleton; everything else hangs off them. Writing the PRD first
produces a generic PRD that the rest of the package then has to accommodate.
Writing the tracker last makes it a formatting pass instead of a check.
