# Traceability Tracker - {FEATURE NAME}

Every item recorded in the package, mapped to the statement or file that established it.

**How to read it.** `Source = TRANSCRIPT` rows cite the timestamp and speaker of the statement that established the item. `Source = CODE` rows cite the file that establishes it. An item with no fillable Location has no identifiable origin and does not belong in the documentation.

<!-- The four labels below are read by scripts/verify-citations.* to recount the
     numbers this document asserts about itself. They are owned jointly by this
     template and references/verification-contract.md. Rewording one without the
     other silently disables the stats check. -->

**Coverage:** {N} rows.

---

## {DOCUMENT NAME}

| ID | Document | Type | Content (summary) | Source | Location |
| --- | --- | --- | --- | --- | --- |
| {PRD-FR-01} | {docs/PRD.md} | {Functional Requirement} | {one line} | {TRANSCRIPT} | {`[hh:mm] Name`} |
| {PRD-NFR-01} | {docs/PRD.md} | {Non-Functional Requirement} | {one line} | {TRANSCRIPT} | {`[hh:mm] Name`} |
| {FDD-INT-01} | {docs/FDD.md} | {Integration} | {one line} | {CODE} | {`src/path/file.ts`} |

<!-- Repeat one section per document. Row IDs must contain a hyphen: the stats
     recount identifies data rows by a first cell matching
     ^[A-Z][A-Za-z0-9]*-[A-Za-z0-9-]*$, which is what separates them from header
     rows like "| ID |" and metric rows like "| Total rows |". -->

---

## Coverage summary

| Metric | Value | Target |
| --- | --- | --- |
| Total rows | {N} | - |
| Rows with `Source = TRANSCRIPT` | {N} ({P}%) | >= 70% |
| Rows with `Source = CODE` | {N} | >= 5 |
| Rows marked `DERIVED` | {N} | - |

Per document: {DOC 1} {N} rows ({N} transcript / {N} code) - {DOC 2} {N} ({N} / {N}).

**Every number in this section is counted from the finished file, never estimated.**
A tracker that asserts its own statistics in the confident register of a
measurement, without having counted, is making exactly the kind of unverifiable
claim it exists to prevent. Run `/meeting-verify` after writing it: the `stats`
check recounts these four labels and fails on any mismatch.

---

## Items with no identifiable source

| Item | Document | Why it has no source | Action |
| --- | --- | --- | --- |
| {claim} | {doc} | {not stated in the meeting; not present in code} | {removed / relabelled DERIVED} |

Leave this section in place even when empty, with the word `None.` - its absence
reads as though the question was never asked.
