---
description: Mechanically verify every citation, path, link and self-reported count
argument-hint: [--docs=...] [--only=citations,paths,links,stats] [--strict]
tags: [meeting, docs]
---

Launch the `traceability-auditor` agent in `verify` mode to run `scripts/verify-citations.*` over the package and report what fails. **This command reports; it does not fix.**

**What it checks**:

| Check | What it proves |
| --- | --- |
| `citations` | Every `[hh:mm] Name` pair appears verbatim in the transcript. Matching is on the **pair**, never the timestamp alone - one timestamp usually holds several speakers, and citing the wrong one is a fabricated attribution that reads perfectly. |
| `paths` | Every referenced repo path exists, or was declared `(new)` somewhere in the package. |
| `links` | Every relative markdown link resolves. |
| `stats` | Every number a document asserts about itself is true of that document. |

**Why a script and not a careful re-read**: a model re-reading its own document confirms it. A regex that checks each `[hh:mm] Name` pair against the transcript index does not. The whole reason this check exists as shipped code rather than as instructions is that the instructions get improvised differently each run, and the improvisation is exactly where a plausible-looking fabrication survives.

**What it cannot catch** - stated in every report, not just failing ones:

- An alternative nobody proposed, written up as though it had been debated. Real citations, real paths, resolving links. Passes everything.
- A requirement that inverts a decision while citing a turn that exists.
- Content at the wrong altitude.
- A discarded idea reintroduced with an accurate citation to the moment it was discussed.

`RESULT: PASS` means no mechanical defect was found. It does not mean the document is right.

**Usage**:

```
/meeting-verify                                  # all four checks over docs/
/meeting-verify --docs=docs2                     # verify a scratch copy
/meeting-verify --only=citations                 # citations alone
/meeting-verify --strict                         # treat warnings as blocking
```

**Parameters**:

- `--docs=<path[,path]>` - files or directories to check. Default: `docs`
- `--transcript=<path>` - transcript to verify citations against. Default: `TRANSCRIPT.md`
- `--root=<path>` - base for resolving repo-relative paths. Default: `.`
- `--only=<list>` - subset of `citations,paths,links,stats`. Default: all
- `--strict` - exit non-zero on warnings as well as failures

**Exit codes**: `0` clean - `1` failures found - `2` setup error (including a transcript whose format did not match, which must never be reported as a pass) - `3` `--strict` with warnings only.

**Output**: the verification report, verbatim, ending with `No fixes applied.`

---

## Implementation Instructions

When the user invokes `/meeting-verify`:

Parse arguments to extract:

- `--docs=<path[,path]>`: default `docs`.
- `--transcript=<path>`: default `TRANSCRIPT.md`.
- `--root=<path>`: default `.`
- `--only=<list>`: default all four checks.
- `--strict`: flag.

**Parallelism policy: a single agent instance.** The verification is one whole-package measurement, and two concurrent reports would invite the user to reconcile them.

Launch the `traceability-auditor` agent with the Task tool:

**Without options:**
```
Task tool:
- subagent_type: traceability-auditor
- description: Verify package traceability
- prompt: "Execute Phase 5 in verify mode: run the verification script and report findings without fixing anything, with --docs=docs --transcript=TRANSCRIPT.md --root=."
```

**Against a scratch copy:**
```
Task tool:
- subagent_type: traceability-auditor
- description: Verify package traceability
- prompt: "Execute Phase 5 in verify mode: run the verification script and report findings without fixing anything, with --docs=docs2 --transcript=TRANSCRIPT.md --root=."
```

**A single check, strictly:**
```
Task tool:
- subagent_type: traceability-auditor
- description: Verify package traceability
- prompt: "Execute Phase 5 in verify mode: run the verification script and report findings without fixing anything, with --docs=docs --transcript=TRANSCRIPT.md --root=. --only=citations --strict"
```

The agent runs the script itself, via bash on any platform where bash is available (including Git Bash on Windows) and via the PowerShell twin otherwise. It must confirm both implementations report the same contract version before trusting either.

**When the agent reports back**: relay the report verbatim. Do not summarise the findings away, do not reorder them, and **do not fix anything** unless the user asks for that as a separate, explicit instruction. The point of this command is that the operator sees the complete failure list before any edit - a report that arrives already half-repaired cannot be reasoned about.

If the user then asks for fixes, treat each finding on its merits: a `fabricated-attribution` is removed or re-sourced, never reworded to sound less specific.

## Error Reference

| Result | Cause | What it means |
| --- | --- | --- |
| exit 2, `no speaker turns indexed` | Transcript is not in `[hh:mm] Name:` form | A setup problem. Pass `--speaker-pattern`. Never a pass. |
| `fabricated-attribution` | Real timestamp, real speaker, wrong pairing | A fabricated citation. The detail names who actually spoke. |
| `missing-path` | File referenced but absent and never declared `(new)` | Either a typo or a planned file missing its marker. |
| `broken-link` on an ADR | Document written before the ADR existed | A `/meeting-docs` wave-ordering failure, not a content defect. |
| `stat-mismatch` | A document's self-reported count is wrong | The number was asserted, not counted. |
| 0 citations checked | Wrong `--docs` or `--transcript` | Investigate the invocation before believing the pass. |
