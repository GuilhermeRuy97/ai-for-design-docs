# meetings-to-actions - Usage

## Objective

Turn a meeting transcript into verified, traceable technical documentation: a classified ledger of what was decided, an action ledger with evidenced owners, a design-docs package at separated altitudes, a traceability tracker, and a mechanical verification pass over all of it.

## Installation

### Prerequisites

- Claude Code with plugin support.
- `bash` 4+ for the verification script. Git Bash on Windows is fine. A PowerShell 5.1 twin ships for environments without bash.

### Register the marketplace

This repository *is* the marketplace. Point Claude Code at the folder that contains `.claude-plugin/marketplace.json` - the repository root, **not** `plugins/meetings-to-actions`:

```
/plugin marketplace add /path/to/meetings-to-actions
```

Or declare it in `~/.claude/settings.json`:

```json
{
  "extraKnownMarketplaces": {
    "ruy-claude-marketplace": {
      "source": { "source": "directory", "path": "C:\\path\\to\\meetings-to-actions" }
    }
  }
}
```

### Install and enable

```
/plugin install meetings-to-actions@ruy-claude-marketplace
```

Enabling writes into the project's `.claude/settings.local.json`. The key is `<plugin>@<marketplace>`:

```json
{ "enabledPlugins": { "meetings-to-actions@ruy-claude-marketplace": true } }
```

Start a new session; the five `/meeting-*` commands and four agents load on startup.

---

## Available commands

### `/meeting-map`

**Description**: Read a transcript end to end and classify every substantive point.

**Prerequisites**: a transcript in `[hh:mm] Name:` form (or a `--speaker-pattern` for other formats).

**Syntax**: `/meeting-map [transcript-path] [--out-dir=...] [--code-dir=...] [--speaker-pattern=...]`

| Parameter | Default | Purpose |
| --- | --- | --- |
| `--transcript=<path>` (or bare arg) | `TRANSCRIPT.md` | transcript to read |
| `--out-dir=<path>` | `docs/meeting` | where the ledger goes |
| `--code-dir=<path>` | `.` | codebase for resolving named integration points |
| `--speaker-pattern=<regex>` | `[hh:mm] Name:` | override for other transcript formats |

**Output**: `{out-dir}/LEDGER.md` - four buckets, a reversals table, constraints, verified code hooks, conventions, coverage counts.

---

### `/meeting-actions`

**Description**: Derive action items, ADR candidates and open questions from the ledger.

**Prerequisites**: `/meeting-map`.

**Syntax**: `/meeting-actions [--ledger=...] [--out-dir=...] [--transcript=...]`

**Output**: `{out-dir}/ACTIONS.md` - actions with `owner-evidence` citations or an honest `unassigned`, ADR candidates, open questions, deferred items tracked separately, discarded items recorded as non-actions.

---

### `/meeting-docs`

**Description**: Write the ADRs, RFC, FDD and PRD, each at its own altitude.

**Prerequisites**: `/meeting-map`. `/meeting-actions` recommended - its ADR candidates set the ADR count.

**Syntax**: `/meeting-docs [adr|rfc|fdd|prd|all] [--out-dir=...] [--adr-dir=...] [--ledger=...] [--code-dir=...]`

**Runs in two waves.** Wave 1 fans out one agent per ADR. A gate waits for every ADR file to exist. Wave 2 then writes the RFC, FDD and PRD in parallel, linking to the ADRs. Without the gate, wave 2 emits links to files that do not exist yet and the next verification reports broken links the pipeline caused itself.

**Output**: `{adr-dir}/ADR-NNN-*.md`, `{out-dir}/{RFC,FDD,PRD}.md`

---

### `/meeting-trace`

**Description**: Build the traceability tracker.

**Prerequisites**: the documents exist; the ledger supplies claim IDs.

**Syntax**: `/meeting-trace [--docs=...] [--output=...] [--ledger=...] [--transcript=...]`

**Output**: `{output}` - the item-to-origin table, a coverage summary counted from the written file, and a list of items with no identifiable source.

---

### `/meeting-verify`

**Description**: Mechanically verify citations, paths, links and self-reported counts. Reports; does not fix.

**Syntax**: `/meeting-verify [--docs=...] [--transcript=...] [--root=...] [--only=...] [--strict]`

**Output**: the verification report, verbatim, ending `No fixes applied.`

---

## Workflow

```
/meeting-map        Phase 1  transcript  -> LEDGER.md
/meeting-actions    Phase 2  ledger      -> ACTIONS.md
/meeting-docs all   Phase 3  ledger      -> ADRs, then RFC + FDD + PRD
/meeting-trace      Phase 4  documents   -> TRACKER.md
/meeting-verify     Phase 5  everything  -> pass/fail report
```

