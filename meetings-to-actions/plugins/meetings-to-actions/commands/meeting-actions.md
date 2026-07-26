---
description: Derive action items, ADR candidates and open questions from the ledger (Phase 2)
argument-hint: [--ledger=...] [--out-dir=...]
tags: [meeting, docs]
---

Launch the `action-extractor` agent to execute Phase 2: turn the classified ledger into work someone can pick up.

**Prerequisites**: `/meeting-map` must have produced a ledger.

**What it does**:

1. Derives action items from the decisions, constraints and open items in the ledger.
2. Assigns an owner **only where a person accepted the work in their own words**, or the facilitator assigned it and nobody objected - and cites that turn as `owner-evidence`.
3. Records `unassigned` wherever no such evidence exists, with a note on what is known.
4. Keeps stated deadlines exactly as stated. A relative commitment stays relative.
5. Produces one ADR candidate per architectural decision, noting whether the transcript actually contains a real alternative for it.
6. Lists open questions with who raised them and what would settle them.
7. Records discarded items as explicit non-actions, so a later reader does not resurrect them.

**Why `unassigned` is a feature**: an action nobody took is a real finding about the meeting. Filling it with the plausible person destroys that finding and replaces it with a fiction that reads exactly like a fact.

**Usage**:

```
/meeting-actions                                       # docs/meeting/LEDGER.md -> ACTIONS.md
/meeting-actions --ledger=docs/meetings/2026-07/LEDGER.md
/meeting-actions --out-dir=docs/meetings/2026-07
```

**Parameters**:

- `--ledger=<path>` - the ledger to read. Default: `docs/meeting/LEDGER.md`
- `--out-dir=<path>` - where the action ledger is written. Default: `docs/meeting`
- `--transcript=<path>` - transcript, for confirming owner evidence. Default: `TRANSCRIPT.md`

**Output**: `{out-dir}/ACTIONS.md` - action items with evidenced owners, ADR candidates, open questions, deferred items tracked separately, and discarded items recorded as non-actions.

**Next**: `/meeting-docs` to write the documents.

---

## Implementation Instructions

When the user invokes `/meeting-actions`:

Parse arguments to extract:

- `--ledger=<path>`: ledger path. Default `docs/meeting/LEDGER.md`.
- `--out-dir=<path>`: output directory. Default `docs/meeting`.
- `--transcript=<path>`: transcript path. Default `TRANSCRIPT.md`.

Before dispatching, confirm the ledger exists. If it does not, stop and tell the user to run `/meeting-map` first. **Do not fall back to reading the transcript directly** - the classifications would then be unreviewed, and the whole point of the two-phase split is that the buckets get inspected before anything is derived from them.

**Parallelism policy: a single agent instance.** One ledger, one output file.

Launch the `action-extractor` agent with the Task tool:

**Without options:**
```
Task tool:
- subagent_type: action-extractor
- prompt: "Execute Phase 2: derive the action ledger from the classified ledger, with --ledger=docs/meeting/LEDGER.md --out-dir=docs/meeting --transcript=TRANSCRIPT.md"
```

**With a custom ledger location:**
```
Task tool:
- subagent_type: action-extractor
- prompt: "Execute Phase 2: derive the action ledger from the classified ledger, with --ledger=docs/meetings/2026-07/LEDGER.md --out-dir=docs/meetings/2026-07 --transcript=notes/kickoff.md"
```

When the agent reports back, relay: the action count split by evidenced owner versus unassigned, the reason each unassigned item has no owner, the ADR candidate count, and **any ADR candidate for which the transcript contains no real alternative** - that is a warning worth surfacing, because it tells the user in advance which ADR will have to carry a `plausible, not debated` label.
