# ADR-005 — At-least-once delivery with `X-Event-Id` for customer-side deduplication

## Status

**Accepted** — decided in the technical meeting recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md), `[09:26] Larissa`.

- **Deciders:** Diego (Senior Engineer, Platform), Larissa (Tech Lead), Bruno (Mid-level Engineer, Orders), Sofia (Security), Marcos (PM)
- **Related:** [ADR-001](ADR-001-outbox-pattern-in-mysql.md), [ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md), [ADR-004](ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md)

## Context

The combination of an outbox ([ADR-001](ADR-001-outbox-pattern-in-mysql.md)) and a retrying worker ([ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md)) makes duplicate deliveries unavoidable in practice. A delivery can succeed on the customer's side while the acknowledgement is lost, the worker can crash between sending and marking the row as delivered, and a dead-lettered event can be manually replayed. In all three cases the customer receives an event they have already seen.

The team therefore had to state the delivery guarantee explicitly and give customers a mechanism to cope with it (`[09:24] Diego`, `[09:25] Bruno`).

## Decision

We guarantee **at-least-once delivery**, and we make duplicates detectable.

Every event gets a **UUID generated at the moment it enters the outbox**, unique per event, and that identifier is sent on every delivery attempt in the **`X-Event-Id`** header (`[09:25] Diego`). Retries of the same event carry the same `X-Event-Id`.

Customers are expected to **deduplicate by `X-Event-Id` on their side**. The contract we publish is: you may receive the same event more than once, and you must be prepared for it (`[09:24] Diego`, `[09:26] Larissa`).

Alongside `X-Event-Id`, each delivery carries `X-Signature` (see [ADR-004](ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md)), `X-Timestamp` with the send time so customers can detect replays if they choose, `X-Webhook-Id` with the id of the webhook registration so a customer with several registrations can tell which one a delivery belongs to, and `Content-Type: application/json` (`[09:44] Diego`, `[09:44] Sofia`, `[09:45] Diego`).

The UUID choice follows the project convention: identifiers throughout `prisma/schema.prisma` are UUIDs stored as `@db.Char(36)`, and Larissa confirmed the outbox should not deviate (`[09:51] Diego` asking, `[09:51] Larissa` answering).

Marcos accepted responsibility for documenting the duplicate-delivery contract prominently in the customer-facing developer portal (`[09:26] Marcos`).

## Alternatives Considered

### 1. Exactly-once delivery

Rejected. Sofia observed that at-least-once places the burden on the customer (`[09:25] Sofia`). Diego acknowledged that, and rejected exactly-once anyway: guaranteeing it requires coordination on both sides of the integration and becomes substantially more complex, while at-least-once with an event identifier resolves 99% of real cases. He cited Stripe and GitHub as precedents for the same choice (`[09:25] Diego`).

**Trade-off that killed it:** a cleaner contract for the customer, paid for with a distributed coordination protocol that both parties must implement correctly.

### 2. At-least-once with no event identifier

Not seriously entertained, and worth recording as the implicit floor. Without a stable identifier that survives retries, customers have no way to tell a duplicate from a genuine repeated state change, which would make the at-least-once contract unusable in practice. The identifier is what makes the guarantee acceptable (`[09:25] Bruno` asking exactly this, `[09:25] Diego` answering).

**Trade-off that killed it:** nothing to gain — it removes the mechanism that makes the chosen guarantee workable.

## Consequences

### Positive

- No distributed coordination is required; the worker can be simple and the failure modes are easy to reason about (`[09:25] Diego`).
- The behaviour matches what integrators already expect from major webhook providers, so customers are likely to have existing patterns for it (`[09:25] Diego`).
- A stable `X-Event-Id` makes duplicates cheaply detectable with a single lookup on the customer's side.
- The same identifier is a natural correlation key for our own logs and for the delivery history exposed at `GET /webhooks/:id/deliveries` (`[09:34] Marcos`).
- Manual DLQ replay ([ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md)) becomes a safe operation: a replayed event carries its original identifier, so a customer who already processed it can discard it.

### Negative

- **Deduplication responsibility is shifted onto the customer**, which Sofia flagged explicitly (`[09:25] Sofia`). A customer who ignores `X-Event-Id` will process duplicates as if they were distinct events.
- It creates a documentation obligation rather than a technical one: the guarantee only works if customers understand it, which is why it must be prominent in the developer portal (`[09:26] Marcos`).
- Support burden shifts too — duplicate deliveries will generate customer questions that are answered by pointing at the contract rather than by a fix on our side.
- Because ordering is only guaranteed per `order_id` under a single worker (see [ADR-002](ADR-002-separate-worker-process-with-polling.md)), customers need to handle both duplication and, in future multi-worker scenarios, reordering.

### Explicit trade-off

We accept **pushing deduplication onto customers and the documentation burden that comes with it** in exchange for **a dramatically simpler delivery pipeline with no cross-party coordination**.
