---
description: Write the ADRs, RFC, FDD and PRD from the ledger at correct altitudes (Phase 3)
argument-hint: [adr|rfc|fdd|prd|all] [--out-dir=...] [--adr-dir=...]
tags: [meeting, docs]
---

Launch `design-doc-writer` agents to execute Phase 3: write the design documents from the classified ledger, each at its own altitude.

**Prerequisites**: `/meeting-map` must have produced a ledger. `/meeting-actions` is recommended first - its ADR candidates determine how many ADRs get written.

**What it does**:

1. **Wave 1** - one agent per ADR candidate, in parallel. Each writes exactly one decision record.
2. **Gate** - waits until every ADR file exists on disk.
3. **Wave 2** - the RFC, FDD and PRD in parallel, each linking to the ADRs rather than restating them.

**Why the two waves**: the RFC, FDD and PRD all link to the ADRs. Written in one flat batch, they emit links to files that do not exist yet, and the next `/meeting-verify` run reports broken links that the pipeline inflicted on itself. The gate makes that failure impossible rather than merely unlikely.

**Altitude separation** is enforced from `references/altitude-contract.md`. The RFC speaks in decisions and links to why; the FDD speaks in implementation. Endpoint payloads, the error matrix, header lists and schemas are FDD-only - an RFC containing them is the single most common quality failure in this kind of package.

**Usage**:

```
/meeting-docs all                        # ADRs, then RFC + FDD + PRD
/meeting-docs adr                        # just the decision records
/meeting-docs rfc,fdd                    # a subset, ADRs assumed to exist
/meeting-docs all --out-dir=docs2        # write elsewhere, leaving docs/ untouched
```

**Parameters**:

- First bare argument - comma-separated list from `adr`, `rfc`, `fdd`, `prd`, or `all`. Default: `all`
- `--out-dir=<path>` - where PRD.md, RFC.md and FDD.md are written. Default: `docs`
- `--adr-dir=<path>` - where ADR files are written. Default: `{out-dir}/adrs`
- `--ledger=<path>` - the ledger to read. Default: `docs/meeting/LEDGER.md`
- `--code-dir=<path>` - codebase for verifying file paths. Default: `.`

**Output**: `{adr-dir}/ADR-NNN-title-in-kebab-case.md`, `{out-dir}/RFC.md`, `{out-dir}/FDD.md`, `{out-dir}/PRD.md`

**Next**: `/meeting-trace`, then `/meeting-verify`.

---

## Implementation Instructions

When the user invokes `/meeting-docs`:

### Step 1: Parse arguments

- First bare argument: comma-separated document types. Accept `adr`, `rfc`, `fdd`, `prd`, `all`. Default `all`.
- `--out-dir=<path>`: default `docs`.
- `--adr-dir=<path>`: default `{out-dir}/adrs`.
- `--ledger=<path>`: default `docs/meeting/LEDGER.md`.
- `--code-dir=<path>`: default `.`

Confirm the ledger exists. If it does not, stop and tell the user to run `/meeting-map` first.

### Step 2: Wave 1 - the ADRs, one agent per decision

Read the ledger. Collect every DECIDED row marked ADR-worthy - that is, **excluding** rows flagged `not-an-ADR`. Number them sequentially from `ADR-001`, continuing past any ADR files already present in `--adr-dir`.

**IMPORTANT**: launch one agent per ADR, all in a single message with multiple Task tool calls. Do not run them sequentially. One agent per decision, never one agent for all decisions - a single agent writing seven records reliably blurs them into each other.

For a ledger with three ADR-worthy decisions:

```
Task 1:
- subagent_type: design-doc-writer
- prompt: "Write exactly one document: ADR-001 at docs/adrs/ADR-001-outbox-pattern-in-mysql.md, for the decision at ledger row L-003. Use --ledger=docs/meeting/LEDGER.md --code-dir=."

Task 2:
- subagent_type: design-doc-writer
- prompt: "Write exactly one document: ADR-002 at docs/adrs/ADR-002-separate-worker-process.md, for the decision at ledger row L-007. Use --ledger=docs/meeting/LEDGER.md --code-dir=."

Task 3:
- subagent_type: design-doc-writer
- prompt: "Write exactly one document: ADR-003 at docs/adrs/ADR-003-retry-with-backoff.md, for the decision at ledger row L-011. Use --ledger=docs/meeting/LEDGER.md --code-dir=."
```

If only `adr` was requested, stop here and report.

### Step 3: The gate

**Do not start wave 2 until every ADR file from wave 1 exists on disk.** List `--adr-dir` and confirm. If any agent failed to produce its file, report which and stop - wave 2 would otherwise write links into a hole.

### Step 4: Wave 2 - RFC, FDD and PRD in parallel

Launch one agent per requested document, all in a single message:

```
Task 1:
- subagent_type: design-doc-writer
- prompt: "Write exactly one document: the RFC at docs/RFC.md. Use --ledger=docs/meeting/LEDGER.md --adr-dir=docs/adrs --code-dir=. Link to the ADRs; do not restate them."

Task 2:
- subagent_type: design-doc-writer
- prompt: "Write exactly one document: the FDD at docs/FDD.md. Use --ledger=docs/meeting/LEDGER.md --adr-dir=docs/adrs --code-dir=. Include the mandatory integration section naming only verified file paths."

Task 3:
- subagent_type: design-doc-writer
- prompt: "Write exactly one document: the PRD at docs/PRD.md. Use --ledger=docs/meeting/LEDGER.md --adr-dir=docs/adrs --code-dir=."
```

### Step 5: Report

Collect the agents' reports and relay: each path written with its line count, the total citation count, the number of `DERIVED` items, and - called out separately - **every alternative labelled `plausible, not debated`**, with the reason no real one was available. That label is the honest marker for inference, and the user should see where it landed rather than discovering it later.

Recommend `/meeting-trace` next, then `/meeting-verify`.

## Error Reference

| Problem | Cause | Fix |
| --- | --- | --- |
| Broken ADR links after a run | Wave 2 started before wave 1 finished | The Step 3 gate was skipped; re-run `/meeting-docs` |
| An ADR restating the FDD | Altitude contract not read | The agent must read `references/altitude-contract.md` first |
| Seven near-identical ADRs | One agent wrote them all | One agent per decision, always |
| `not-an-ADR` items became ADRs | Ledger flags ignored in Step 2 | Filter DECIDED rows on the flag |
