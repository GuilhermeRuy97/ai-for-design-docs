# From Meeting to Document — Production Process

> This file documents how the design-docs package in [`docs/`](docs/) was produced.

---

## About the challenge

A company running an Order Management System in production decided to build an Order Status Notification Webhooks System. The decision was made in a 55-minute technical meeting between a tech lead, a PM, two engineers, and a security engineer — and then nothing was written down. The only records are the call transcript ([`TRANSCRIPT.md`](TRANSCRIPT.md)) and the existing application code.

The task is to turn those two sources into a documentation package an engineering team could actually start implementing from: a PRD, an RFC, an FDD, a set of ADRs, a traceability tracker, and this process document. The hard constraint is that **nothing may be invented**. Every requirement, decision, and constraint must trace back to a timestamp in the transcript or to a real file in the repository — and the application code itself is read-only reference material, not something to modify. The real difficulty is not generating text; it is filtering. The meeting closes some decisions, explicitly discards others, and defers a third group. Getting the discarded ideas *out* of the documentation matters as much as getting the decided ones in.

## AI tools used

| Tool | Role |
| --- | --- |
| **Claude Code (Sonnet 5.0 and Opus 5.0)** | Main production tool. Read the entire codebase and transcript directly from disk, produced every document, and ran the verification scripts described below |
| **`CLAUDE.md` (project context file)** | Generated at the start via `/init`, with the challenge brief as context, then kept as the persistent working brief: the read-only constraint, the document altitude table, the architecture map of the existing OMS, and the known transcript traps. Loaded automatically into every subsequent session so context did not have to be re-established |
| **PowerShell (driven by the AI)** | Mechanical verification. Not a writing tool, but the thing that caught the one real hallucination |
| **`adrs-management` plugin** | Enabled in `.claude/settings.local.json`. Ultimately **not** used for generation — it mines decisions *from a codebase*, whereas this challenge's decisions come from a *transcript*. Noted here because rejecting a tool is part of the process |

## Workflow adopted

I followed the execution order suggested in the brief, which front-loads the decisions:

1. **Contextualization.** Had the AI map the existing application before writing anything — module structure, the `changeStatus` transaction, error classes, middleware, logger. This was captured in `CLAUDE.md` so it never had to be re-derived.
2. **Full transcript read.** Deliberately read end to end rather than searched. This mattered: several decisions are *reversed* a few lines after being proposed, and keyword search would have captured the wrong version (see Iteration 3).
3. **ADRs first** — seven of them, each one decision.
4. **RFC** on top of the approved decisions, linking to the ADRs rather than restating them.
5. **FDD** — the implementation spec, including the mandatory integration section.
6. **PRD** — last of the major documents, largely a consolidation.
7. **Tracker** — kept current alongside the documents (see Iteration 6; this did not go to plan).
8. **This README**, then a final acceptance sweep against the brief's checklist.

**How the interaction was organized.** Each document was produced as its own review cycle: generate → verify mechanically → review for altitude violations → correct → move on. I did not let the AI produce the whole package in one pass, specifically so that an error in the decision layer could not propagate into four downstream documents. At the ADR gate I reviewed before allowing the RFC to start.

The single most valuable habit was **making the AI verify its own output with a script instead of by re-reading**. An AI re-reading its own document tends to confirm it. A regex that checks every `[hh:mm] Name` citation against the transcript does not.

## Custom prompts

**1. The verification pass — run after every document.** This is the prompt that catches fabrication:

```
After writing the document, verify it mechanically rather than by re-reading:

1. Extract every [hh:mm] Speaker citation from the document. Check each one
   against the actual speaker at that timestamp in TRANSCRIPT.md. Report any
   citation where the speaker does not match — that is a fabricated attribution.
2. Extract every src/, prisma/, and tests/ path mentioned. Verify each exists
   on disk. Any path that does not exist must either be removed or explicitly
   labelled as a file this feature creates.
3. Verify every relative markdown link resolves.

Report the results as a pass/fail list. Do not fix anything until I have seen
the failures.
```

**2. The filtering prompt — separating what goes in from what stays out.** Written because the first instinct of a summarizer is to treat everything mentioned as a requirement:

```
Read TRANSCRIPT.md in full before answering — do not keyword-search it.

Classify every technical point raised into exactly one of four buckets, with
the timestamp and speaker for each:

  DECIDED   — closed in the meeting, someone stated the conclusion
  DISCARDED — actively rejected, with the reason it was rejected
  DEFERRED  — postponed to a future phase
  OPEN      — raised and left genuinely undecided

Pay specific attention to points that are PROPOSED and then REVERSED later in
the conversation. Report those separately — the reversal is the decision, not
the proposal.

DISCARDED items must not appear as requirements in any document. DEFERRED items
belong in the PRD's out-of-scope section. OPEN items belong in the RFC's open
questions. Do not merge these three categories.
```

## Iterations and adjustments

Seven substantive correction cycles.

