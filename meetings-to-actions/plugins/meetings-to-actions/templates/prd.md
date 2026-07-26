# PRD - {Feature name}

| | |
| --- | --- |
| **Status** | {Draft / Approved} |
| **Author** | {name} |
| **Related** | {RFC, FDD, ADRs, Tracker} |
| **Source** | {transcript path} |

## 1. Feature summary and context

{2-3 paragraphs, product register. What this is, for whom, and why now.}

## 2. Problem and motivation

{The problem in the stakeholders' own terms. Quote the meeting where it helps -
a named customer threatening to leave is a stronger motivation than a paraphrase
of it. Cite everything.}

## 3. Target audience and use scenarios

{Who consumes this. Two or three concrete scenarios, each traceable to something
someone actually said.}

## 4. Goals and success metrics

| # | Goal | Metric | Target |
| --- | --- | --- | --- |
| G-1 | {goal} | {how it is measured} | {**quantified target**, cited} |

{At least one goal must carry a real number that came from the meeting.

Where no target was agreed, say so in the row and explain why below the table.
An honestly unquantified goal is better than an invented number - and saying
which are unquantified, and that inventing one would misrepresent the meeting,
is itself the signal that the rest are real.}

## 5. Scope

### In scope

- {...}

### Out of scope

> At least 2 items that were explicitly discarded or deferred. Label which,
> and cite it. These are different facts with different futures:
> **discarded** was rejected on its merits; **deferred** was postponed.

| Item | Discarded or deferred | Why | Source |
| --- | --- | --- | --- |
| {item} | {Discarded / Deferred} | {the stated reason} | {`[hh:mm] Name`} |

## 6. Functional requirements

| # | Requirement | Priority | Source |
| --- | --- | --- | --- |
| FR-01 | {what the system does, from the user's side} | {Must/Should} | {`[hh:mm] Name`} |

{Aim for 8+ where the meeting supports them. A requirement with no citation is
not a requirement - it is an assumption, and it goes in Open questions or out.}

## 7. Non-functional requirements

| # | Requirement | Value | Source |
| --- | --- | --- | --- |
| NFR-01 | {latency / security / throughput} | {the number or rule} | {`[hh:mm] Name`} |

## 8. Main decisions and trade-offs

{One line per closed decision, at product altitude, each naming the cost that
was accepted and linking its ADR. The reasoning lives in the ADR; this is the
index.}

## 9. Dependencies

{Teams, systems, sign-offs. Include the human dependencies - a required security
review is a dependency.}

## 10. Risks and mitigation

| # | Risk | Probability | Impact | Mitigation |
| --- | --- | --- | --- | --- |
| R-1 | {risk} | {Low/Medium/High} | {consequence} | {mitigation, cited} |

{At least 2 with all three of probability, impact and mitigation. A risk the
team knowingly accepted is worth recording as accepted, with the reason.}

## 11. Acceptance criteria

{Checklist. Observable from outside the system.}

## 12. Testing and validation strategy

{How each requirement class gets verified, and against what. Match the project's
existing test conventions - name the file or config that establishes them.}

---

<!-- Write the PRD last. With the ADRs, RFC and FDD in hand it is largely a
     consolidation, and writing it first is what produces a generic PRD that the
     rest of the package then has to work around.

     The PRD owns why and what. It must not contain endpoint shapes, schemas or
     retry schedules. See references/altitude-contract.md. -->
