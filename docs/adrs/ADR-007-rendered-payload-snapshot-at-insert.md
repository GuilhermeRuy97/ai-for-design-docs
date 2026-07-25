# ADR-007 — Store the rendered payload as a snapshot at insert time

## Status

**Accepted** — decided in the technical meeting recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md), `[09:52] Larissa`, confirmed by `[09:52] Diego` and `[09:52] Bruno`.

- **Deciders:** Larissa (Tech Lead), Bruno (Mid-level Engineer, Orders), Diego (Senior Engineer, Platform)
- **Related:** [ADR-001](ADR-001-outbox-pattern-in-mysql.md), [ADR-004](ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md), [ADR-005](ADR-005-at-least-once-delivery-with-event-id.md)

## Context

The outbox row created by [ADR-001](ADR-001-outbox-pattern-in-mysql.md) has to carry enough information for the worker to build the HTTP request later. Bruno raised the question at the end of the meeting: does the outbox event store the already-rendered payload, or only the `order_id`, with the payload rendered at send time (`[09:51] Bruno`)?

The gap between the two moments is not negligible. Under the retry policy in [ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md), a final delivery attempt can happen almost 15 hours after the status change, and an order can be modified in between.

## Decision

**The outbox stores the fully rendered payload, snapshotted at insert time** (`[09:52] Larissa`).

The event body is JSON containing `event_id`, an `event_type` such as `"order.status_changed"`, an ISO 8601 timestamp, `order_id`, `order_number`, `from_status`, `to_status`, `customer_id`, and basic order fields such as `total_cents` (`[09:43] Diego`).

Order **items are deliberately excluded** to keep the payload lean. A customer who needs line-item detail calls `GET /orders/:id` afterwards (`[09:43] Diego`, `[09:44] Bruno`).

The rationale for snapshotting is that the event must reflect the state of the order **at the moment the status changed**. Rendering at send time would mean a later modification to the order silently rewrites the content of a historical event, which Larissa characterised as producing weird cases (`[09:52] Larissa`).

## Alternatives Considered

### 1. Store only `order_id` and render the payload at send time

Rejected. It is the more storage-efficient option and it keeps the payload format in exactly one place, so a change to the format would apply uniformly. It was rejected because the event would then describe the order as it is *now* rather than as it was when the transition occurred; an order modified between the status change and a retried delivery would produce an event whose contents contradict its own `from_status`/`to_status` (`[09:51] Bruno` raising it, `[09:52] Larissa` deciding against).

**Trade-off that killed it:** less duplicated storage and a single rendering path, paid for with events that are not faithful historical records.

### 2. Send full order detail including items

Rejected as part of the same payload design. Diego set the format deliberately lean and pointed customers at `GET /orders/:id` for detail (`[09:43] Diego`); Bruno agreed that this keeps the payload small (`[09:44] Bruno`). It also interacts with the 64KB payload ceiling agreed at `[09:24] Diego` and `[09:24] Larissa`.

**Trade-off that killed it:** fewer follow-up API calls for the customer, paid for with substantially larger payloads and a real risk of approaching the size limit on large orders.

## Consequences

### Positive

- Each event is an immutable historical record and remains accurate no matter what happens to the order afterwards (`[09:52] Larissa`).
- Retries and manual DLQ replays ([ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md)) resend byte-identical content, which is what makes a stable `X-Event-Id` meaningful for deduplication under [ADR-005](ADR-005-at-least-once-delivery-with-event-id.md).
- The HMAC signature of [ADR-004](ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md) is computed over a body that will not change between attempts.
- The worker does no order lookups or joins at send time; it reads a row and sends it, which keeps the polling loop cheap.
- The stored payload is directly usable as evidence in the dead-letter table and in the delivery history exposed by `GET /webhooks/:id/deliveries` (`[09:34] Marcos`).

### Negative

- Order data is duplicated into every outbox row, increasing table size — which compounds the unbounded-growth problem noted in [ADR-001](ADR-001-outbox-pattern-in-mysql.md), given that archival of delivered rows was placed out of scope (`[09:08] Diego`).
- The payload format is frozen per row at insert. A change to the event format applies only to events created afterwards, so during a rollout the worker may be sending a mix of old and new shapes.
- A bug in payload rendering is baked into stored rows and cannot be fixed by redeploying the worker; affected events would have to be rewritten or reissued.
- Order data is persisted in a second place, which widens the surface over which customer data is stored and must be considered when handling deletion or correction requests.

### Explicit trade-off

We accept **duplicated storage and a payload format frozen at write time** in exchange for **events that are faithful, immutable records of the moment the status changed, and byte-stable across retries**.