**1. The generic-architecture draft (avoided by front-loading context).** The first instinct when asked to document a webhooks system is to describe a *generic* webhooks system. Forcing the codebase mapping to happen first — and persisting it in `CLAUDE.md` — meant the ADRs were written against `OrderService.changeStatus()` and `AppError` specifically, rather than against an imaginary architecture.

**2. A fabricated citation, caught by script.** The first ADR pass attributed a claim in ADR-001 to Bruno at 09:36. There is no Bruno at that timestamp — 09:36 is Sofia and Larissa discussing the ADMIN role. The prose was plausible and I would not have caught it by reading; the verification regex flagged it in seconds. This is precisely the failure mode the tracker requirement exists to prevent, and it appeared on the very first document. Removed, leaving the one legitimate citation that supported the claim.

**3. An inferred alternative presented as a real one.** ADR-006's "Alternatives Considered" originally led with a standalone notifications service — an alternative I had reasoned into existence, not one anyone discussed. Rather than accept it, I re-read `[09:29]`–`[09:30]` and found a genuine one that had been missed: Diego explicitly asked whether the worker shares the API's `PrismaClient` or opens its own, and Bruno answered. That became the lead alternative, and the two inferred ones were relabelled *plausible, not debated* so no reader mistakes them for quoted rejections. Recording the real alternative also surfaced a consequence worth having — the database connection budget now has to be sized for two processes.

**4. Altitude discipline between RFC and FDD.** With seven detailed ADRs written, the RFC's natural failure mode is restating them. I kept endpoint payloads, the `WEBHOOK_*` error matrix, the header list, and retry-state field design *out* of the RFC entirely and pushed them to the FDD, leaving the RFC to say what we propose and link to why. The brief is explicit that duplicated content across documents means something is in the wrong place.

**5. Marking derived content honestly.** The transcript names only three `WEBHOOK_*` error codes, but the decided rules (64KB ceiling, 10s timeout, replay semantics) require more. Instead of silently inventing codes or omitting necessary ones, the FDD's error matrix carries a per-row source column and states plainly which entries are derived rather than verbatim.

**6. The tracker was being built too late — a process correction, not a content one.** I had planned the tracker as a parallel artefact and then let three documents go by without touching it. Building it retroactively is not equivalent: swept at the end it becomes a formatting exercise over finished prose, whereas built alongside it forces the "where did this come from?" question at the moment the claim is written, which is the only moment the answer is cheap. Caught mid-package and brought current across all four documents at once. The tracker's real value showed up immediately — reconciling it required re-reading everything with only one question in mind.

**7. The tracker lied about itself.** Its coverage summary claimed *"147 rows — PRD 41, RFC 24, FDD 47, ADRs 35"* and a transcript ratio of 78.9%. Nobody had counted; the numbers were estimates written in the confident register of measurements. The real figures are **223 rows — PRD 65, RFC 24, FDD 83, ADRs 51**, at 81.6%. Every figure in that table was wrong except the count of items flagged `DERIVED`. This is a different failure from a fabricated citation and worth naming separately: not an invented source, but a document making an unverified claim *about itself* — and the one kind of error the citation script was never going to catch. All statistics in the final tracker are now computed from the file rather than asserted.

**The final sweep.** The acceptance checklist was then walked item by item, mechanically where possible: 622 citations across every document re-verified against the transcript (0 failures), every `src/`/`prisma/`/`tests/` path confirmed to exist, every relative link resolved. It surfaced one real defect — the ADRs carried `Status` as a metadata bullet rather than a section, which is valid MADR but not visibly the section the brief asks for. Promoted to a `## Status` heading across all seven.

## How to navigate the delivery

```
.
├── README.md              this process document
├── TRANSCRIPT.md          source meeting (unaltered)
├── CLAUDE.md              working brief given to the AI
└── docs/
    ├── PRD.md             product level — why and what
    ├── RFC.md             architecture level — what we propose, what is open
    ├── FDD.md             implementation level — how to build it
    ├── TRACKER.md         traceability of every item to its source (223 rows)
    └── adrs/
        ├── README.md      index of the seven decisions
        └── ADR-001..007   one decision each
```

**Suggested reading order** — follows decreasing altitude, which is also the order a new team member would need them:

1. [`docs/PRD.md`](docs/PRD.md) — the problem, who has it, and what success means.
2. [`docs/RFC.md`](docs/RFC.md) — the proposed approach, the alternatives rejected, and the four questions still open.
3. [`docs/adrs/README.md`](docs/adrs/README.md) — the seven decisions in isolation. Read ADR-001 (outbox) and ADR-002 (worker) first; the rest build on them.
4. [`docs/FDD.md`](docs/FDD.md) — the implementation spec. Section 10, *Integration with the existing system*, is where the feature meets the current code.
5. [`docs/TRACKER.md`](docs/TRACKER.md) — use as a cross-reference while reading anything above.

The application code under `src/`, `prisma/`, and `tests/` is unmodified reference material. Nothing in this delivery changes it.
