---
description: Classify a meeting transcript into decided, discarded, deferred and open (Phase 1)
argument-hint: [transcript-path] [--out-dir=...] [--code-dir=...]
tags: [meeting, docs]
---

Launch the `transcript-analyst` agent to execute Phase 1: read the transcript end to end and produce the classified ledger every other document is built from.

This will:

1. Read the transcript from the first line to the last, without keyword-searching it.
2. Sort every substantive point into exactly one of DECIDED, DISCARDED, DEFERRED or OPEN.
3. Scan forward from every point for **reversals** - proposals that were revised later in the same conversation - and record the final position with both citations.
4. Flag decisions too small for their own ADR as `not-an-ADR`.
5. Resolve the places the meeting named in the existing code to real, verified file paths.
6. Assign a claim ID (`L-001`, ...) to every row, so traceability is captured at read time rather than retrofitted.

**Why the full read matters**: meetings revise themselves. A number is proposed at minute 14 and changed at minute 17. Searching for the topic returns both with equal confidence and no ordering, and the proposal usually reads more quotably. Sequence is data.

**Usage**:

```
/meeting-map                                    # TRANSCRIPT.md -> docs/meeting/LEDGER.md
/meeting-map notes/kickoff.md                   # explicit transcript
/meeting-map --out-dir=docs/meetings/2026-07    # custom output location
/meeting-map --code-dir=../service              # cross-reference a different codebase
```

**Parameters**:

- `--transcript=<path>` - transcript to read. Also accepted positionally. Default: `TRANSCRIPT.md`
- `--out-dir=<path>` - where the ledger is written. Default: `docs/meeting`
- `--code-dir=<path>` - codebase to resolve named integration points against. Default: `.`
- `--speaker-pattern=<regex>` - override the turn pattern for transcripts not in `[hh:mm] Name:` form.

**Output**: `{out-dir}/LEDGER.md` - participants, the four buckets, a reversals table, constraints and numbers, verified code hooks, conventions to reuse, and a coverage count.

**Next**: `/meeting-actions` to derive the work ledger, or `/meeting-docs` to write the documents.

---

## Implementation Instructions

When the user invokes `/meeting-map`:

Parse arguments to extract:

- First bare (non-flag) argument, if present: the transcript path.
- `--transcript=<path>`: transcript path. Default `TRANSCRIPT.md`. A bare argument takes precedence if both appear.
- `--out-dir=<path>`: output directory. Default `docs/meeting`.
- `--code-dir=<path>`: codebase root. Default `.`
- `--speaker-pattern=<regex>`: optional turn pattern override.

Before dispatching, confirm the transcript file exists. If it does not, stop and say so - do not launch the agent against a missing file.

**Parallelism policy: a single agent instance.** One transcript demands one coherent reading; reversal detection depends on holding the whole conversation at once, and splitting the transcript across instances is exactly how a reversal gets missed.

Launch the `transcript-analyst` agent with the Task tool:

**Without options:**
```
Task tool:
- subagent_type: transcript-analyst
- prompt: "Execute Phase 1: read the transcript end to end and produce the classified ledger, with --transcript=TRANSCRIPT.md --out-dir=docs/meeting --code-dir=."
```

**With an explicit transcript:**
```
Task tool:
- subagent_type: transcript-analyst
- prompt: "Execute Phase 1: read the transcript end to end and produce the classified ledger, with --transcript=notes/kickoff.md --out-dir=docs/meeting --code-dir=."
```

**With multiple options:**
```
Task tool:
- subagent_type: transcript-analyst
- prompt: "Execute Phase 1: read the transcript end to end and produce the classified ledger, with --transcript=notes/kickoff.md --out-dir=docs/meetings/2026-07 --code-dir=../service"
```

**With a non-standard transcript format:**
```
Task tool:
- subagent_type: transcript-analyst
- prompt: "Execute Phase 1: read the transcript end to end and produce the classified ledger, with --transcript=notes/raw.txt --out-dir=docs/meeting --code-dir=. --speaker-pattern=^([0-9]{1,2}:[0-9]{2})\\s+-\\s+([^:]+):"
```

When the agent reports back, relay to the user: the bucket counts, **how many reversals were found**, any passage the agent could not classify, and the ledger path. Call out a zero-reversal result explicitly - it is either a genuinely linear meeting or a skipped pass, and the agent is required to say which.
