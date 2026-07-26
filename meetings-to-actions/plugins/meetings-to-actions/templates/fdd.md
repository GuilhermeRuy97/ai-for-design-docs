# FDD - {Feature name}

| | |
| --- | --- |
| **Status** | {Draft / Ready for implementation} |
| **Related** | {PRD, RFC, ADRs} |
| **Source** | {transcript path} + the existing codebase |

## 1. Technical context and motivation

{2-3 paragraphs. What exists now, what is missing, and the seam the feature
attaches to. Name the real file that seam lives in.}

## 2. Technical goals

{Bulleted, each one testable. "Deliver within 10 seconds of the status change"
is a goal; "be reliable" is not.}

## 3. Scope and exclusions

### In scope

- {...}

### Explicitly excluded

- {Item} - {discarded or deferred in the meeting, cited. Say which: a discarded
  idea and a deferred one are different facts.}

## 4. Data model

{Tables/collections with columns, types, indexes, and the reason each index
exists. Match the conventions of the existing schema - naming, id types, money
representation - and say which file establishes those conventions.}

## 5. Detailed flows

### 5.1 {Creation / ingest flow}

{Numbered steps. Where the transaction boundary is. What happens on failure at
each step. A sequence diagram if it earns its space.}

### 5.2 {Processing flow}

### 5.3 {Retry and backoff}

{The actual schedule, the state that has to be persisted for it to work, and how
a crash mid-attempt resolves.}

### 5.4 {Dead-letter and replay}

## 6. Public contracts

> At least 4 endpoints, each with request payload, response payload, status
> codes, and semantics. Include the outbound contract if the feature makes calls.

### 6.1 `{METHOD} {/path}` - {purpose}

**Request**

```http
{METHOD} {/path}
Authorization: Bearer <token>
Content-Type: application/json
```

```json
{ }
```

**Response `{2xx}`**

```json
{ }
```

**Errors:** {`CODE_ONE` (4xx), `CODE_TWO` (4xx)}

**Semantics:** {idempotency, side effects, who may call it}

## 7. Error matrix

| Code | HTTP | Meaning | Raised when | Source |
| --- | --- | --- | --- | --- |
| `{PREFIX}_{NAME}` | {4xx} | {one line} | {condition} | {`[hh:mm] Name`  or  DERIVED} |

{Codes follow the existing project's error-code convention - name the file that
defines it. Mark rows the meeting did not name verbatim as `DERIVED` rather than
inventing a citation or omitting a code the design requires.}

## 8. Resilience strategies

{Timeouts, retry, backoff, circuit-breaking, fallback. Each with its number and
where the number came from.}

## 9. Observability

### Metrics

| Metric | Type | Labels | Why |
| --- | --- | --- | --- |

### Logs

{Which events, at which level, with which fields. What must be redacted, and
which existing redaction list to extend.}

### Tracing

{Span boundaries, and how context crosses the async hop - this is the part that
is usually missing.}

## 10. Integration with the existing system

> Mandatory. Every row names a real file in the repository and states exactly
> what changes. "No change required" is a valid and useful row when a component
> already handles the new case - say so, and say why.

| # | File | Change |
| --- | --- | --- |
| 1 | **`{src/path/file.ts}`** | {the precise change, cited} |

### New files

```
{tree of files the feature adds, each marked (new)}
```

<!-- The literal marker (new) is what tells scripts/verify-citations.* that a
     path is expected not to exist yet. Declare each planned path on a line
     bearing that marker once, anywhere in the package; the registry is
     run-scoped, and a declared directory covers everything beneath it. -->

## 11. Dependencies and compatibility

{New runtime dependencies (ideally none - say so explicitly), version floors,
backward compatibility, migration ordering.}

## 12. Technical acceptance criteria

{Checklist a reviewer can walk. Each item observable.}

## 13. Risks and mitigation

| Risk | Probability | Impact | Mitigation |
| --- | --- | --- | --- |

---

<!-- The FDD is the deep document; it is allowed to be long. What it may not do
     is restate the RFC's rationale. Rationale lives in the ADRs, the proposal in
     the RFC, and the buildable detail here.
     See references/altitude-contract.md. -->
