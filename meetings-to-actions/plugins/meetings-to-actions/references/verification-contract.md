# Verification Contract — v1

**Normative.** `scripts/verify-citations.sh` and `scripts/verify-citations.ps1` are two implementations of *this* document. Behaviour is specified here, not in either script. Any behaviour change lands in three files: this contract, both scripts, and `scripts/fixtures/expected.txt`.

`CONTRACT_VERSION = 1` · `SCRIPT_VERSION = 1.0.0`

Both scripts must print `verify-citations 1.0.0 (contract v1) [bash|powershell]` for `--version`. A version mismatch between the two implementations is a blocking defect, not a warning.

---

## 1. Command line

```
verify-citations --transcript=PATH --docs=PATH[,PATH...] [options]

  --transcript=PATH      Meeting transcript to verify citations against. Required
                         unless --selftest or --version.
  --docs=PATH[,PATH...]  Files and/or directories to check. Directories are
                         scanned recursively for *.md. Required.
  --root=DIR             Base directory for resolving repo-relative paths.
                         Default: "."
  --only=LIST            Comma list from: citations, paths, links, stats.
                         Default: all four.
  --format=text|json     Default: text.
  --strict               Exit 3 when warnings are present but no failures.
  --allow-missing=GLOB[,GLOB...]
                         Paths permitted not to exist, in addition to those the
                         documents declare themselves (§3.4).
  --ignore=GLOB[,GLOB...]
                         Paths excluded from the existence check entirely.
                         Default: node_modules/**, dist/**, build/**,
                         coverage/**, .venv/**, .git/**
  --speaker-pattern=RE   Override the transcript turn pattern (§2.1).
  --selftest             Run against scripts/fixtures/ and diff own output
                         against fixtures/expected.txt.
  --version              Print the version banner and exit 0.
```

Unknown flags are a usage error (exit 2). Flags use `--name=value`; no space-separated form.

---

## 2. Check `citations`

### 2.1 Transcript index

Read the transcript once. A **turn** is a line matching:

```
^\[([0-9]{2}:[0-9]{2})\][ \t]+([^:]+):
```

Capture 1 is the timestamp, capture 2 trimmed is the speaker. Build:

- `TURNS` — set of `"HH:MM|Speaker"` pairs.
- `SPEAKERS_AT[HH:MM]` — speakers who spoke at that timestamp, in order of first appearance, deduplicated.

**If `TURNS` is empty, exit 2** with `no speaker turns indexed`. A transcript in an unexpected format must never produce a passing run — silence is the dangerous outcome here.

### 2.2 Document scan

Every occurrence in every document of:

```
\[([0-9]{2}:[0-9]{2})\]([ \t]+([A-Z][A-Za-z'-]*))?
```

| Condition | Result |
| --- | --- |
| Name present, `HH:MM\|Name` ∈ `TURNS` | pass |
| Name present, `HH:MM` ∈ `SPEAKERS_AT`, pair ∉ `TURNS` | **FAIL** `fabricated-attribution` — detail: `spoke at HH:MM: <speakers>` |
| Name present, `HH:MM` ∉ `SPEAKERS_AT` | **FAIL** `unknown-timestamp` — detail: `no turn at HH:MM` |
| No name follows | **WARN** `bare-timestamp` |

**Match on the pair, never on the timestamp alone.** One timestamp routinely holds several speakers; a document citing the wrong one of them is the exact failure this check exists to catch.

**Comparison is case-sensitive.** `bruno` must not satisfy `Bruno`. In PowerShell this requires `-cmatch` / `-ceq` — the default operators are case-insensitive and would silently pass.

---

## 3. Check `paths`

### 3.1 Where tokens may come from

Only text inside **inline code spans** or **fenced code blocks** is scanned. Prose is not. This single rule removes almost every false positive, because these documents consistently backtick real paths and leave path-shaped English (`read/write`, `pass/fail`, `and/or`) bare.

- A line whose first non-whitespace characters are ``` toggles fenced state; the fence line itself yields no tokens.
- Inside a fence, the whole line is one region.
- Outside a fence, the regions are the contents of inline code spans. The scanner **must guarantee forward progress** — each iteration consumes at least one backtick — and must stop cleanly on an unbalanced backtick. A scanner that can consume zero characters on an empty span `` `` `` will hang.

Split regions on whitespace. Trim from each end: `( ) [ ] { } " ' , ; :` and one trailing `.`.

### 3.2 What counts as a candidate path

All of the following must hold:

