# Citation Rules

What may be written down, and what has to be labelled. Read by all four agents.

The rule that governs everything here: **every statement in the package traces
to a transcript citation or a real file path.** A claim with no identifiable
source is not a weaker claim to be softened - it is a fabrication to be removed.

---

## 1. Citation format

`[hh:mm] Name` - the timestamp and the speaker, exactly as the transcript writes
them.

- Match the **pair**, not the timestamp. One timestamp usually holds several
  speakers, and citing the wrong one of them is a fabricated attribution that
  reads perfectly.
- Case matters. `[09:36] bruno` is not `[09:36] Bruno`.
- Multiple speakers supporting one claim get multiple citations:
  `` `[09:17] Diego`, `[09:17] Larissa` ``.
- Never cite a timestamp that does not exist, and never round one to a
  neighbouring minute.

Verify with `scripts/verify-citations.*` rather than by re-reading. A model
re-reading its own document confirms it; a regex that checks each pair against
the transcript does not.

---

## 2. `DERIVED`

Documents legitimately need content nobody said out loud. A decided 64KB payload
ceiling implies an error for exceeding it, whether or not anyone named the error
code.

**Mark it `DERIVED` in the source column.** Do not invent a citation for it, and
do not omit content the design requires in order to keep the citation rate
tidy.

| Situation | What to write |
| --- | --- |
| Someone said it | `` `[hh:mm] Name` `` |
| It exists in code | `` `src/path/file.ts` `` |
| The decision requires it, nobody stated it | `DERIVED` |
| Nothing supports it | delete it |

A row marked `DERIVED` is honest and reviewable. A row with a plausible invented
citation is neither, and it will pass every mechanical check.

---

## 3. Alternatives

An "Alternatives Considered" section is where inference most often gets
laundered into fact.

- Prefer an alternative that was **actually raised**. Before accepting one you
  reasoned into existence, re-read the surrounding turns - a real one is often
  there and was missed.
- An inferred alternative is labelled exactly *plausible, not debated*, and
  **never appears first**. Order signals provenance; a reader skimming assumes
  the first entry is the one that was really on the table.
- Record the *stated reason* for a rejection, not a reconstructed one.

No script can catch a violation here. An undiscussed alternative written up as
though it had been debated has real citations, real paths and resolving links.
This rule is the only defence.

---

## 4. Owners and dates

For action items:

- **An owner is recorded only when a person accepted the work in their own
  words**, or the facilitator assigned it and nobody objected. Cite the accepting
  line as `owner-evidence`.
- `owner: unassigned` is a correct answer. An unassigned action is a real finding
  about the meeting; guessing a plausible owner destroys that finding.
- **Dates only if stated.** Relative commitments stay relative - "two business
  days before deploy" is the fact; converting it to a calendar date invents
  information.
- Never derive an owner from topic affinity. The security engineer discussing
  signatures is not thereby the owner of implementing them.

---

## 5. Paths

- Verify a path exists before writing it. Never reference a file that is not in
  the repository.
- A file the feature will create is marked `(new)` on the line that introduces
  it. Declare it once anywhere in the package; the registry in
  `scripts/verify-citations.*` is run-scoped, and declaring a directory covers
  everything beneath it.
- Cite file paths, not code snippets. Snippets rot; paths survive refactors long
  enough to be useful.

---

## 6. Numbers a document asserts about itself

A coverage summary claiming "223 rows, 81.6% from transcript" is a claim like any
other, and the least likely to be checked - it is written in the register of a
measurement while usually being an estimate.

**Count it from the finished file.** The `stats` check recounts the labels in
`templates/tracker.md` and fails on any mismatch. This is a distinct failure from
a fabricated citation: not an invented source, but a document making an
unverified claim about itself.
