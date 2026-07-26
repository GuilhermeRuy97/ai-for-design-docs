---
description: Build the traceability tracker mapping every documented item to its origin (Phase 4)
argument-hint: [--docs=...] [--output=...]
tags: [meeting, docs]
---

Launch the `traceability-auditor` agent in `trace` mode to build the tracker: one row per identifiable item, mapped to the transcript turn or source file that established it.

**Prerequisites**: the documents must exist (`/meeting-docs`), and the ledger from `/meeting-map` supplies the provenance.

**What it does**:

1. Sweeps every document for identifiable items - requirements, decisions, constraints, trade-offs, alternatives, integration points, open questions, risks.
2. Maps each to its ledger claim ID rather than re-deriving where it came from.
3. Writes the table: `ID | Document | Type | Content | Source | Location`.
4. **Counts the coverage summary from the file it just wrote**, then re-runs the `stats` check against its own output to prove the numbers are true of the file.
5. Lists any item whose Location cannot be filled - those have no identifiable origin and are the finding.

**Why it counts rather than estimates**: a coverage summary claiming "223 rows, 81.6% from transcript" is a claim like any other, and the least likely to be checked - it is written in the register of a measurement while usually being a guess. The `stats` check exists because that specific failure is invisible to a citation check.

**Usage**:

```
/meeting-trace                                  # docs/ -> docs/TRACKER.md
/meeting-trace --docs=docs2 --output=docs2/TRACKER.md
```

**Parameters**:

- `--docs=<path>` - files or directories to sweep. Default: `docs`
- `--output=<path>` - tracker path. Default: `docs/TRACKER.md`
- `--ledger=<path>` - ledger supplying claim IDs. Default: `docs/meeting/LEDGER.md`
- `--transcript=<path>` - transcript, for the stats self-check. Default: `TRANSCRIPT.md`

**Output**: `{output}` - the traceability table, a coverage summary counted from the file, and a section listing items with no identifiable source.

**Next**: `/meeting-verify`.

The tracker template is injected below so the agent reproduces its metric labels exactly - those four labels are what `scripts/verify-citations.*` recounts, and rewording one silently disables the check.

Tracker template: @${CLAUDE_PLUGIN_ROOT}/templates/tracker.md

---

## Implementation Instructions

When the user invokes `/meeting-trace`:

Parse arguments to extract:

- `--docs=<path[,path]>`: files or directories to sweep. Default `docs`.
- `--output=<path>`: tracker output path. Default `docs/TRACKER.md`.
- `--ledger=<path>`: default `docs/meeting/LEDGER.md`.
- `--transcript=<path>`: default `TRANSCRIPT.md`.

Confirm the documents exist. Warn, but continue, if the ledger is missing - the tracker can still be built by reading the documents, it just loses the claim-ID mapping and becomes a retrospective sweep rather than a check. Say so explicitly if that happens.

**Parallelism policy: a single agent instance, never parallel.** The tracker is one file assembled from every document at once; concurrent instances would both write it and the last one would win, silently discarding the other's rows.

Launch the `traceability-auditor` agent with the Task tool:

**Without options:**
```
Task tool:
- subagent_type: traceability-auditor
- description: Build traceability tracker
- prompt: "Execute Phase 4 in trace mode: build the traceability tracker, with --docs=docs --output=docs/TRACKER.md --ledger=docs/meeting/LEDGER.md --transcript=TRANSCRIPT.md"
```

**With a scratch output directory:**
```
Task tool:
- subagent_type: traceability-auditor
- description: Build traceability tracker
- prompt: "Execute Phase 4 in trace mode: build the traceability tracker, with --docs=docs2 --output=docs2/TRACKER.md --ledger=docs/meeting/LEDGER.md --transcript=TRANSCRIPT.md"
```

When the agent reports back, relay: the total row count, the per-document breakdown, the TRANSCRIPT percentage, whether the `stats` self-check passed, and **every item with no fillable Location**. That last list is the most valuable output of this command - each entry is a claim in the package with no identifiable origin, which means it is either a `DERIVED` item that was not labelled or something nobody ever said.
