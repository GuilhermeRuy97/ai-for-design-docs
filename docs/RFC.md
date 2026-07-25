# RFC — Order Status Notification Webhooks System

| | |
| --- | --- |
| **Author** | Larissa (Tech Lead) — took ownership of the design doc at `[09:50]` |
| **Status** | In Review |
| **Date** | 2026-07-25 |
| **Reviewers** | Marcos (Product Manager), Bruno (Mid-level Engineer, Orders), Diego (Senior Engineer, Platform), Sofia (Security Engineer) |
| **Source** | Technical meeting recorded in [`TRANSCRIPT.md`](../TRANSCRIPT.md) |
| **Supersedes** | — |

> Every claim in this document is traceable to a `[hh:mm] Speaker` citation from the meeting or to a file in this repository. Decisions summarised here are recorded individually in [`docs/adrs/`](adrs/README.md); implementation detail belongs in [`docs/FDD.md`](FDD.md) and is deliberately not repeated here.

---

## 1. Executive summary (TL;DR)

We propose delivering order status changes to customer-registered HTTPS endpoints using a **transactional outbox in our existing MySQL database**, drained by a **separate worker process that polls every 2 seconds**.

Each delivery is signed with **HMAC-SHA256** using a secret unique to the receiving endpoint. Failed deliveries are retried **five times with exponential backoff** (1m/5m/30m/2h/12h) before being moved to a **dead-letter table** for manual, ADMIN-gated replay. We guarantee **at-least-once** delivery and give customers an `X-Event-Id` to deduplicate on.

The feature ships as an ordinary module of this codebase — `src/modules/webhooks/` — reusing the existing error, validation, and logging patterns. It introduces **no new infrastructure**, but does introduce a second deployable process. Estimated at **three sprints**, including Sofia's security review (`[09:46] Larissa`, `[09:47] Larissa`).

---

## 2. Context and problem

Three B2B customers — Atlas Commercial, MaxDistribution, and Nova Cargo — formally requested to be notified when their order statuses change. Today they poll `GET /orders` on a timer, which makes their integrations slow and expensive to run. Atlas indicated they may move to a competitor if this is not delivered by the end of the quarter (`[09:00] Marcos`).

The latency bar is not demanding. Customers treat **anything under 10 seconds as real time**; what they actually want is to stop refreshing manually (`[09:02] Marcos`).

The scope is **outbound only** — we send to them, they do not send to us (`[09:02] Marcos`, `[09:03] Sofia`).

The Order Management System has no eventing, queueing, or outbound HTTP mechanism of any kind. Order status transitions run through `OrderService.changeStatus()` in `src/modules/orders/order.service.ts`, inside a single `prisma.$transaction` that validates the transition against the state machine in `src/modules/orders/order.status.ts`, adjusts stock, updates the order, and appends an audit row. That transaction is the natural — and the only correct — place to hook event emission.

---

## 3. Technical proposal

### Shape of the solution

```mermaid
flowchart LR
  A["PATCH /orders/:id/status<br/>OrderService.changeStatus()"] -->|same SQL transaction| B[("webhook_outbox")]
  B -->|polls every 2s| C["Worker process<br/>src/worker.ts"]
  C -->|"HMAC-signed POST, 10s timeout"| D["Customer HTTPS endpoint"]
  D -->|failure| E{"attempt < 5?"}
  E -->|yes| F["backoff 1m/5m/30m/2h/12h"]
  F --> C
  E -->|no| G[("webhook_dead_letter")]
  G -->|"ADMIN manual replay"| B
```

Five components, each backed by a decision record:

1. **Outbox write.** When an order status changes, a row carrying the event is inserted into `webhook_outbox` inside the *same* transaction that updates the order. If the transaction commits, the event exists; if it rolls back, so does the event. There is no window in which a status changes without an event being recorded (`[09:06] Diego`, `[09:40] Bruno`). → [ADR-001](adrs/ADR-001-outbox-pattern-in-mysql.md)

2. **Worker.** A standalone process polls the outbox every 2 seconds for the oldest pending events and dispatches them. It runs outside the API so that API restarts do not interrupt delivery (`[09:09] Diego`, `[09:11] Diego`). → [ADR-002](adrs/ADR-002-separate-worker-process-with-polling.md)

3. **Signing.** Each request is signed with HMAC-SHA256 over the body, using a secret unique to that endpoint, rotatable with a 24-hour dual-validity window (`[09:22] Sofia`). → [ADR-004](adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md)

