# ADR-002 — Separate worker process with 2-second polling

## Status

**Accepted** — decided in the technical meeting recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md), `[09:10] Larissa` and `[09:11] Diego`.

- **Deciders:** Larissa (Tech Lead), Diego (Senior Engineer, Platform), Bruno (Mid-level Engineer, Orders), Marcos (PM)
- **Related:** [ADR-001](ADR-001-outbox-pattern-in-mysql.md), [ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md), [ADR-006](ADR-006-reuse-of-existing-project-patterns.md)

## Context

[ADR-001](ADR-001-outbox-pattern-in-mysql.md) puts order status events in a `webhook_outbox` table. Something has to read that table and perform the outbound HTTP calls. Two questions followed: **how** the reader learns that new rows exist, and **where** that reader runs (`[09:08] Larissa`, `[09:11] Diego`).

The latency budget is generous: customers consider anything under 10 seconds to be real time (`[09:02] Marcos`).

The application currently has exactly one entry point, `src/server.ts`, which builds the Express app from `src/app.ts` and listens. There is no background processing of any kind in the codebase.

## Decision

A **dedicated worker process, polling the outbox every 2 seconds**.

The worker runs an infinite loop: every 2 seconds it fetches the oldest `pending` events in a small batch, processes them, and marks them (`[09:09] Diego`). Worst-case added latency is therefore 2 seconds, comfortably inside the 10-second budget (`[09:09] Diego`, `[09:10] Marcos`).

The worker runs as a **separate operating-system process, not inside an API instance**. If it lived inside the API, an API restart would take the worker down with it (`[09:11] Diego`).

Structurally, this means a new entry point `src/worker.ts` alongside the existing `src/server.ts`, exposed as an `npm run worker` script (`[09:11] Larissa`), with the processing logic living inside the webhooks module — proposed as `src/modules/webhooks/webhook.worker.ts` or `webhook.processor.ts` (`[09:28] Bruno`).

The worker connects to the **same database** using the same `DATABASE_URL`, but instantiates its **own `PrismaClient`**, because a Prisma client is per process (`[09:11] Bruno`, `[09:30] Bruno`).

We run a **single worker instance**. Ordering is therefore implicit: the worker processes in outbox `created_at` order, so a customer receives an order's transitions in the sequence they occurred (`[09:12] Diego`).

## Alternatives Considered

### 1. Database triggers for a reactive, push-based wake-up

Rejected. MySQL has no equivalent of PostgreSQL's `LISTEN`/`NOTIFY`. MySQL triggers exist but only execute SQL — they cannot notify a process outside the database. Reaching an external worker would require improvising something like writing to a file or having the trigger call an HTTP endpoint, which Diego characterised as weird (`[09:09] Bruno` asking, `[09:09] Diego` answering).

**Trade-off that killed it:** lower latency, bought with a fragile non-standard mechanism that MySQL does not actually support.

### 2. Running the worker inside the API process

Rejected. Convenient to deploy, but it ties the lifecycle of event delivery to the lifecycle of the HTTP server: restarting or redeploying the API kills in-flight webhook processing (`[09:11] Diego`).

**Trade-off that killed it:** one fewer process to operate, paid for with delivery that stops whenever the API is redeployed.

### 3. Multiple workers in parallel

Not adopted now. Diego noted that scaling to several workers would immediately break the implicit ordering guarantee, and that the mitigations — partitioning by `order_id` or taking a pessimistic lock — are a future problem rather than a current one (`[09:12] Diego`, `[09:13] Diego`).

**Trade-off that killed it:** horizontal throughput, paid for with the loss of per-order ordering and added coordination complexity, for a volume we do not yet have.

## Consequences

### Positive

- Delivery is isolated from the API lifecycle; API deploys and restarts do not interrupt webhook processing (`[09:11] Diego`).
- Polling is trivially simple to implement, reason about, and debug — no new protocol, no new infrastructure.
- 2-second polling meets the stated requirement with a 5x margin (`[09:09] Diego`).
- A single worker gives ordering per `order_id` for free, with no coordination mechanism (`[09:12] Diego`).

### Negative

- A minimum latency floor of up to 2 seconds is added to every event, explicitly accepted as the worst case (`[09:10] Larissa`).
- Polling queries the database every 2 seconds even when there is nothing to do.
- A second process must be deployed, supervised, and monitored — the application goes from one runtime artifact to two.
- **Ordering is a known limitation, not a guarantee.** It holds per `order_id` and only while we run a single worker; it is not a global ordering guarantee and must be documented as such (`[09:13] Larissa`). Marcos confirmed customers never asked for global ordering — they only want to know when each of their orders changed (`[09:14] Marcos`).
- Throughput is capped by one process. Scaling out requires revisiting this ADR together with the ordering strategy (`[09:13] Diego`).

### Explicit trade-off

We accept **up to 2 seconds of latency, a second deployable process, and a throughput ceiling of one worker** in exchange for **operational simplicity and an ordering guarantee we get for free**.
