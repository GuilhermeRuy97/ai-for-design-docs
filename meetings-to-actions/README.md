# meetings-to-actions

A Claude Code plugin that turns a meeting transcript into verified, traceable technical documentation.

A meeting decides things. Then the decisions live in a 55-minute recording nobody will re-listen to, and someone writes a summary in which every idea mentioned has quietly become a requirement. This plugin exists to prevent that specific failure, and to prove mechanically that it did.

See [USAGE.md](USAGE.md) for installation and the command reference.

---

## Why this exists

There is an existing plugin family that mines architecture decisions from a **codebase**. This one mines them from a **transcript**. The two are complementary and non-overlapping: a codebase records what was built, and a transcript records what was decided, rejected, postponed and left open - four different things that a codebase cannot distinguish and a naive summarizer flattens into one.

The value is concentrated in three places.

### 1. Reversal detection

Meetings revise themselves. A retry count is proposed at minute 14 and changed at minute 17. A field's source is agreed and then moved somewhere else three turns later.

A keyword search for the topic returns the proposal and the revision with equal confidence and no ordering - and the proposal usually reads more quotably, because it was stated more fully. So the summary records the value that was abandoned, cites a real speaker saying a real sentence, and is wrong in a way no citation check can detect.

`/meeting-map` therefore reads the transcript from the first line to the last and runs an explicit forward scan for four reversal signals: direct contradiction, a revised number, an accepted counter-proposal, and a constraint that invalidates an earlier approach. Reversals get their own section with both citations, so a later reader cannot "correct" the document back to the proposal.

### 2. Bucket discipline

DECIDED, DISCARDED, DEFERRED and OPEN look similar in a summary and behave completely differently downstream:

- A **discarded** item resurfacing as a requirement means the document contradicts the meeting.
- A **deferred** item resurfacing as a requirement means the team builds something it agreed not to build yet.
- An **open** item written as decided means an unresolved question ships as a commitment.

Every point goes in exactly one bucket, each bucket has one destination, and `/meeting-actions` explicitly refuses to derive work from a discarded item - the commonest route by which a rejected idea re-enters a plan.

### 3. Mechanical verification

`scripts/verify-citations.sh` and its PowerShell twin check four things: that every `[hh:mm] Name` citation pair appears verbatim in the transcript, that every referenced path exists or was declared `(new)`, that every relative link resolves, and that every number a document asserts *about itself* is true of itself.

This ships as code rather than as instructions to a model, for one reason: **a model re-reading its own document confirms it.** A regex that checks each citation pair against a transcript index does not. Prose instructions also get improvised differently on each run, and the improvisation is exactly where a plausible fabrication survives.

Matching is on the **pair**, never the timestamp alone. One timestamp usually holds several speakers, and a document citing the wrong one of them is a fabricated attribution that reads perfectly.

---

## What the verification cannot catch

This section matters more than the feature list. A passing run is not a correct document.

**An alternative nobody proposed**, written up as though it had been debated, passes every check in this plugin. Its citations are real, its paths exist, its links resolve. So do:

- a requirement that inverts a decision while citing a turn that genuinely occurred;
- content at the wrong altitude - the FDD's error matrix reprinted in the RFC;
- a discarded idea reintroduced as a requirement, cited accurately to the moment it was discussed and rejected;
- an owner inferred from someone's role rather than from a commitment they made.

The scripts cover fabricated citations, path and link integrity, and documents lying about their own statistics. Everything above is defended by **review rules and command sequencing** instead:

| Defence | Lives in | Against |
| --- | --- | --- |
| Read in full, never search; forward-scan for reversals | `references/classification-rubric.md` | recording an abandoned proposal as the decision |
| One bucket per point; three destinations never merged | `references/classification-rubric.md` | discarded and deferred items becoming requirements |
| Real alternatives first; inferred ones labelled `plausible, not debated` and never placed first | `references/citation-rules.md` | inference laundered into fact |
| `DERIVED` for content a decision requires but nobody stated | `references/citation-rules.md` | invented citations, and silent omissions |
| Owner only with `owner-evidence`; `unassigned` is a valid answer | `references/citation-rules.md` | invented commitments |
| The duplication test, and a per-document "belongs elsewhere" table | `references/altitude-contract.md` | RFC/FDD duplication |
| Claim IDs assigned at read time | `references/classification-rubric.md` | traceability retrofitted as a formatting pass |
| Two-wave ADR gate in `/meeting-docs` | `commands/meeting-docs.md` | links written before their targets exist |