1. Contains `/`.
2. The final segment matches `\.[A-Za-z0-9]{1,8}$`, **or** the token ends with `/`.
3. Does not contain `://`.
4. Does not start with `/` — a leading slash means an HTTP route (`/api/v1/webhooks`), not a repo path.
5. Contains none of `< > { } * $ | \` — placeholders (`src/modules/<domain>/`), globs, shell variables, Windows separators.
6. Does not contain `/:` — a route parameter (`/webhooks/:id/deliveries`).
7. Is not matched by an `--ignore` glob.

Rule 2 alone already excludes MIME types (`application/json` has no extension and no trailing slash). The following stop-list is applied anyway, as documentation of intent: first segment ∈ {`application`, `text`, `image`, `audio`, `video`, `multipart`, `font`, `model`, `message`} with exactly two segments.

### 3.3 Existence

A candidate resolves if **either** `<root>/<token>` **or** `<directory of the citing document>/<token>` exists, as a file or a directory. Both are required: documents legitimately reference siblings relatively (`adrs/README.md` from inside `docs/`) and repo paths absolutely from the root (`src/app.ts`).

### 3.4 The new-file registry

Documents describe files a feature will create. Those must not be reported as missing, and must not be silently unchecked either.

**Pass 1** — before any failure is emitted, build `DECLARED_NEW` from the whole document set:

- Every candidate token on a line that also contains `(new)` (case-insensitive, literal parentheses) or `<!-- verify:new -->`, **provided the token does not already resolve** (§3.3). A path that exists needs no exemption; registering it would pollute the report and mask its later deletion. This matters because a marker frequently sits on a line naming both an existing file and a planned one — *"`src/server.ts` is the template for the new entry point `src/worker.ts` (new)"*.
- Every glob given to `--allow-missing`.

**Scope is the run, not the line and not the document.** A package declares `src/worker.ts (new)` once in its design document; every other document in the same run may then reference it freely. Requiring the marker on every line would make correct document sets fail.

**Prefix inheritance:** an entry ending in `/` covers everything beneath it. Declaring `src/modules/webhooks/` new also declares `src/modules/webhooks/webhook.worker.ts` new.

**Pass 2** — a candidate that resolves nowhere:

| Condition | Result |
| --- | --- |
| Covered by `DECLARED_NEW` | counted as `declared-new`, not reported |
| Not covered | **FAIL** `missing-path` — detail: `not found under root or <doc dir>` |

The registry's contents are printed in the summary, so a reader can see what the run agreed to treat as unwritten.

---

## 4. Check `links`

Markdown link targets are syntax rather than code, so this check reads raw lines rather than the code regions of §3.1. It must still **skip fenced code blocks**: a `](` sequence inside a fence is example text, not a link. Documentation that quotes a regex containing `](` — such as §2.2 of this very contract — otherwise reports its own regex as a broken link.

Extract with `\]\(([^)]+)\)`. Then, per target:

- Strip a trailing ` "title"`.
- Strip a trailing `#anchor`. A target that is *only* an anchor is skipped.
- Skip if it starts with `http://`, `https://`, `mailto:`, or contains `://`.
- **Skip placeholder targets** — any target containing `{`, `}`, `<`, `>` or `...`. These appear in document templates (`[ADR-NNN](adrs/ADR-NNN-....md)`) and are not intended to resolve. No real filename contains an ellipsis or angle brackets.
- Resolve relative to the **citing document's own directory**.

Not found → **FAIL** `broken-link`.

Anchor targets are not resolved against headings; that is out of scope for v1.

---

## 5. Check `stats`

A document that asserts a number about itself is making a claim no citation check can catch. Recounting those claims is this check's only job.

**Data row** — a table line beginning with `|` whose first cell matches `^[A-Z][A-Za-z0-9-]*$` after trimming. This excludes header rows (`| ID | Document |`) and separator rows (`| --- |`).

Recognized labels. These strings are owned jointly by this contract and `templates/tracker.md`; rewording one without the other silently disables the check.

| Line pattern | Recount |
| --- | --- |
| `\| Total rows \| N \|` | data rows in the document |
| `\| Rows with \`Source = TRANSCRIPT\` \| N (P%) \|` | data rows whose Source cell is `TRANSCRIPT`; P against total |
| `\| Rows with \`Source = CODE\` \| N` | data rows whose Source cell is `CODE` |
| `^\*\*Coverage:\*\* N rows` | data rows in the document |

| Condition | Result |
| --- | --- |
| Declared ≠ actual | **FAIL** `stat-mismatch` — detail: `declared N, actual M` |
| Declared percentage differs by > 0.1pp | **FAIL** `stat-mismatch` |
| Recognized label whose value cannot be recounted | **WARN** `unverifiable-stat` |
| Document contains no recognized label | check reports `SKIP` for that document |

An unverifiable self-claim is a warning, never a silent pass.

---

## 6. Output

### 6.1 Text format

```
verify-citations 1.0.0 (contract v1) [bash]
transcript: TRANSCRIPT.md  (5 speakers, 151 turns)
root:       .
docs:       11 file(s)
checks:     citations, paths, links, stats

FAIL  citations  docs/FDD.md:79            [09:36] Bruno     spoke at 09:36: Sofia, Larissa
FAIL  paths      docs/FDD.md:456           src/foo.ts        not found under root or docs/
WARN  citations  docs/RFC.md:5             [09:50]           bare timestamp, no speaker

check       checked  fail  warn
citations       627     1     6
paths            41     0     0
links            23     0     0
stats             4     0     0

new-file declarations: 2  (src/modules/webhooks/, src/worker.ts)
RESULT: FAIL  (2 failures, 6 warnings)
```

