# Architectural Decision Records

This directory stores the project's ADRs (Architectural Decision Records).
Each relevant architectural decision is recorded here in an individual file,
named sequentially (for example `ADR-001-decision-title.md`).

All records below document decisions closed during the technical meeting on the
Order Status Notification Webhooks System, recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md).
Every claim is cited to a `[hh:mm] Speaker` timestamp or to a file in this repository.

## Index

| ADR | Decision | Status |
| --- | --- | --- |
| [ADR-001](ADR-001-outbox-pattern-in-mysql.md) | Outbox pattern in MySQL, written inside the status-change transaction | Accepted |
| [ADR-002](ADR-002-separate-worker-process-with-polling.md) | Separate worker process polling the outbox every 2 seconds | Accepted |
| [ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md) | 5 retries with 1m/5m/30m/2h/12h backoff, then a dedicated dead-letter table | Accepted |
| [ADR-004](ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md) | HMAC-SHA256 signature with a unique secret per endpoint and 24h rotation grace | Accepted |
| [ADR-005](ADR-005-at-least-once-delivery-with-event-id.md) | At-least-once delivery with `X-Event-Id` for customer-side deduplication | Accepted |
| [ADR-006](ADR-006-reuse-of-existing-project-patterns.md) | Maximum reuse of existing project patterns for the webhooks module | Accepted |
| [ADR-007](ADR-007-rendered-payload-snapshot-at-insert.md) | Rendered payload stored as a snapshot at insert time | Accepted |

## Decisions deliberately not recorded as ADRs

The meeting settled several technical points that the participants explicitly
declined to treat as architectural decisions. They are requirements or
implementation detail, and belong in the PRD and FDD rather than here:

- **HTTPS-only webhook URLs.** Sofia noted this is a Zod schema validation, not an
  architectural decision (`[09:23] Sofia`).
- **64KB payload ceiling, erroring rather than truncating.** Larissa recorded it as a
  non-functional requirement (`[09:24] Diego`, `[09:24] Larissa`).
- **10-second HTTP timeout on delivery attempts** (`[09:42] Diego`).
- **Delivery headers** `X-Event-Id`, `X-Signature`, `X-Timestamp`, `X-Webhook-Id`
  (`[09:44] Diego`, `[09:44] Sofia`) — contract detail, specified in the FDD.