4. **Retry and dead-letter.** Five attempts on a 1m/5m/30m/2h/12h schedule — a window of nearly 15 hours — then the event moves to `webhook_dead_letter`, replayable only by an ADMIN (`[09:17] Larissa`, `[09:18] Diego`, `[09:36] Sofia`). → [ADR-003](adrs/ADR-003-retry-policy-with-backoff-and-dlq.md)

5. **Configuration surface.** Authenticated CRUD for webhook registrations, a per-endpoint status filter applied at outbox-insert time, delivery history, and secret rotation (`[09:31]`–`[09:34]`). Endpoint contracts are specified in the FDD.

### What we guarantee, and what we do not

- **At-least-once delivery.** Customers may receive an event twice and must deduplicate on the `X-Event-Id` header we send. Exactly-once was considered and rejected as disproportionate (`[09:25] Diego`). → [ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md)
- **Ordering is per `order_id` only**, and holds only while we run a single worker. This is a documented limitation, not a guarantee. It is not global ordering (`[09:13] Larissa`). Marcos confirmed customers never asked for global ordering (`[09:14] Marcos`).
- **Events are immutable snapshots.** The payload is rendered and stored at insert time, so an event reflects the order as it was when the status changed, even if delivered 15 hours later (`[09:52] Larissa`). → [ADR-007](adrs/ADR-007-rendered-payload-snapshot-at-insert.md)

### Fit with the existing codebase

The feature is built as a normal module, reusing `AppError`, the centralised error middleware, the Pino logger, the Zod validation pattern, the `requireRole` guard, and the module layout — with all module error codes carrying a `WEBHOOK_` prefix (`[09:30] Larissa`). The only structural additions are a `src/modules/webhooks/` folder and a `src/worker.ts` entry point beside the existing `src/server.ts`. → [ADR-006](adrs/ADR-006-reuse-of-existing-project-patterns.md)

---

## 4. Alternatives considered

### 4.1 Fire the webhook synchronously inside `changeStatus`

**Discarded.** The status-change transaction is already heavy — it updates the order, inserts history, and decrements stock per product. An outbound HTTP call inside it lets any slow customer stall status changes for unrelated orders, and it has no coherent failure story: if the customer is down, the choice is between rolling back a legitimate business state change and silently losing the event (`[09:04] Bruno`, `[09:06] Diego`).

**Trade-off that discarded it:** immediate delivery, paid for by coupling our order lifecycle to third-party availability.

### 4.2 A dedicated message broker (Redis Streams or similar)

**Discarded.** The conventional answer, and better on throughput and native queue semantics. Rejected because it requires standing up and operating new production infrastructure; for a small team, a Redis Cluster for this single use case is overengineering when the existing MySQL solves it (`[09:07] Larissa`, `[09:07] Diego`).

**Trade-off that discarded it:** better queueing primitives, paid for with new infrastructure to deploy, monitor, and secure.

### 4.3 Database triggers instead of polling

**Discarded.** MySQL has no `LISTEN`/`NOTIFY` equivalent. Triggers exist but only execute SQL — they cannot notify an external process. Reaching the worker would mean improvising something like a file write or an HTTP call from the database (`[09:09] Diego`).

**Trade-off that discarded it:** lower latency, paid for with a fragile mechanism the database does not actually support — and 2-second polling already meets the requirement five times over.

### 4.4 Exactly-once delivery

**Discarded.** A cleaner contract for customers, but it requires coordination on both sides of the integration and is substantially more complex. At-least-once plus a stable event id resolves 99% of cases and matches what Stripe and GitHub do (`[09:25] Diego`).

**Trade-off that discarded it:** no duplicate handling for customers, paid for with a distributed protocol both parties must implement correctly.

*Alternatives specific to individual decisions — three retry attempts, indefinite retry, a global platform secret, a `failed` flag instead of a dead-letter table — are recorded in the relevant ADRs.*

---

## 5. Open questions

These were raised in the meeting and deliberately left unresolved. They are **not** commitments, and they are the points on which this RFC most wants reviewer input.