Review the ledger before running Phase 3. A misclassification there propagates into every document, and the two-phase split exists so the buckets get inspected while correcting them is still cheap.

---

## Running the verification script directly

The script is independent of Claude Code and can run in CI.

```bash
bash plugins/meetings-to-actions/scripts/verify-citations.sh \
  --transcript=TRANSCRIPT.md --docs=docs --root=.
```

```powershell
powershell -NoProfile -File plugins\meetings-to-actions\scripts\verify-citations.ps1 `
  --transcript=TRANSCRIPT.md --docs=docs --root=.
```

| Flag | Default | Purpose |
| --- | --- | --- |
| `--transcript=PATH` | required | transcript to index |
| `--docs=PATH[,PATH]` | required | files and/or directories (recursed for `*.md`) |
| `--root=DIR` | `.` | base for repo-relative paths |
| `--only=LIST` | all | `citations,paths,links,stats` |
| `--format=text\|json` | `text` | JSON is the parity vehicle |
| `--strict` | off | exit 3 on warnings alone |
| `--allow-missing=GLOB` | none | extra paths permitted not to exist |
| `--ignore=GLOB` | `node_modules/**,dist/**,build/**,coverage/**,.venv/**,.git/**` | excluded from the existence check |
| `--speaker-pattern=RE` | `[hh:mm] Name:` | non-standard transcripts |
| `--selftest` | - | run against fixtures and diff the oracle |
| `--version` | - | print the version banner |

Exit codes: `0` clean - `1` failures - `2` setup error - `3` `--strict` with warnings only.

### The parity ritual

Two implementations of one contract will drift. Check them:

```bash
bash   .../verify-citations.sh  --selftest     # expect SELFTEST OK
powershell -NoProfile -File .../verify-citations.ps1 --selftest

bash   .../verify-citations.sh  --transcript=T --docs=docs --root=. --format=json > a.json
powershell -NoProfile -File .../verify-citations.ps1 --transcript=T --docs=docs --root=. --format=json > b.json
diff a.json b.json                            # expect no output
```

JSON is used for the diff because the text banner deliberately names the implementation (`[bash]` / `[powershell]`); the JSON carries no such field and should be byte-identical. Any diff is a drift bug - fix `references/verification-contract.md` first, then both scripts.

---

## Important notes

- **`${CLAUDE_PLUGIN_ROOT}` is read-only.** Installed from a marketplace it lives in a versioned cache. All agent output goes to the project's `--out-dir`.
- **Quote the plugin root** at every call site. On a normal install the path contains spaces.
- **`.ps1` must stay pure ASCII.** PowerShell 5.1 reads a BOM-less `.ps1` as ANSI, so a UTF-8 em-dash arrives as three cp1252 characters, the last of which is a smart closing quote that terminates the enclosing string and produces a cascade of parse errors far from the real line.
- **`.sh` must keep LF endings.** `.gitattributes` enforces this; a CRLF shebang fails with `bad interpreter: /usr/bin/env bash^M`.
- **The tracker's four metric labels are a shared contract** between `templates/tracker.md` and `references/verification-contract.md`. Reword one without the other and the `stats` check silently stops working.

---

## Troubleshooting

| Issue | Cause | Solution |
| --- | --- | --- |
| Commands do not appear | Marketplace added at the wrong level | Add the folder containing `.claude-plugin/marketplace.json`, not `plugins/meetings-to-actions` |
| Commands still missing | Enable-key mismatch | Key is `meetings-to-actions@ruy-claude-marketplace`; the marketplace `name` field must match exactly |
| `bad interpreter: ...bash^M` | `.sh` checked out with CRLF | Confirm `.gitattributes` is present; re-checkout the file |
| Dozens of `.ps1` parse errors on unrelated lines | A non-ASCII character somewhere in the file | Strip it; the reported line is not the real one |
| `exit 2: no speaker turns indexed` | Transcript is not `[hh:mm] Name:` | Pass `--speaker-pattern`. This is deliberately not a pass |
| Every path reported missing | Wrong `--root` | Point `--root` at the repository root |
| Broken ADR links after `/meeting-docs` | Wave 2 ran before wave 1 finished | Re-run; the Step 3 gate was skipped |
| `stats: SKIP` on most documents | Only the tracker asserts counts about itself | Expected, not a problem |
| Verification passes but a document is wrong | The blind spots | See the README - an undebated alternative passes every check |
| Agent name collision with another plugin | `subagent_type` resolves by bare name | Rename the agent in `agents/` and its command references |

# Note

Plugin registration is interactive, so we need to run the commands in the terminal.
! /plugin marketplace add C:\GitHub\GuilhermeRuy97\ai-for-design-docs\meetings-to-actions
! /plugin install meetings-to-actions@ruy-claude-marketplace