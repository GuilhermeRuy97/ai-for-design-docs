# FDD — Order Status Notification Webhooks System

| | |
| --- | --- |
| **Status** | Ready for implementation review |
| **Date** | 2026-07-25 |
| **Author** | Larissa (Tech Lead) |
| **Implementation reviewers** | Bruno (Orders), Diego (Platform), Sofia (Security) — review session scheduled before coding starts (`[09:50] Larissa`) |
| **Source** | [`TRANSCRIPT.md`](../TRANSCRIPT.md) and the existing codebase |
| **Decisions** | [`docs/adrs/`](adrs/README.md) · **Proposal** [`docs/RFC.md`](RFC.md) |

> This document specifies *how to build* the feature. The *why* of each architectural choice lives in the ADRs and is referenced rather than repeated. Every value, rule, and contract below is traceable to a `[hh:mm] Speaker` citation or to a file in this repository.
>
> **Notation:** paths marked *(new)* do not exist yet and are created by this feature. All other paths exist in the repository today.

---

## 1. Technical context and motivation

The Order Management System has no eventing, queue, or outbound HTTP mechanism. Order status transitions are applied by `OrderService.changeStatus()` in `src/modules/orders/order.service.ts`, inside one `prisma.$transaction` that:

1. loads the order and validates the transition against `canTransition()` in `src/modules/orders/order.status.ts`;
2. debits or replenishes `products.stock_quantity` via `shouldDebitStock()` / `shouldReplenishStock()`;
3. updates `orders.status`;
4. appends a row to `order_status_history`.

Three B2B customers currently poll `GET /orders` to detect changes (`[09:00] Marcos`). This feature replaces that polling with signed HTTP callbacks, delivered within the 10-second window customers consider real time (`[09:02] Marcos`).

Step 4 above is the seam: the outbox insert joins the same transaction, so an event is recorded if and only if the status change commits (`[09:40] Bruno`, [ADR-001](adrs/ADR-001-outbox-pattern-in-mysql.md)).

## 2. Technical goals

| # | Goal | Derived from |
| --- | --- | --- |
| TG-1 | Emit an event atomically with every order status change, with no possibility of divergence | `[09:06] Diego`, `[09:40] Bruno` |
| TG-2 | Deliver to the customer endpoint in under 10 seconds in the happy path | `[09:02] Marcos`, `[09:09] Diego` |
| TG-3 | Survive customer downtime of up to ~15 hours without losing events | `[09:17] Diego`, `[09:17] Marcos` |
| TG-4 | Let the customer verify origin and integrity of every delivery | `[09:19] Sofia`, `[09:20] Sofia` |
| TG-5 | Make duplicates detectable by the customer | `[09:25] Diego` |
| TG-6 | Add no new production infrastructure and no new runtime dependency | `[09:07] Diego`, `[09:29] Bruno` |
| TG-7 | Require zero modification to existing middleware and error handling | `[09:29] Bruno` |

## 3. Scope and exclusions

### In scope

Webhook registration CRUD, per-endpoint event filtering, HMAC signing with secret rotation, the outbox table and its transactional write, the worker process, retry with backoff, the dead-letter table with ADMIN replay, and customer-visible delivery history.

### Explicitly excluded

| Exclusion | Decision |
| --- | --- |
| Inbound webhooks (customer → us) | Outbound only (`[09:02] Marcos`, `[09:03] Sofia`) |
| Email alerting on repeated delivery failure | Deferred to a future phase (`[09:37] Larissa`) |
| Visual dashboard for customers | Separate frontend project (`[09:40] Larissa`) |
| Archival/retention of delivered outbox rows | Out of scope for this feature (`[09:08] Diego`) |
| Outbound rate limiting per customer | Observe first, decide later (`[09:39] Diego`, `[09:39] Larissa`) |
| Multi-worker horizontal scaling | Future problem (`[09:13] Diego`) |
| Exactly-once delivery | Rejected (`[09:25] Diego`, [ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md)) |

---

## 4. Data model

Four new Prisma models, following the existing conventions in `prisma/schema.prisma`: UUID primary keys as `@db.Char(36)`, `snake_case` table names via `@@map`, money in integer cents (`[09:51] Larissa`).

