# ADR-001 — Outbox pattern in MySQL for order status events

## Status

**Accepted** — decided in the technical meeting recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md), `[09:08] Larissa`.

- **Deciders:** Larissa (Tech Lead), Diego (Senior Engineer, Platform), Bruno (Mid-level Engineer, Orders), Marcos (PM), Sofia (Security)
- **Related:** [ADR-002](ADR-002-separate-worker-process-with-polling.md), [ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md), [ADR-006](ADR-006-reuse-of-existing-project-patterns.md), [ADR-007](ADR-007-rendered-payload-snapshot-at-insert.md)

## Context

Three B2B customers (Atlas Commercial, MaxDistribution, Nova Cargo) formally requested to be notified when the status of their orders changes. Today they poll `GET /orders` periodically, which makes the integration slow and expensive on their side, and one of them raised the possibility of migrating to a competitor if this is not delivered by the end of the quarter (`[09:00] Marcos`).

The Order Management System has no eventing, queue, or outbound HTTP mechanism of any kind. Order status changes are applied by `OrderService.changeStatus()` in `src/modules/orders/order.service.ts`, inside a single `prisma.$transaction` that validates the transition against the state machine in `src/modules/orders/order.status.ts`, adjusts `products.stock_quantity`, updates the `orders` row, and appends an `order_status_history` record.

The question put to the meeting was whether the notification should be fired synchronously from that transaction or routed through some form of asynchronous mechanism (`[09:03] Larissa`).

The binding requirement is a perceived delivery delay under 10 seconds; the customers do not need true real time (`[09:02] Marcos`).

## Decision

We adopt the **transactional outbox pattern on the existing MySQL database**.

When an order status changes, a row describing the event is inserted into a `webhook_outbox` table **inside the same SQL transaction** that updates `orders` and `order_status_history` (`[09:06] Diego`). A separate worker reads that table and performs the HTTP calls (see [ADR-002](ADR-002-separate-worker-process-with-polling.md)).

This makes event recording atomic with the state change: if the transaction commits, the event exists; if it rolls back, the event disappears with it. There is no window in which an order status changes without a corresponding event being recorded (`[09:06] Diego`, `[09:40] Bruno`).

The insert is performed by a function that receives the active transaction client, proposed as `publishWebhookEvent(tx, order, fromStatus, toStatus)`, so `OrderService` does not need a repository injected into it (`[09:41] Bruno`, `[09:41] Diego`).

The outbox table carries a `status` field (`pending`, `processing`, `failed`, `delivered`) and is indexed on that field and on `created_at`, so the worker reads only pending rows in small batches (`[09:08] Diego`). Row identifiers are UUIDs, following the existing convention in `prisma/schema.prisma` where every model uses `@db.Char(36)` UUID primary keys (`[09:51] Larissa`).

Events are only inserted for statuses that at least one registered webhook of that customer subscribes to; filtering happens at insert time, not at send time, to avoid writing rows nobody will consume (`[09:34] Bruno`, `[09:34] Diego`).

## Alternatives Considered

### 1. Fire the HTTP call synchronously inside `changeStatus`

Rejected. The status-change transaction is already heavy — it updates the order, inserts history, and decrements stock for every product in the order. Adding an outbound HTTP call inside it means any slow customer endpoint stalls status changes for unrelated orders (`[09:04] Bruno`). It also has no sane failure semantics: if the customer is down, the only options are to roll back a legitimate business state change or to silently lose the event (`[09:04] Bruno`). Diego reinforced the rejection on joining the call (`[09:06] Diego`).

**Trade-off that killed it:** it would couple the availability of our order lifecycle to the availability of third-party endpoints.

### 2. A dedicated message broker (Redis Streams or similar)

Rejected. It is the more conventional answer, but it requires standing up and operating new infrastructure. For a small team, running a Redis Cluster for this single use case is overengineering, and the outbox on the MySQL instance we already operate solves the same problem (`[09:07] Larissa`, `[09:07] Diego`).

**Trade-off that killed it:** better throughput and native queue semantics, paid for with an additional piece of production infrastructure to deploy, monitor, and secure.

## Consequences

### Positive

- Event recording is atomic with the state change. The "status changed but no event was emitted" failure mode is structurally impossible (`[09:06] Diego`).
- No new infrastructure. The feature ships on the MySQL instance and Prisma client already in production.
- The outbox table doubles as an audit trail of everything the platform attempted to emit.
- Indexed `status` + `created_at` access keeps the worker's read cheap regardless of how many delivered rows accumulate (`[09:08] Diego`).

### Negative

- Delivery is not immediate; latency is bounded by the worker's polling interval rather than by the transaction (see [ADR-002](ADR-002-separate-worker-process-with-polling.md)).
- The outbox table grows without bound. Archiving delivered rows after roughly 30 days was discussed and explicitly placed **out of scope** for this feature (`[09:08] Diego`), so the table will need an operational plan before it becomes large.
- One additional write joins the hot status-change transaction, marginally increasing its duration and lock footprint.
- A failure to insert the outbox row now rolls back a legitimate status change. This is intentional and was stated as a requirement — there cannot be a case where the status changes and the event does not go out (`[09:40] Bruno`, `[09:41] Diego`) — but it means the webhooks feature can block core order operations.

### Explicit trade-off

We accept **higher delivery latency and an unbounded table** in exchange for **transactional consistency and zero new infrastructure**.