`RESULT: PASS` means *no mechanical defect was found*, and nothing more. Only a human reviewer can confirm the rest.

---

## How it is built

```
meetings-to-actions/
├── .claude-plugin/marketplace.json     this folder is its own single-plugin marketplace
└── plugins/meetings-to-actions/
    ├── commands/     5 thin commands: parse arguments, dispatch agents, state parallelism
    ├── agents/       4 agents carrying the domain judgement
    ├── references/   4 rubrics and contracts the agents read at runtime
    ├── templates/    5 output skeletons
    └── scripts/      the verification pair, plus fixtures and an oracle
```

**Commands are thin, agents are fat.** A command parses `--flags` and dispatches; the judgement lives in the agent. Each command states its parallelism policy explicitly: `/meeting-docs` fans out one agent per document, everything else runs a single instance - `/meeting-map` because reversal detection needs the whole conversation held at once, `/meeting-trace` and `/meeting-verify` because they are whole-package operations that would conflict.

**Rubrics live in `references/`, not in the agents.** Four agents need the same citation rules; duplicating them into four prompts guarantees they drift. The agents read the files via `${CLAUDE_PLUGIN_ROOT}` instead.

**One normative contract for two scripts.** `references/verification-contract.md` owns every regex, exclusion rule, metric label, output column and exit code. Both scripts declare `CONTRACT_VERSION` and open with a comment saying behaviour is specified there, not in them. `--selftest` runs each against shared fixtures and diffs its own output against a single oracle - which carries a literal `[IMPL]` token where the banner names the implementation, so one oracle serves both. The fixtures deliberately seed one instance of every defect class *and* every tricky pass case: two speakers sharing a timestamp, a path declared `(new)` in a different document, a path beneath a declared-new directory, an `application/json`, a `POST /admin/x/:id/y`, and an empty code span.

---

## Design decisions worth knowing

**Only text inside backticks or code fences is scanned for paths.** This single rule removes almost every false positive, because documents consistently backtick real paths and leave path-shaped English (`read/write`, `and/or`, `pass/fail`) bare.

**The new-file registry is run-scoped, not per-line.** A package declares `src/worker.ts (new)` once in its design document; every other document may then reference it freely. Requiring the marker on every line makes correct document sets fail. A declared *directory* covers everything beneath it. And a path that already resolves is never registered, because a marker frequently sits on a line naming both an existing file and a planned one - registering the existing one would pollute the report and mask its later deletion.

**A transcript whose format does not match is exit 2, never exit 0.** Silence is the dangerous outcome: a run that indexes zero speaker turns and reports every citation as fine is worse than no run at all.

**Percentages are compared with a 0.1pp tolerance**, and a self-claim the script cannot recount becomes a warning rather than a silent pass.

---

## Platform notes

Both scripts are pure ASCII and produce LF output on every platform.

- **bash**: `set -euo pipefail`, `\r` stripped from every line, no `grep -P`, and no subprocess per line or per token - forks dominate runtime on Windows, and the first working version took minutes on a corpus that now takes eight seconds.
- **PowerShell 5.1**: no ternary, no `??`, no `-AsHashtable`. Hashtables are built with `[StringComparer]::Ordinal`, because PowerShell's `@{}` literal is **case-insensitive** and would let a document citing `[10:00] BRUNO` find the key `10:00|Bruno` - the fabricated-attribution check silently passing, which is the exact defect the script exists to catch.
- **`.ps1` files must stay pure ASCII.** PowerShell 5.1 reads a BOM-less `.ps1` as ANSI, so a UTF-8 em-dash arrives as three cp1252 characters ending in a smart closing quote, which terminates the enclosing string and cascades into parse errors dozens of lines away from the cause.

---

## Status

Version 1.0.0, contract v1. Both implementations pass `--selftest` and produce byte-identical JSON on a 15-document corpus.