| # | Question | Status in the meeting |
| --- | --- | --- |
| **OQ-1** | **Outbound rate limiting.** If a customer has 50 orders change status in one minute, do we send 50 calls? | Diego raised it and judged it out of scope: observe first, implement if it becomes a problem. Recorded as an open point (`[09:38] Diego`, `[09:39] Diego`, `[09:39] Larissa`) |
| **OQ-2** | **Authorization on webhook configuration CRUD.** Should any authenticated role be able to manage a customer's webhooks? | Sofia accepted "for now yes", explicitly flagging that it can be hardened later (`[09:36] Marcos`, `[09:37] Sofia`) |
| **OQ-3** | **Scaling beyond one worker.** Multiple workers break per-`order_id` ordering; mitigations are partitioning by `order_id` or a pessimistic lock. | Diego classified it as a future problem, not a current one (`[09:13] Bruno`, `[09:13] Diego`) |
| **OQ-4** | **Outbox retention.** Delivered rows accumulate indefinitely; archival after roughly 30 days was mentioned but excluded from this feature. | Explicitly placed out of scope (`[09:08] Diego`) |

---

## 6. Impact and risks

### Impact on the existing system

The single invasive change is to `OrderService.changeStatus()`, which gains an outbox insert inside its existing transaction. It is exposed as a function receiving the active transaction client — `publishWebhookEvent(tx, order, fromStatus, toStatus)` — so no repository has to be injected into `OrderService` (`[09:41] Bruno`, `[09:41] Diego`). No existing endpoint changes behaviour, and `src/middlewares/error.middleware.ts` needs no modification to serialise the new error codes (`[09:29] Bruno`).

Operationally, the application goes from **one runtime artifact to two**: the API and the worker must both be deployed and supervised.

### Risks

| Risk | Consequence | Mitigation |
| --- | --- | --- |
| A failing outbox insert rolls back a legitimate status change | The webhooks feature can block core order operations | Accepted deliberately — there must be no case where the status changes and the event does not go out (`[09:40] Bruno`, `[09:41] Diego`). Contained by keeping the insert trivial and covering it with end-to-end tests |
| Broken customer integrations are noticed late | Events accumulate in the dead-letter table; recovery is manual | Delivery history is exposed to customers via the API (`[09:34] Marcos`). Proactive email alerting was deferred to a future phase (`[09:37] Larissa`) |
| Unbounded outbox growth | Table degrades over time; no retention policy exists | Indexed access on `status` + `created_at` keeps reads cheap regardless of table size (`[09:08] Diego`). Retention remains OQ-4 |
| Per-endpoint secrets are sensitive at rest | A leak allows forged traffic to that endpoint | A unique secret per endpoint bounds the blast radius, with 24h-grace rotation for remediation (`[09:21] Sofia`). A customer has already leaked a secret via application logs (`[09:22] Diego`) |
| The worker is a single point of failure | Delivery stops entirely if the process dies | Outbox rows persist, so nothing is lost — delivery resumes on restart. The throughput ceiling remains OQ-3 |

### Timeline

Three sprints: outbox and DLQ modelling; worker and retry; configuration CRUD and delivery history; integration into `order.service` plus end-to-end tests; HMAC, schemas, and validation (`[09:46] Larissa`). Sofia requires **at least two business days** of dedicated security review of the HMAC implementation and secret generation before deploy (`[09:46] Sofia`, `[09:47] Larissa`). Marcos is confirming an end-of-November target with Atlas (`[09:45] Marcos`, `[09:47] Marcos`).

---

## 7. Related decisions

| ADR | Decision |
| --- | --- |
| [ADR-001](adrs/ADR-001-outbox-pattern-in-mysql.md) | Outbox pattern in MySQL, written inside the status-change transaction |
| [ADR-002](adrs/ADR-002-separate-worker-process-with-polling.md) | Separate worker process polling every 2 seconds |
| [ADR-003](adrs/ADR-003-retry-policy-with-backoff-and-dlq.md) | 5 retries with backoff, then a dedicated dead-letter table |
| [ADR-004](adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md) | HMAC-SHA256 with a unique secret per endpoint, 24h rotation grace |
| [ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md) | At-least-once delivery with `X-Event-Id` |
| [ADR-006](adrs/ADR-006-reuse-of-existing-project-patterns.md) | Maximum reuse of existing project patterns |
| [ADR-007](adrs/ADR-007-rendered-payload-snapshot-at-insert.md) | Rendered payload snapshot at insert time |

Detailed flows, endpoint contracts, the `WEBHOOK_*` error matrix, and the integration points in the existing code are specified in [`docs/FDD.md`](FDD.md).