Finding line: `SEVERITY` (4, left) · 2 spaces · `check` (9, left) · 2 spaces · `doc:line` (24, left) · 2 spaces · `subject` (17, left) · 2 spaces · `detail`. Fields wider than their column are not truncated; the following separator collapses to one space.

**Determinism requirements** — these are what make the two implementations comparable:

- Findings sorted by check (citations, paths, links, stats) → document path → line number → subject.
- Every path printed **relative to `--root`, with forward slashes**. A Windows `\` must never appear in output.
- No colour, ever. LF line endings from both implementations — PowerShell must join on `"\n"` and write once, because `Write-Output` per line emits CRLF.
- Counts in the summary table right-aligned in fixed-width columns.
- When a document set is clean, the findings block is omitted entirely (no blank placeholder).

### 6.2 JSON format

One object, keys in this order, 2-space indent, LF, no colour:

```
{ version, contract, root, transcript: { path, speakers, turns },
  docs: [...], summary: { <check>: { checked, fail, warn } },
  declaredNew: [...], result, findings: [ { check, severity, doc, line,
  subject, detail, declared, actual } ] }
```

`declared` and `actual` appear only on `stat-mismatch` findings.

### 6.3 Exit codes

| Code | Meaning |
| --- | --- |
| 0 | No failures. Warnings permitted. |
| 1 | One or more FAIL findings. |
| 2 | Usage or environment error: unknown flag, missing required flag, unreadable transcript, **zero indexed turns**, `--docs` matching no files. |
| 3 | `--strict` given, warnings present, no failures. |

---

## 7. `--selftest`

Both implementations run all four checks over `scripts/fixtures/` with `--transcript=fixtures/transcript.md --root=<fixtures dir>`, then diff their own stdout against `fixtures/expected.txt` after normalising line endings. Output is `SELFTEST OK` plus the version banner, or a line-by-line diff and exit 1.

Two normalisations keep one oracle valid for both implementations and every machine:

- The `root:` banner line prints `root: <fixtures>` literally instead of an absolute path.
- `expected.txt` carries the literal token `[IMPL]` where the banner names the implementation. Each script substitutes its own name (`[bash]`, `[powershell]`) into the oracle before comparing. Without this the oracle could only ever match one of the two.

The fixtures seed one instance of every defect class and every tricky pass case:

| Fixture content | Proves |
| --- | --- |
| Two speakers sharing one timestamp, one cited correctly | pair matching, not timestamp matching |
| A citation naming a speaker who did not speak then | `fabricated-attribution` |
| A citation at a timestamp absent from the transcript | `unknown-timestamp` |
| A bare `[hh:mm]` | `bare-timestamp` warning |
| A lowercase speaker name | case sensitivity |
| An existing path, and a missing unmarked path | `missing-path` |
| A missing path declared `(new)` in a *different* fixture document | run-scoped registry |
| A missing path beneath a `(new)`-declared directory | prefix inheritance |
| `application/json` and `POST /admin/x/:id/y` | not extracted as paths |
| `src/modules/<domain>/` | placeholder exclusion |
| An empty inline code span `` `` `` | scanner forward progress |
| A relative link that resolves and one that does not | `broken-link` |
| An external URL | link skipping |
| A four-row tracker table declaring `Total rows | 7` | `stat-mismatch` |

---

## 8. Platform requirements

**Bash.** `set -euo pipefail`. Strip `\r` from every line read (`line=${line%$'\r'}`). No `grep -P` — Git Bash does not guarantee PCRE. Prefer one `while IFS= read -r` loop per file over per-line subprocesses; forks are expensive on Windows. Associative arrays require bash ≥ 4 — assert `${BASH_VERSINFO[0]} -ge 4` and exit 2 otherwise.

**PowerShell.** Target Windows PowerShell 5.1: no ternary, no `??`, no `-AsHashtable`. Use `[hashtable]` and `[System.Collections.Generic.HashSet[string]]`. Use `-cmatch`/`-ceq` wherever a speaker name is compared.

**Invocation.** Always `bash "<path>"`, never `./verify-citations.sh` — the execute bit does not survive a Windows checkout, and `${CLAUDE_PLUGIN_ROOT}` contains spaces on a normal install, so every call site quotes it.

---

## 9. What this contract cannot check

Stated here so no reader mistakes a passing run for a correct document.

An **alternative that nobody actually proposed**, written up as though it had been debated, passes every check in this contract: its citations are real, its paths exist, its links resolve. So does a requirement that inverts a decision, and so does content placed at the wrong altitude. Those are defended by `references/citation-rules.md`, `references/classification-rubric.md` and `references/altitude-contract.md` — by review rules, not by regex. `RESULT: PASS` means *no mechanical defect was found*, and nothing more.