| Model | Table | Purpose |
| --- | --- | --- |
| `WebhookEndpoint` | `webhook_endpoints` | Customer registration: url, secret, subscribed statuses, active flag (`[09:21] Bruno`) |
| `WebhookOutboxEvent` | `webhook_outbox` | Pending/processing/failed/delivered events with rendered payload (`[09:06] Diego`, `[09:08] Diego`) |
| `WebhookDelivery` | `webhook_deliveries` | Per-attempt record backing customer-visible history (`[09:34] Marcos`) |
| `WebhookDeadLetter` | `webhook_dead_letter` | Permanently failed events with payload, reason, timestamp (`[09:18] Diego`) |

Key fields:

- **`webhook_endpoints`** — `id`, `customer_id`, `url`, `secret`, `previous_secret`, `previous_secret_expires_at`, `subscribed_statuses` (JSON array of `OrderStatus`), `active`, timestamps. The dual-secret fields implement the 24-hour rotation grace (`[09:21] Sofia`).
- **`webhook_outbox`** — `id` (UUID, becomes `X-Event-Id`), `webhook_endpoint_id`, `order_id`, `event_type`, `payload` (JSON, rendered at insert), `status` (`pending` | `processing` | `failed` | `delivered`), `attempt_count`, `next_attempt_at`, `created_at`. Indexed on `status` and `created_at` (`[09:08] Diego`).
- **`webhook_deliveries`** — `id`, `outbox_event_id`, `attempt_number`, `response_status`, `response_body` (truncated), `duration_ms`, `error_reason`, `attempted_at` (`[09:34] Marcos`).
- **`webhook_dead_letter`** — `id`, `original_event_id`, `webhook_endpoint_id`, `payload`, `failure_reason`, `failed_at`, `replayed_at`, `replayed_by_user_id` (the last two satisfy Sofia's audit requirement at `[09:36]`).

> `status` uses exactly the four values Diego named at `[09:08]`. `pending` and `processing` are distinguished so a claimed row is not picked up twice.

---

## 5. Detailed flows

### 5.1 Outbox event creation

Triggered inside the existing `changeStatus` transaction.

```mermaid
sequenceDiagram
  participant C as OrderController
  participant S as OrderService.changeStatus
  participant P as publishWebhookEvent(tx, ...)
  participant DB as MySQL (single transaction)

  C->>S: PATCH /orders/:id/status
  S->>DB: BEGIN
  S->>DB: validate transition (order.status.ts)
  S->>DB: debit/replenish stock
  S->>DB: UPDATE orders SET status
  S->>DB: INSERT order_status_history
  S->>P: publishWebhookEvent(tx, order, from, to)
  P->>DB: SELECT active endpoints for customer<br/>where subscribed_statuses contains `to`
  alt at least one subscriber
    P->>DB: INSERT webhook_outbox (one row per endpoint)
  else no subscriber
    P-->>S: no-op, no row written
  end
  S->>DB: COMMIT
```

Rules:

1. **Filtering happens on insert, not at send time.** If no active endpoint of that customer subscribes to the target status, no row is written at all — this saves a row in the table (`[09:34] Bruno`, `[09:34] Diego`).
2. **One outbox row per subscribing endpoint.** A customer with two registrations receives two deliveries with distinct `X-Webhook-Id` values (`[09:44] Sofia`).
3. **The payload is fully rendered at insert time** and stored on the row ([ADR-007](adrs/ADR-007-rendered-payload-snapshot-at-insert.md), `[09:52] Larissa`).
4. **A failure here rolls back the whole transaction.** There must be no case where the status changes and the event does not go out (`[09:40] Bruno`, `[09:41] Diego`).
5. `publishWebhookEvent` receives the active transaction client `tx` as its first argument and is a pure function — no repository is injected into `OrderService` (`[09:41] Bruno`, `[09:41] Diego`).

### 5.2 Worker processing

```mermaid
sequenceDiagram
  participant W as Worker (src/worker.ts)
  participant DB as MySQL
  participant E as Customer endpoint

  loop every 2 seconds
    W->>DB: SELECT * FROM webhook_outbox<br/>WHERE status IN ('pending','failed')<br/>AND next_attempt_at <= NOW()<br/>ORDER BY created_at ASC LIMIT :batch
    W->>DB: UPDATE ... SET status='processing'
    W->>W: sign payload (HMAC-SHA256, endpoint secret)
    W->>E: POST url (10s timeout)
    alt 2xx response
      E-->>W: 200
      W->>DB: UPDATE status='delivered'
      W->>DB: INSERT webhook_deliveries (success)
    else non-2xx, timeout, or network error
      E-->>W: error / no response
      W->>DB: INSERT webhook_deliveries (failure)
      W->>W: attempt_count += 1
      alt attempt_count < 5
        W->>DB: status='failed', next_attempt_at = now + backoff
      else attempt_count == 5
        W->>DB: INSERT webhook_dead_letter
        W->>DB: DELETE / mark outbox row terminal
      end
    end
  end
```

Rules:

- Poll interval **2 seconds**; rows are read oldest-first by `created_at`, which is what produces per-`order_id` ordering under a single worker (`[09:09] Diego`, `[09:12] Diego`).
- The `pending → processing` transition claims the row so a restarted worker does not double-send within a batch. Rows stuck in `processing` beyond a threshold are returned to `pending` on worker startup.
- **A response counts as success only on 2xx.** Any other status, a timeout, or a connection error is a failure.
- The HTTP call uses the **global `fetch`** available in Node 20 (`"engines": { "node": ">=20" }` in `package.json`), with `AbortSignal.timeout(10_000)`. No HTTP client dependency is added (`[09:42] Diego`).

### 5.3 Retry and backoff

Five attempts total, then dead-letter (`[09:17] Larissa`).

| Attempt | Fires after the previous failure | Cumulative elapsed |
| --- | --- | --- |
| 1 | — (immediate, first delivery) | 0 |
| 2 | 1 minute | ~1m |
| 3 | 5 minutes | ~6m |
| 4 | 30 minutes | ~36m |
| 5 | 2 hours | ~2h36m |
| — | 12 hours → dead-letter | **~14h36m** |

The schedule is stored as a constant array so the delay for attempt *n* is a lookup, not a computed exponential. Diego's stated total is "almost 15 hours between first failure and last attempt" (`[09:17] Diego`), which the table reproduces.

### 5.4 Dead-letter and replay

On the fifth failure the event is copied into `webhook_dead_letter` with its payload and failure reason, and leaves the active outbox — keeping the outbox clean to read (`[09:18] Diego`).

Replay is **manual only**, via `POST /admin/webhooks/dead-letter/:id/replay`, which re-inserts the event into `webhook_outbox` as `pending` with `attempt_count = 0` (`[09:18] Diego`, `[09:35] Diego`). The endpoint requires the `ADMIN` role and records `replayed_by_user_id` and `replayed_at` for audit (`[09:36] Sofia`).

A replayed event keeps its **original `X-Event-Id`**, so a customer that already processed it can discard it by deduplication ([ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md)).

---

## 6. Public contracts

All routes are mounted under the existing `/api/v1` prefix from `src/app.ts` and require `authenticate` from `src/middlewares/auth.middleware.ts`. Request/response validation follows the `validate({ body, params, query })` pattern from `src/middlewares/validate.middleware.ts`.

### 6.1 `POST /api/v1/webhooks` — register an endpoint

Creates a registration and returns the generated secret **once** (`[09:31] Marcos`). `customerId` travels in the body, **not** in the JWT — the JWT identifies the operator user, not the customer (`[09:32] Bruno`, `[09:32] Larissa`).

**Request**
```json
{
  "customerId": "3f1c8a90-5f2b-4a41-9a0e-2f2b7c1a55d1",
  "url": "https://hooks.atlas-commercial.com/oms/orders",
  "subscribedStatuses": ["SHIPPED", "DELIVERED"]
}
```

**Response `201 Created`**
```json
{
  "id": "9b7d4e21-6c33-4f8a-bb10-7e0a9d3c4f55",
  "customerId": "3f1c8a90-5f2b-4a41-9a0e-2f2b7c1a55d1",
  "url": "https://hooks.atlas-commercial.com/oms/orders",
  "subscribedStatuses": ["SHIPPED", "DELIVERED"],
  "active": true,
  "secret": "whsec_9f2b7c1a55d13f1c8a905f2b4a419a0e",
  "createdAt": "2026-07-25T14:02:11.482Z"
}
```

> `secret` is returned **only** in this response and on rotation. Subsequent reads omit it.

**Statuses:** `201` created · `400` `WEBHOOK_INVALID_URL` (non-HTTPS or malformed) · `400` `VALIDATION_ERROR` · `401` unauthenticated · `404` `NOT_FOUND` (unknown `customerId`).

### 6.2 `GET /api/v1/webhooks?customerId=…` — list a customer's endpoints

Paginated using the existing `paginated()` helper in `src/shared/http/response.ts` (`[09:33] Bruno`).

**Response `200 OK`**
```json
{
  "data": [
    {
      "id": "9b7d4e21-6c33-4f8a-bb10-7e0a9d3c4f55",
      "customerId": "3f1c8a90-5f2b-4a41-9a0e-2f2b7c1a55d1",
      "url": "https://hooks.atlas-commercial.com/oms/orders",
      "subscribedStatuses": ["SHIPPED", "DELIVERED"],
      "active": true,
      "createdAt": "2026-07-25T14:02:11.482Z"
    }
  ],
  "pagination": { "page": 1, "pageSize": 20, "total": 1, "totalPages": 1 }
}
```

**Statuses:** `200` · `400` `VALIDATION_ERROR` · `401`.

### 6.3 `PATCH /api/v1/webhooks/:id` — update an endpoint

Partial update of `url`, `subscribedStatuses`, `active` (`[09:33] Bruno`). The secret is never modified here — rotation has its own endpoint.

**Request**
```json
{ "subscribedStatuses": ["PAID", "SHIPPED", "DELIVERED"], "active": false }
```

**Response `200 OK`**
```json
{
  "id": "9b7d4e21-6c33-4f8a-bb10-7e0a9d3c4f55",
  "customerId": "3f1c8a90-5f2b-4a41-9a0e-2f2b7c1a55d1",
  "url": "https://hooks.atlas-commercial.com/oms/orders",
  "subscribedStatuses": ["PAID", "SHIPPED", "DELIVERED"],
  "active": false,
  "updatedAt": "2026-07-25T15:10:44.019Z"
}
```

**Statuses:** `200` · `400` `WEBHOOK_INVALID_URL` / `WEBHOOK_INVALID_STATUS_FILTER` · `401` · `404` `WEBHOOK_NOT_FOUND`.

### 6.4 `DELETE /api/v1/webhooks/:id` — remove an endpoint

**Response `204 No Content`** (empty body).

**Statuses:** `204` · `401` · `404` `WEBHOOK_NOT_FOUND`.

### 6.5 `POST /api/v1/webhooks/:id/rotate-secret` — rotate the signing secret

Issues a new secret; the previous one stays valid for **24 hours** so the customer can migrate (`[09:21] Sofia`).

**Request** — empty body.

**Response `200 OK`**
```json
{
  "id": "9b7d4e21-6c33-4f8a-bb10-7e0a9d3c4f55",
  "secret": "whsec_4a419a0e2f2b7c1a55d13f1c8a905f2b",
  "previousSecretExpiresAt": "2026-07-26T15:22:03.771Z"
}
```

**Statuses:** `200` · `401` · `404` `WEBHOOK_NOT_FOUND`.

### 6.6 `GET /api/v1/webhooks/:id/deliveries` — delivery history

Returns recent attempts with outcome, payload, response, and response time (`[09:34] Marcos`). Defaults to the last 100.

**Response `200 OK`**
```json
{
  "data": [
    {
      "eventId": "c4e8b1f0-9a72-4d3e-8f61-0b2d5a7c9e13",
      "attemptNumber": 2,
      "success": true,
      "responseStatus": 200,
      "responseBody": "{\"received\":true}",
      "durationMs": 342,
      "attemptedAt": "2026-07-25T15:31:02.884Z",
      "payload": {
        "event_id": "c4e8b1f0-9a72-4d3e-8f61-0b2d5a7c9e13",
        "event_type": "order.status_changed",
        "order_number": "ORD-000128",
        "from_status": "PROCESSING",
        "to_status": "SHIPPED"
      }
    }
  ],
  "pagination": { "page": 1, "pageSize": 100, "total": 1, "totalPages": 1 }
}
```

**Statuses:** `200` · `401` · `404` `WEBHOOK_NOT_FOUND`.

### 6.7 `POST /api/v1/admin/webhooks/dead-letter/:id/replay` — replay a dead-lettered event

**ADMIN role required**, enforced by the existing `requireRole('ADMIN')` guard (`[09:36] Sofia`, `[09:36] Larissa`).

**Request** — empty body.

**Response `202 Accepted`**
```json
{
  "deadLetterId": "e21b9f77-3c05-4a6d-9d18-5b7c2e0a4f39",
  "eventId": "c4e8b1f0-9a72-4d3e-8f61-0b2d5a7c9e13",
  "requeuedAt": "2026-07-25T16:04:19.220Z",
  "replayedBy": "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
}
```

**Statuses:** `202` · `401` · `403` `FORBIDDEN` (OPERATOR role) · `404` `WEBHOOK_DEAD_LETTER_NOT_FOUND` · `409` `WEBHOOK_ALREADY_REPLAYED`.

### 6.8 Outbound delivery — `POST <customer url>`

What *we* send. This is the contract customers integrate against.

**Headers** (`[09:44] Diego`, `[09:44] Sofia`, `[09:45] Diego`)

| Header | Value |
| --- | --- |
| `Content-Type` | `application/json` |
| `X-Event-Id` | UUID of the outbox event; stable across retries |
| `X-Webhook-Id` | UUID of the receiving registration |
| `X-Signature` | `sha256=<hex HMAC-SHA256 of the raw body>` |
| `X-Timestamp` | ISO 8601 send time, for customer-side replay detection |

**Body** (`[09:43] Diego`) — order items are deliberately excluded; customers needing detail call `GET /orders/:id`.

```json
{
  "event_id": "c4e8b1f0-9a72-4d3e-8f61-0b2d5a7c9e13",
  "event_type": "order.status_changed",
  "timestamp": "2026-07-25T15:31:02.542Z",
  "order_id": "7d2f4b18-6e91-4c05-a3f7-1b8e9d0c2a64",
  "order_number": "ORD-000128",
  "customer_id": "3f1c8a90-5f2b-4a41-9a0e-2f2b7c1a55d1",
  "from_status": "PROCESSING",
  "to_status": "SHIPPED",
  "total_cents": 164500
}
```

**Expected of the customer:** respond `2xx` within 10 seconds; deduplicate on `event_id`; verify `X-Signature` before trusting the body.

---

## 7. Error matrix

All codes carry the `WEBHOOK_` prefix (`[09:29] Larissa`) and are raised by subclasses of `AppError` from `src/shared/errors/app-error.ts`, serialised by the untouched `src/middlewares/error.middleware.ts` into `{ "error": { "code", "message", "details"? } }`.

| Code | HTTP | Raised when | Traced to |
| --- | --- | --- | --- |
| `WEBHOOK_NOT_FOUND` | 404 | Registration id does not exist | `[09:28] Bruno` |
| `WEBHOOK_INVALID_URL` | 400 | URL is malformed or not `https` | `[09:28] Bruno`; HTTPS rule `[09:23] Sofia` |
| `WEBHOOK_SECRET_REQUIRED` | 400 | Signing attempted with no usable secret on the registration | `[09:28] Bruno` |
| `WEBHOOK_INVALID_STATUS_FILTER` | 400 | `subscribedStatuses` contains a value outside the `OrderStatus` enum | Derived from `[09:33] Marcos`; enum in `prisma/schema.prisma` |
| `WEBHOOK_PAYLOAD_TOO_LARGE` | 422 | Rendered payload exceeds 64KB — error, never truncate | `[09:23] Sofia`, `[09:24] Diego`, `[09:24] Larissa` |
| `WEBHOOK_DELIVERY_TIMEOUT` | — *(worker-internal)* | Customer did not respond within 10s | `[09:42] Diego` |
| `WEBHOOK_DEAD_LETTER_NOT_FOUND` | 404 | Replay requested for an unknown dead-letter id | Derived from `[09:35] Diego` |
| `WEBHOOK_ALREADY_REPLAYED` | 409 | Replay requested for an already-replayed entry | Derived from replay semantics, `[09:18] Diego` |

**Reused, not redefined** — these come from `src/shared/errors/http-errors.ts` unchanged: `VALIDATION_ERROR` (400, Zod), `UNAUTHORIZED` (401), `FORBIDDEN` (403, wrong role), `NOT_FOUND` (404, unknown customer), `CONFLICT` (409). The four entries marked *Derived* are not verbatim in the transcript; they are the minimum codes required by rules that were decided, and are flagged as such in [`TRACKER.md`](TRACKER.md).

`WEBHOOK_DELIVERY_TIMEOUT` has no HTTP status because it is never returned to an API caller — it is recorded on `webhook_deliveries.error_reason` and drives the retry path.

---

## 8. Resilience strategies

| Concern | Strategy |
| --- | --- |
| **Timeout** | 10 seconds per delivery attempt via `AbortSignal.timeout(10_000)`; a non-responding customer is a failure, not a hang (`[09:42] Diego`) |
| **Retry** | 5 attempts on the fixed 1m/5m/30m/2h/12h schedule (§5.3), driven by `next_attempt_at` (`[09:17] Larissa`) |
| **Backoff** | Lookup table rather than computed exponential — the schedule is a product decision, not a formula |
| **Dead-letter** | Terminal failures preserved with payload and reason for later manual replay (`[09:18] Diego`) |
| **Crash recovery** | Outbox rows are durable; a worker crash loses nothing. Rows left in `processing` past a threshold return to `pending` on startup |
| **Back-pressure** | Bounded batch size per poll cycle keeps a backlog from producing an unbounded burst |
| **Isolation** | The worker is a separate process; API restarts do not interrupt delivery (`[09:11] Diego`, [ADR-002](adrs/ADR-002-separate-worker-process-with-polling.md)) |
| **Fallback** | **None by design.** Email alerting on repeated failure was deferred (`[09:37] Larissa`); the dead-letter table plus customer-visible delivery history is the only recovery path in this phase |

**Known limitation:** ordering holds per `order_id` only, and only while a single worker runs. This is not a global ordering guarantee and must be stated in customer documentation (`[09:13] Larissa`, `[09:14] Marcos`).

---

## 9. Observability

### Metrics

Proposed counters and histograms, derived from the decided SLO and retry policy:

| Metric | Type | Why |
| --- | --- | --- |
| `webhook_delivery_attempts_total{outcome}` | counter | Success/failure ratio per endpoint |
| `webhook_delivery_duration_ms` | histogram | Detects customers approaching the 10s timeout (`[09:42] Diego`) |
| `webhook_outbox_pending_depth` | gauge | Backlog size |
| `webhook_outbox_oldest_pending_age_seconds` | gauge | **The SLO metric** — directly tests the under-10-second promise (`[09:02] Marcos`) |
| `webhook_dead_letter_total` | counter | Alerting signal for a broken integration |
| `webhook_retry_scheduled_total{attempt}` | counter | Distribution across the 5 attempts |

> No metrics backend exists in the repository today. Exposing these requires choosing one, which was **not decided in the meeting** — see [`RFC.md`](RFC.md) open questions.

### Logs

Uses the existing Pino logger in `src/shared/logger/index.ts` as-is; nothing new is introduced (`[09:29] Bruno`). Every worker log line carries `event_id`, `webhook_endpoint_id`, `order_id`, `attempt_number`, and outcome.

**Redaction is mandatory.** The logger's `redactPaths` list currently covers `req.headers.authorization`, `req.headers.cookie`, `*.password`, `*.passwordHash`, `*.token`, and `*.accessToken`. Webhook secrets and the `X-Signature` header must be added to that list — a customer has already leaked a secret through their own application logs (`[09:22] Diego`).

### Tracing

The codebase has **no distributed tracing** today — `package.json` contains no tracer, and correlation currently comes from the request id attached by `src/middlewares/request-logger.middleware.ts`.

This feature extends that pattern rather than introducing a tracer: **`event_id` is the correlation key** spanning the API transaction that created the event, every worker attempt, the delivery record, and the dead-letter entry. It is also the value the customer receives as `X-Event-Id`, making a support conversation traceable end to end from a single identifier. Adopting OpenTelemetry would be a new dependency and was not discussed in the meeting.

---

## 10. Integration with the existing system

> Mandatory section. Each row names a real file in this repository and states exactly what changes.

| # | File | Change |
| --- | --- | --- |
| 1 | **`src/modules/orders/order.service.ts`** | `changeStatus()` gains one call — `publishWebhookEvent(tx, order, from, to)` — placed inside the existing `prisma.$transaction`, after the `orderStatusHistory.create()` call and before the final refresh query. It receives the same `tx` (`Prisma.TransactionClient`) already used in the method, so no new transaction is opened and no repository is injected into `OrderService` (`[09:41] Bruno`, `[09:41] Diego`). This is the only change to existing business logic. |
| 2 | **`src/shared/errors/http-errors.ts`** | New `WEBHOOK_*` subclasses added alongside `InvalidStatusTransitionError` and `InsufficientStockError`, following the identical shape: extend a status-specific base (`NotFoundError`, `BadRequestError`, `ConflictError`, `UnprocessableEntityError`) and pass a string code plus structured `details`. No existing class is modified. |
| 3 | **`src/middlewares/error.middleware.ts`** | **No change required.** It already branches on `instanceof AppError` and emits `{ error: { code, message, details? } }`, so any `WEBHOOK_*` error is serialised correctly the moment it extends `AppError` (`[09:29] Bruno`). Listed here because "no change" is the deliberate outcome of [ADR-006](adrs/ADR-006-reuse-of-existing-project-patterns.md). |
| 4 | **`src/middlewares/auth.middleware.ts`** | Reused unmodified. `authenticate` guards the whole webhooks router; `requireRole('ADMIN')` guards only the dead-letter replay route (`[09:36] Larissa`). |
| 5 | **`src/app.ts`** | `buildControllers()` gains the `WebhookRepository → WebhookService → WebhookController` chain, wired by hand like every existing module. `Controllers` gains a `webhooks` key. |
| 6 | **`src/routes/index.ts`** | `buildApiRouter()` mounts `router.use('/webhooks', buildWebhookRouter(controllers.webhooks))` and the admin sub-router, matching the existing five `router.use(...)` lines. |
| 7 | **`prisma/schema.prisma`** | Four new models (§4) plus a `WebhookEndpoint` ↔ `Customer` relation. A new migration is generated under `prisma/migrations/`. No existing model is altered. |
| 8 | **`src/shared/logger/index.ts`** | `redactPaths` extended to cover webhook secrets and signature headers. This is the only change to a shared file. |
| 9 | **`src/middlewares/validate.middleware.ts`** | Reused unmodified. Webhook Zod schemas plug into `validate({ body, params, query })` exactly as `order.schemas.ts` does; the HTTPS-only rule is `z.string().url().startsWith('https://')` in the schema, not application logic (`[09:23] Sofia`). |
| 10 | **`src/config/database.ts`** | Exports a module-level `prisma` singleton **and** a `createPrismaClient()` factory. The worker calls the factory to obtain its **own** client rather than importing the singleton, because a `PrismaClient` is per process (`[09:29] Diego`, `[09:30] Bruno`). |
| 11 | **`src/server.ts`** | Unchanged, but is the template for the new entry point: `src/worker.ts` *(new)* mirrors its bootstrap shape (`[09:11] Larissa`). |
| 12 | **`package.json`** | One new script, `"worker": "tsx watch --env-file=.env src/worker.ts"` for development and a `node dist/worker.js` equivalent for production (`[09:11] Larissa`). No new dependency. |

### New files

```
src/modules/webhooks/            (new)
├── webhook.controller.ts
├── webhook.service.ts
├── webhook.repository.ts
├── webhook.routes.ts
├── webhook.schemas.ts
├── webhook.worker.ts            processing loop  [09:28] Bruno
├── webhook.signer.ts            HMAC-SHA256 via node:crypto
└── webhook.publisher.ts         publishWebhookEvent(tx, ...)  [09:41] Bruno
src/worker.ts                    (new) process entry point  [09:11] Larissa
```

---

## 11. Dependencies and compatibility

**No new runtime dependencies.** HMAC-SHA256 comes from the built-in `node:crypto`; the HTTP client is the global `fetch` shipped with Node 20, which `package.json` already requires via `"engines": { "node": ">=20" }`. UUID generation can use the existing `uuid` dependency or Prisma's `@default(uuid())`, matching current models.

| Dependency | Status |
| --- | --- |
| MySQL 8 / Prisma 5.22 | Existing. One additive migration |
| Node ≥ 20, ESM (`"type": "module"`) | Existing. New relative imports must carry the `.js` extension, as all current source does |
| Pino / `pino-http` | Existing, reused (`[09:29] Bruno`) |
| Zod 3 | Existing, reused for all webhook schemas |
| Express 4 | Existing. Routes mount under `/api/v1` |
| Metrics backend | **None exists.** Required to expose §9 metrics; not decided |

**Backward compatibility:** no existing endpoint changes shape or behaviour; no existing table is altered. The one behavioural change to the running system is that `PATCH /orders/:id/status` now performs an additional insert inside its transaction and can, in principle, fail because of it (§13).

**Deployment:** the application goes from one runtime artifact to two. The worker must be supervised and restarted independently of the API.

---

## 12. Technical acceptance criteria

- [ ] `PATCH /orders/:id/status` writes one `webhook_outbox` row per subscribing active endpoint, inside the same transaction.
- [ ] Rolling back the status-change transaction leaves **no** outbox row (verified by an integration test that forces a failure after the insert).
- [ ] No outbox row is written when the customer has no active endpoint subscribed to the target status (`[09:34] Bruno`).
- [ ] The worker starts as an independent process via `npm run worker` and survives an API restart without losing events.
- [ ] A delivered event reaches a stub endpoint in **under 10 seconds** end to end (`[09:02] Marcos`).
- [ ] `X-Signature` verifies against the endpoint secret using HMAC-SHA256 over the exact raw body.
- [ ] After rotation, both the new and the previous secret validate for 24 hours; the previous one fails afterwards (`[09:21] Sofia`).
- [ ] A permanently failing endpoint produces exactly 5 attempts on the 1m/5m/30m/2h/12h schedule, then one `webhook_dead_letter` row.
- [ ] `X-Event-Id` is identical across all retries of one event and across a replay.
- [ ] Replay returns `403` for an `OPERATOR` token and `202` for an `ADMIN` token, recording `replayed_by_user_id` (`[09:36] Sofia`).
- [ ] A non-HTTPS URL is rejected at registration with `WEBHOOK_INVALID_URL` (`[09:23] Sofia`).
- [ ] A payload above 64KB errors rather than truncating (`[09:24] Larissa`).
- [ ] Every `WEBHOOK_*` error is serialised by the **unmodified** `error.middleware.ts` into the standard envelope.
- [ ] No webhook secret or signature value appears in any log line.
- [ ] `npm run lint`, `npm run build`, and `npm test` pass. Tests follow the existing integration style in `tests/` — Vitest plus Supertest against a real MySQL, with `tests/setup.ts` truncating tables between cases.

---

## 13. Risks and mitigation

| # | Risk | Probability | Impact | Mitigation |
| --- | --- | --- | --- | --- |
| R-1 | The outbox insert fails and rolls back a legitimate status change | Low | High — core order operations blocked | Accepted deliberately (`[09:41] Diego`). Keep `publishWebhookEvent` to a filtered read plus insert, with no network or heavy computation; cover with an integration test asserting rollback symmetry |
| R-2 | Outbox grows unbounded; no retention policy exists | High | Medium — degrading query performance | Indexed `status` + `created_at` keeps reads cheap at size (`[09:08] Diego`). Retention deferred; monitor `webhook_outbox_pending_depth` and total row count |
| R-3 | A broken customer integration goes unnoticed until events dead-letter | Medium | Medium — silent data loss from the customer's view | Delivery history is customer-visible (`[09:34] Marcos`); alert internally on `webhook_dead_letter_total`. Proactive email deferred (`[09:37] Larissa`) |
| R-4 | A leaked endpoint secret allows forged deliveries | Low | High — customer trusts spoofed order data | Unique secret per endpoint bounds blast radius (`[09:21] Sofia`); 24h-grace rotation for remediation; log redaction (§9). Precedent exists (`[09:22] Diego`) |
| R-5 | A stuck `processing` row is never retried after a worker crash | Medium | Medium — one event silently stalls | Startup sweep returns `processing` rows older than a threshold to `pending` |
| R-6 | Duplicate deliveries reach customers who ignore `X-Event-Id` | Medium | Low — duplicate processing on their side | Contract documented prominently in the developer portal (`[09:26] Marcos`); at-least-once is explicit ([ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md)) |
| R-7 | HMAC or secret-generation implementation flaw | Low | High | Sofia's dedicated security review, minimum two business days before deploy (`[09:46] Sofia`, `[09:47] Larissa`) |

---

## 14. References

- Proposal and alternatives: [`docs/RFC.md`](RFC.md)
- Decisions: [ADR-001](adrs/ADR-001-outbox-pattern-in-mysql.md) · [ADR-002](adrs/ADR-002-separate-worker-process-with-polling.md) · [ADR-003](adrs/ADR-003-retry-policy-with-backoff-and-dlq.md) · [ADR-004](adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md) · [ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md) · [ADR-006](adrs/ADR-006-reuse-of-existing-project-patterns.md) · [ADR-007](adrs/ADR-007-rendered-payload-snapshot-at-insert.md)
- Traceability: [`docs/TRACKER.md`](TRACKER.md)
- Source meeting: [`TRANSCRIPT.md`](../TRANSCRIPT.md)
