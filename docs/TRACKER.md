# Traceability Tracker

Cross-reference mapping every item recorded in this documentation package to its origin — either the technical meeting in [`TRANSCRIPT.md`](../TRANSCRIPT.md) or a file in the application source code.

**How to read it.** `Source = TRANSCRIPT` rows cite the timestamp and speaker of the statement that established the item. `Source = CODE` rows cite the file that establishes it. An item with no fillable Location has no identifiable origin and does not belong in the documentation.

**Derived items.** A small number of items are marked **`DERIVED`** in the Content column. These are not stated verbatim in the meeting; they are the minimum consequence of a rule that *was* decided, and the Location column cites the decision they follow from. They are flagged rather than hidden so a reviewer can challenge them.

**Coverage:** 223 rows — PRD 65, RFC 24, FDD 83, ADRs 51.

---

## PRD — `docs/PRD.md`

| ID | Document | Type | Content (summary) | Source | Location |
| --- | --- | --- | --- | --- | --- |
| PRD-CTX-01 | docs/PRD.md | Context | Outbound-only webhooks; customers receive, never send | TRANSCRIPT | `[09:02] Marcos` |
| PRD-CTX-02 | docs/PRD.md | Context | Three B2B customers requested the feature: Atlas, MaxDistribution, Nova Cargo | TRANSCRIPT | `[09:00] Marcos` |
| PRD-PRB-01 | docs/PRD.md | Problem | Customers poll `GET /orders`, making integration slow and expensive | TRANSCRIPT | `[09:00] Marcos` |
| PRD-PRB-02 | docs/PRD.md | Problem | Atlas may migrate to a competitor if not delivered by end of quarter | TRANSCRIPT | `[09:00] Marcos` |
| PRD-PRB-03 | docs/PRD.md | Constraint | System has no notification, event, queue or webhook mechanism today | CODE | `src/app.ts` |
| PRD-US-01 | docs/PRD.md | Use scenario | Replace polling with push notifications | TRANSCRIPT | `[09:00] Marcos` |
| PRD-US-02 | docs/PRD.md | Use scenario | Subscribe selectively, e.g. only SHIPPED and DELIVERED | TRANSCRIPT | `[09:33] Marcos` |
| PRD-US-03 | docs/PRD.md | Use scenario | Survive a two-hour planned maintenance outage | TRANSCRIPT | `[09:16] Diego` |
| PRD-US-04 | docs/PRD.md | Use scenario | Diagnose a suspected missed notification via delivery history | TRANSCRIPT | `[09:34] Marcos` |
| PRD-US-05 | docs/PRD.md | Use scenario | Rotate a secret leaked in the customer's own logs | TRANSCRIPT | `[09:22] Diego` |
| PRD-US-06 | docs/PRD.md | Use scenario | Administrator replays a permanently failed notification | TRANSCRIPT | `[09:35] Diego` |
| PRD-GOAL-01 | docs/PRD.md | Goal + metric | Delivery latency under 10 seconds — quantitative target | TRANSCRIPT | `[09:02] Marcos` |
| PRD-GOAL-02 | docs/PRD.md | Goal + metric | Onboard 3 of 3 requesting customers by end of November | TRANSCRIPT | `[09:45] Marcos` |
| PRD-GOAL-03 | docs/PRD.md | Goal | Retain Atlas Commercial | TRANSCRIPT | `[09:00] Marcos` |
| PRD-GOAL-04 | docs/PRD.md | Goal | Reduce polling volume — **no numeric target was set in the meeting** | TRANSCRIPT | `[09:00] Marcos` |
| PRD-GOAL-05 | docs/PRD.md | Goal | Lose no event to transient outage — **no target set**; retry absorbs ~15h | TRANSCRIPT | `[09:17] Diego` |
| PRD-FR-01 | docs/PRD.md | Functional Requirement | Register endpoint with HTTPS URL + statuses; secret returned once at creation | TRANSCRIPT | `[09:31] Marcos` |
| PRD-FR-02 | docs/PRD.md | Functional Requirement | List a customer's registered endpoints | TRANSCRIPT | `[09:33] Bruno` |
| PRD-FR-03 | docs/PRD.md | Functional Requirement | Update an existing registration | TRANSCRIPT | `[09:33] Bruno` |
| PRD-FR-04 | docs/PRD.md | Functional Requirement | Delete a registration | TRANSCRIPT | `[09:33] Bruno` |
| PRD-FR-05 | docs/PRD.md | Functional Requirement | Per-endpoint status subscription, filtered at record time | TRANSCRIPT | `[09:34] Bruno` |
| PRD-FR-06 | docs/PRD.md | Functional Requirement | Every status change notifies each subscribed endpoint automatically | TRANSCRIPT | `[09:06] Diego` |
| PRD-FR-07 | docs/PRD.md | Functional Requirement | Every delivery is signed for origin and integrity verification | TRANSCRIPT | `[09:19] Sofia` |
| PRD-FR-08 | docs/PRD.md | Functional Requirement | Secret rotation with 24-hour parallel validity | TRANSCRIPT | `[09:21] Sofia` |
| PRD-FR-09 | docs/PRD.md | Functional Requirement | Automatic retry of failed deliveries | TRANSCRIPT | `[09:15] Diego` |
| PRD-FR-10 | docs/PRD.md | Functional Requirement | Permanently failed notifications preserved with payload and reason | TRANSCRIPT | `[09:18] Diego` |
| PRD-FR-11 | docs/PRD.md | Functional Requirement | ADMIN-only replay of failed notifications, with audit of who replayed | TRANSCRIPT | `[09:36] Sofia` |
| PRD-FR-12 | docs/PRD.md | Functional Requirement | Delivery history: outcome, payload, response, response time | TRANSCRIPT | `[09:34] Marcos` |
| PRD-FR-13 | docs/PRD.md | Functional Requirement | Unique event identifier, stable across retries, for deduplication | TRANSCRIPT | `[09:25] Diego` |
| PRD-FR-14 | docs/PRD.md | Constraint | Configuration CRUD open to any authenticated role this phase | TRANSCRIPT | `[09:37] Sofia` |
| PRD-NFR-01 | docs/PRD.md | Non-Functional Requirement | Perceived latency under 10 seconds | TRANSCRIPT | `[09:02] Marcos` |
| PRD-NFR-02 | docs/PRD.md | Non-Functional Requirement | 2-second detection interval | TRANSCRIPT | `[09:09] Diego` |
| PRD-NFR-03 | docs/PRD.md | Non-Functional Requirement | 10-second delivery timeout | TRANSCRIPT | `[09:42] Diego` |
| PRD-NFR-04 | docs/PRD.md | Non-Functional Requirement | 5 attempts at 1m/5m/30m/2h/12h | TRANSCRIPT | `[09:17] Diego` |
| PRD-NFR-05 | docs/PRD.md | Non-Functional Requirement | HTTPS only; `http` rejected at registration | TRANSCRIPT | `[09:23] Sofia` |
| PRD-NFR-06 | docs/PRD.md | Non-Functional Requirement | HMAC-SHA256 with unique secret per endpoint | TRANSCRIPT | `[09:20] Sofia` |
| PRD-NFR-07 | docs/PRD.md | Non-Functional Requirement | 64KB payload ceiling; error, never truncate | TRANSCRIPT | `[09:24] Larissa` |
| PRD-NFR-08 | docs/PRD.md | Non-Functional Requirement | At-least-once delivery guarantee | TRANSCRIPT | `[09:26] Larissa` |
| PRD-NFR-09 | docs/PRD.md | Constraint | Ordering per order only, single worker; not a global guarantee | TRANSCRIPT | `[09:13] Larissa` |
| PRD-NFR-10 | docs/PRD.md | Non-Functional Requirement | Event recorded if and only if the status change commits | TRANSCRIPT | `[09:40] Bruno` |
| PRD-NFR-11 | docs/PRD.md | Constraint | No new production infrastructure | TRANSCRIPT | `[09:07] Diego` |
| PRD-NFR-12 | docs/PRD.md | Constraint | Reuse existing module, error, validation, logging patterns | TRANSCRIPT | `[09:30] Larissa` |
| PRD-NFR-13 | docs/PRD.md | Constraint | Minimum 2 business days security review before deploy | TRANSCRIPT | `[09:46] Sofia` |
| PRD-OUT-01 | docs/PRD.md | Out of scope | Email alerting on repeated failure — deferred to future phase | TRANSCRIPT | `[09:37] Larissa` |
| PRD-OUT-02 | docs/PRD.md | Out of scope | Customer-facing visual dashboard — separate frontend project | TRANSCRIPT | `[09:40] Larissa` |
| PRD-OUT-03 | docs/PRD.md | Out of scope | Inbound webhooks (customer → OMS) | TRANSCRIPT | `[09:02] Marcos` |
| PRD-OUT-04 | docs/PRD.md | Out of scope | Outbound rate limiting per customer | TRANSCRIPT | `[09:39] Larissa` |
| PRD-OUT-05 | docs/PRD.md | Out of scope | Archival of delivered events after ~30 days | TRANSCRIPT | `[09:08] Diego` |
| PRD-OUT-06 | docs/PRD.md | Out of scope | Horizontal scaling to multiple workers | TRANSCRIPT | `[09:13] Diego` |
| PRD-OUT-07 | docs/PRD.md | Out of scope | Exactly-once delivery | TRANSCRIPT | `[09:25] Diego` |
| PRD-DEP-01 | docs/PRD.md | Dependency | Hooks into the existing order status change flow | CODE | `src/modules/orders/order.service.ts` |
| PRD-DEP-02 | docs/PRD.md | Dependency | Reuses existing authentication and role model | CODE | `src/middlewares/auth.middleware.ts` |
| PRD-DEP-03 | docs/PRD.md | Dependency | External: customers must implement verification and deduplication | TRANSCRIPT | `[09:25] Sofia` |
| PRD-DEP-04 | docs/PRD.md | Dependency | Organizational: developer portal documentation owned by Marcos | TRANSCRIPT | `[09:26] Marcos` |
| PRD-DEP-05 | docs/PRD.md | Dependency | Organizational: security review is a release gate | TRANSCRIPT | `[09:46] Sofia` |
| PRD-RISK-01 | docs/PRD.md | Risk | Atlas migrates if the deadline is missed — Medium / High | TRANSCRIPT | `[09:00] Marcos` |
| PRD-RISK-02 | docs/PRD.md | Risk | Customer ignores event id and double-processes — Medium / Medium | TRANSCRIPT | `[09:25] Sofia` |
| PRD-RISK-03 | docs/PRD.md | Risk | Broken integration unnoticed; no proactive alerting — Medium / Medium | TRANSCRIPT | `[09:37] Larissa` |
| PRD-RISK-04 | docs/PRD.md | Risk | Signing secret leaks — Low / High | TRANSCRIPT | `[09:22] Diego` |
| PRD-RISK-05 | docs/PRD.md | Risk | Event write failure blocks a legitimate status change — Low / High | TRANSCRIPT | `[09:41] Diego` |
| PRD-RISK-06 | docs/PRD.md | Risk | Timeline slip compresses the security review — Medium / High | TRANSCRIPT | `[09:47] Larissa` |
| PRD-TEST-01 | docs/PRD.md | Constraint | Tests use Vitest + Supertest against a real MySQL, no DB mocking | CODE | `tests/setup.ts` |
| PRD-TEST-02 | docs/PRD.md | Decision | End-to-end tests scoped into the integration sprint | TRANSCRIPT | `[09:46] Larissa` |
| PRD-TEST-03 | docs/PRD.md | Decision | Design review with Bruno and Diego before coding begins | TRANSCRIPT | `[09:50] Larissa` |
| PRD-TIME-01 | docs/PRD.md | Constraint | Three sprints including security review | TRANSCRIPT | `[09:47] Larissa` |

## RFC — `docs/RFC.md`

| ID | Document | Type | Content (summary) | Source | Location |
| --- | --- | --- | --- | --- | --- |
| RFC-META-01 | docs/RFC.md | Constraint | Larissa authors the design doc; participants are reviewers | TRANSCRIPT | `[09:50] Larissa` |
| RFC-CTX-01 | docs/RFC.md | Context | Customers treat under 10 seconds as real time | TRANSCRIPT | `[09:02] Marcos` |
| RFC-CTX-02 | docs/RFC.md | Context | `changeStatus` transaction is the only correct emission point | CODE | `src/modules/orders/order.service.ts` |
| RFC-CTX-03 | docs/RFC.md | Context | Transition validity enforced by an explicit state machine | CODE | `src/modules/orders/order.status.ts` |
| RFC-PROP-01 | docs/RFC.md | Decision | Outbox row written inside the status-change transaction | TRANSCRIPT | `[09:06] Diego` |
| RFC-PROP-02 | docs/RFC.md | Decision | Separate worker process polling every 2 seconds | TRANSCRIPT | `[09:11] Diego` |
| RFC-PROP-03 | docs/RFC.md | Decision | HMAC-SHA256 signing with per-endpoint secret | TRANSCRIPT | `[09:22] Sofia` |
| RFC-PROP-04 | docs/RFC.md | Decision | 5 retries then dead-letter table, ADMIN replay | TRANSCRIPT | `[09:18] Diego` |
| RFC-PROP-05 | docs/RFC.md | Decision | Configuration CRUD with per-endpoint status filter | TRANSCRIPT | `[09:33] Bruno` |
| RFC-PROP-06 | docs/RFC.md | Decision | One outbox row per subscribing endpoint | TRANSCRIPT | `[09:34] Bruno` |
| RFC-GUAR-01 | docs/RFC.md | Constraint | At-least-once; customers dedupe on `X-Event-Id` | TRANSCRIPT | `[09:25] Diego` |
| RFC-GUAR-02 | docs/RFC.md | Constraint | Ordering per order id, single worker only | TRANSCRIPT | `[09:13] Larissa` |
| RFC-GUAR-03 | docs/RFC.md | Constraint | Customers never requested global ordering | TRANSCRIPT | `[09:14] Marcos` |
| RFC-GUAR-04 | docs/RFC.md | Decision | Payload snapshotted at insert time | TRANSCRIPT | `[09:52] Larissa` |
| RFC-ALT-01 | docs/RFC.md | Trade-off | Synchronous HTTP in transaction — rejected: stalls unrelated orders | TRANSCRIPT | `[09:04] Bruno` |
| RFC-ALT-02 | docs/RFC.md | Trade-off | Redis Streams — rejected: new infra, overengineering for a small team | TRANSCRIPT | `[09:07] Diego` |
| RFC-ALT-03 | docs/RFC.md | Trade-off | DB triggers — rejected: MySQL cannot notify an external process | TRANSCRIPT | `[09:09] Diego` |
| RFC-ALT-04 | docs/RFC.md | Trade-off | Exactly-once — rejected: two-sided coordination, disproportionate | TRANSCRIPT | `[09:25] Diego` |
| RFC-OQ-01 | docs/RFC.md | Open question | Outbound rate limiting — observe and decide later | TRANSCRIPT | `[09:39] Diego` |
| RFC-OQ-02 | docs/RFC.md | Open question | Authorization hardening on configuration CRUD | TRANSCRIPT | `[09:37] Sofia` |
| RFC-OQ-03 | docs/RFC.md | Open question | Scaling beyond one worker; partition or pessimistic lock | TRANSCRIPT | `[09:13] Diego` |
| RFC-OQ-04 | docs/RFC.md | Open question | Outbox retention for delivered rows | TRANSCRIPT | `[09:08] Diego` |
| RFC-IMP-01 | docs/RFC.md | Constraint | `publishWebhookEvent(tx, ...)` as a pure function receiving the tx | TRANSCRIPT | `[09:41] Bruno` |
| RFC-IMP-02 | docs/RFC.md | Constraint | Error middleware requires no modification | CODE | `src/middlewares/error.middleware.ts` |

## FDD — `docs/FDD.md`

| ID | Document | Type | Content (summary) | Source | Location |
| --- | --- | --- | --- | --- | --- |
| FDD-CTX-01 | docs/FDD.md | Context | `changeStatus` transaction: validate, adjust stock, update, append history | CODE | `src/modules/orders/order.service.ts` |
| FDD-CTX-02 | docs/FDD.md | Context | Transition table and stock-change predicates | CODE | `src/modules/orders/order.status.ts` |
| FDD-TG-01 | docs/FDD.md | Technical goal | Emit atomically with the status change | TRANSCRIPT | `[09:06] Diego` |
| FDD-TG-02 | docs/FDD.md | Technical goal | Deliver in under 10 seconds on the happy path | TRANSCRIPT | `[09:09] Diego` |
| FDD-TG-03 | docs/FDD.md | Technical goal | Survive ~15 hours of customer downtime | TRANSCRIPT | `[09:17] Diego` |
| FDD-TG-04 | docs/FDD.md | Technical goal | Customer can verify origin and integrity | TRANSCRIPT | `[09:20] Sofia` |
| FDD-TG-05 | docs/FDD.md | Technical goal | Duplicates detectable by the customer | TRANSCRIPT | `[09:25] Diego` |
| FDD-TG-06 | docs/FDD.md | Technical goal | No new infrastructure, no new runtime dependency | TRANSCRIPT | `[09:07] Diego` |
| FDD-TG-07 | docs/FDD.md | Technical goal | Zero modification to existing middleware | TRANSCRIPT | `[09:29] Bruno` |
| FDD-DATA-01 | docs/FDD.md | Decision | `webhook_endpoints`: url, secret, customer, active flag | TRANSCRIPT | `[09:21] Bruno` |
| FDD-DATA-02 | docs/FDD.md | Decision | `webhook_outbox` with status and created_at indexes | TRANSCRIPT | `[09:08] Diego` |
| FDD-DATA-03 | docs/FDD.md | Decision | Status values: pending, processing, failed, delivered | TRANSCRIPT | `[09:08] Diego` |
| FDD-DATA-04 | docs/FDD.md | Decision | `webhook_dead_letter`: payload, failure reason, timestamp | TRANSCRIPT | `[09:18] Diego` |
| FDD-DATA-05 | docs/FDD.md | Decision | `webhook_deliveries` backing customer-visible history | TRANSCRIPT | `[09:34] Marcos` |
| FDD-DATA-06 | docs/FDD.md | Decision | UUID primary keys, following project convention | TRANSCRIPT | `[09:51] Larissa` |
| FDD-DATA-07 | docs/FDD.md | Constraint | `@db.Char(36)` UUIDs and `@@map` snake_case naming | CODE | `prisma/schema.prisma` |
| FDD-DATA-08 | docs/FDD.md | Decision | Dual-secret fields implement the 24h rotation grace | TRANSCRIPT | `[09:21] Sofia` |
| FDD-DATA-09 | docs/FDD.md | Decision | Replay audit fields record who replayed and when | TRANSCRIPT | `[09:36] Sofia` |
| FDD-FLOW-01 | docs/FDD.md | Decision | Filter on insert; no row if no endpoint subscribes | TRANSCRIPT | `[09:34] Bruno` |
| FDD-FLOW-02 | docs/FDD.md | Decision | One outbox row per subscribing endpoint | TRANSCRIPT | `[09:44] Sofia` |
| FDD-FLOW-03 | docs/FDD.md | Constraint | Insert failure rolls back the whole transaction | TRANSCRIPT | `[09:41] Diego` |
| FDD-FLOW-04 | docs/FDD.md | Decision | `publishWebhookEvent(tx, ...)` receives the active tx client | TRANSCRIPT | `[09:41] Bruno` |
| FDD-FLOW-05 | docs/FDD.md | Decision | Worker polls oldest-first by created_at | TRANSCRIPT | `[09:09] Diego` |
| FDD-FLOW-06 | docs/FDD.md | Constraint | Per-order ordering derives from single-worker created_at order | TRANSCRIPT | `[09:12] Diego` |
| FDD-FLOW-07 | docs/FDD.md | Decision | **DERIVED** — `pending → processing` claim prevents double-send | TRANSCRIPT | `[09:08] Diego` |
| FDD-FLOW-08 | docs/FDD.md | Decision | **DERIVED** — success is 2xx only; anything else retries | TRANSCRIPT | `[09:42] Diego` |
| FDD-FLOW-09 | docs/FDD.md | Constraint | Node 20 global `fetch`; no HTTP dependency added | CODE | `package.json` |
| FDD-FLOW-10 | docs/FDD.md | Decision | 10-second timeout per attempt | TRANSCRIPT | `[09:42] Diego` |
| FDD-RETRY-01 | docs/FDD.md | Decision | 5 attempts at 1m/5m/30m/2h/12h | TRANSCRIPT | `[09:17] Diego` |
| FDD-RETRY-02 | docs/FDD.md | Constraint | Total window ~15 hours from first failure to last attempt | TRANSCRIPT | `[09:17] Diego` |
| FDD-DLQ-01 | docs/FDD.md | Decision | Dead-letter keeps the outbox clean to read | TRANSCRIPT | `[09:18] Diego` |
| FDD-DLQ-02 | docs/FDD.md | Decision | Manual replay endpoint re-inserts as pending | TRANSCRIPT | `[09:18] Diego` |
| FDD-DLQ-03 | docs/FDD.md | Constraint | Replayed event keeps its original event id | TRANSCRIPT | `[09:25] Diego` |
| FDD-CONTRACT-01 | docs/FDD.md | Contract | `POST /webhooks` — register; secret returned once | TRANSCRIPT | `[09:31] Marcos` |
| FDD-CONTRACT-02 | docs/FDD.md | Contract | `customerId` in the body, **not** from the JWT | TRANSCRIPT | `[09:32] Larissa` |
| FDD-CONTRACT-03 | docs/FDD.md | Contract | `GET /webhooks` — list a customer's endpoints | TRANSCRIPT | `[09:33] Bruno` |
| FDD-CONTRACT-04 | docs/FDD.md | Contract | Pagination envelope reuses the existing helper | CODE | `src/shared/http/response.ts` |
| FDD-CONTRACT-05 | docs/FDD.md | Contract | `PATCH /webhooks/:id` — update | TRANSCRIPT | `[09:33] Bruno` |
| FDD-CONTRACT-06 | docs/FDD.md | Contract | `DELETE /webhooks/:id` — remove | TRANSCRIPT | `[09:33] Bruno` |
| FDD-CONTRACT-07 | docs/FDD.md | Contract | `POST /webhooks/:id/rotate-secret` — 24h grace | TRANSCRIPT | `[09:21] Sofia` |
| FDD-CONTRACT-08 | docs/FDD.md | Contract | `GET /webhooks/:id/deliveries` — last 100 attempts | TRANSCRIPT | `[09:34] Marcos` |
| FDD-CONTRACT-09 | docs/FDD.md | Contract | `POST /admin/webhooks/dead-letter/:id/replay` — ADMIN only | TRANSCRIPT | `[09:35] Diego` |
| FDD-CONTRACT-10 | docs/FDD.md | Contract | Outbound headers: `X-Event-Id`, `X-Signature`, `X-Timestamp`, `Content-Type` | TRANSCRIPT | `[09:44] Diego` |
| FDD-CONTRACT-11 | docs/FDD.md | Contract | `X-Webhook-Id` header added on Sofia's suggestion | TRANSCRIPT | `[09:44] Sofia` |
| FDD-CONTRACT-12 | docs/FDD.md | Contract | Payload fields: event_id, event_type, timestamp, order and status fields | TRANSCRIPT | `[09:43] Diego` |
| FDD-CONTRACT-13 | docs/FDD.md | Contract | Items excluded; customer calls `GET /orders/:id` for detail | TRANSCRIPT | `[09:43] Diego` |
| FDD-CONTRACT-14 | docs/FDD.md | Constraint | Routes mount under the existing `/api/v1` prefix | CODE | `src/app.ts` |
| FDD-ERR-01 | docs/FDD.md | Error | `WEBHOOK_NOT_FOUND` | TRANSCRIPT | `[09:28] Bruno` |
| FDD-ERR-02 | docs/FDD.md | Error | `WEBHOOK_INVALID_URL` — malformed or non-HTTPS | TRANSCRIPT | `[09:28] Bruno` |
| FDD-ERR-03 | docs/FDD.md | Error | `WEBHOOK_SECRET_REQUIRED` | TRANSCRIPT | `[09:28] Bruno` |
| FDD-ERR-04 | docs/FDD.md | Error | **DERIVED** — `WEBHOOK_INVALID_STATUS_FILTER` from the status-filter rule | TRANSCRIPT | `[09:33] Marcos` |
| FDD-ERR-05 | docs/FDD.md | Error | **DERIVED** — `WEBHOOK_PAYLOAD_TOO_LARGE` from the 64KB ceiling | TRANSCRIPT | `[09:24] Larissa` |
| FDD-ERR-06 | docs/FDD.md | Error | **DERIVED** — `WEBHOOK_DELIVERY_TIMEOUT` from the 10s timeout | TRANSCRIPT | `[09:42] Diego` |
| FDD-ERR-07 | docs/FDD.md | Error | **DERIVED** — `WEBHOOK_DEAD_LETTER_NOT_FOUND` from replay semantics | TRANSCRIPT | `[09:35] Diego` |
| FDD-ERR-08 | docs/FDD.md | Error | **DERIVED** — `WEBHOOK_ALREADY_REPLAYED` from replay semantics | TRANSCRIPT | `[09:18] Diego` |
| FDD-ERR-09 | docs/FDD.md | Constraint | `WEBHOOK_` prefix on all module error codes | TRANSCRIPT | `[09:29] Larissa` |
| FDD-ERR-10 | docs/FDD.md | Constraint | Codes follow the `AppError(message, status, code, details)` shape | CODE | `src/shared/errors/app-error.ts` |
| FDD-ERR-11 | docs/FDD.md | Constraint | Precedent classes `InsufficientStockError`, `InvalidStatusTransitionError` | CODE | `src/shared/errors/http-errors.ts` |
| FDD-ERR-12 | docs/FDD.md | Constraint | Envelope `{ error: { code, message, details? } }` emitted centrally | CODE | `src/middlewares/error.middleware.ts` |
| FDD-RES-01 | docs/FDD.md | Resilience | Bounded batch per poll limits burst on backlog — **DERIVED** | TRANSCRIPT | `[09:08] Diego` |
| FDD-RES-02 | docs/FDD.md | Resilience | Worker isolation: API restarts do not interrupt delivery | TRANSCRIPT | `[09:11] Diego` |
| FDD-RES-03 | docs/FDD.md | Resilience | No fallback channel by design; email deferred | TRANSCRIPT | `[09:37] Larissa` |
| FDD-OBS-01 | docs/FDD.md | Observability | Existing Pino logger reused unchanged | CODE | `src/shared/logger/index.ts` |
| FDD-OBS-02 | docs/FDD.md | Observability | Secrets and signatures must be added to the redaction list | TRANSCRIPT | `[09:22] Diego` |
| FDD-OBS-03 | docs/FDD.md | Observability | Request id correlation already provided by request logger | CODE | `src/middlewares/request-logger.middleware.ts` |
| FDD-OBS-04 | docs/FDD.md | Observability | `event_id` is the tracing correlation key across all stages | TRANSCRIPT | `[09:25] Diego` |
| FDD-OBS-05 | docs/FDD.md | Constraint | No metrics backend and no tracer exist in the project today | CODE | `package.json` |
| FDD-INT-01 | docs/FDD.md | Integration | `changeStatus` gains the publish call inside its transaction | CODE | `src/modules/orders/order.service.ts` |
| FDD-INT-02 | docs/FDD.md | Integration | New `WEBHOOK_*` subclasses added alongside existing ones | CODE | `src/shared/errors/http-errors.ts` |
| FDD-INT-03 | docs/FDD.md | Integration | Error middleware unchanged | CODE | `src/middlewares/error.middleware.ts` |
| FDD-INT-04 | docs/FDD.md | Integration | `authenticate` and `requireRole('ADMIN')` reused unmodified | CODE | `src/middlewares/auth.middleware.ts` |
| FDD-INT-05 | docs/FDD.md | Integration | Manual DI chain added to `buildControllers()` | CODE | `src/app.ts` |
| FDD-INT-06 | docs/FDD.md | Integration | Router mounted alongside the existing five | CODE | `src/routes/index.ts` |
| FDD-INT-07 | docs/FDD.md | Integration | Four new models added; no existing model altered | CODE | `prisma/schema.prisma` |
| FDD-INT-08 | docs/FDD.md | Integration | Redaction list extended for secrets | CODE | `src/shared/logger/index.ts` |
| FDD-INT-09 | docs/FDD.md | Integration | Zod schemas plug into the existing `validate()` middleware | CODE | `src/middlewares/validate.middleware.ts` |
| FDD-INT-10 | docs/FDD.md | Integration | Worker uses `createPrismaClient()` factory, not the singleton | CODE | `src/config/database.ts` |
| FDD-INT-11 | docs/FDD.md | Integration | Worker is a separate PrismaClient because a client is per process | TRANSCRIPT | `[09:30] Bruno` |
| FDD-INT-12 | docs/FDD.md | Integration | `src/worker.ts` mirrors the existing entry point shape | CODE | `src/server.ts` |
| FDD-INT-13 | docs/FDD.md | Integration | New `npm run worker` script | TRANSCRIPT | `[09:11] Larissa` |
| FDD-INT-14 | docs/FDD.md | Integration | Module folder `src/modules/webhooks/` with the standard five files | TRANSCRIPT | `[09:27] Bruno` |
| FDD-INT-15 | docs/FDD.md | Integration | Worker logic inside the module as `webhook.worker.ts` | TRANSCRIPT | `[09:28] Bruno` |
| FDD-TEST-01 | docs/FDD.md | Constraint | Integration tests against real MySQL with table truncation | CODE | `tests/setup.ts` |

## ADRs — `docs/adrs/`

| ID | Document | Type | Content (summary) | Source | Location |
| --- | --- | --- | --- | --- | --- |
| ADR-001 | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Decision | Outbox in MySQL, written in the status-change transaction | TRANSCRIPT | `[09:08] Larissa` |
| ADR-001-CTX | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Context | Outbox guarantees event exists iff transaction commits | TRANSCRIPT | `[09:06] Diego` |
| ADR-001-ALT-01 | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Trade-off | Synchronous HTTP rejected: heavy transaction, slow customers stall orders | TRANSCRIPT | `[09:04] Bruno` |
| ADR-001-ALT-02 | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Trade-off | Redis Streams rejected: new infra, overengineering for a small team | TRANSCRIPT | `[09:07] Diego` |
| ADR-001-CON-01 | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Consequence | Indexed status + created_at keeps worker reads cheap | TRANSCRIPT | `[09:08] Diego` |
| ADR-001-CON-02 | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Consequence | Unbounded table growth; archival out of scope | TRANSCRIPT | `[09:08] Diego` |
| ADR-001-CON-03 | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Consequence | Insert failure can block a legitimate status change | TRANSCRIPT | `[09:40] Bruno` |
| ADR-001-CODE | docs/adrs/ADR-001-outbox-pattern-in-mysql.md | Constraint | Integration point is the existing `$transaction` in `changeStatus` | CODE | `src/modules/orders/order.service.ts` |
| ADR-002 | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Decision | Separate worker process, 2-second polling | TRANSCRIPT | `[09:10] Larissa` |
| ADR-002-CTX | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Context | Worker must not live inside the API process | TRANSCRIPT | `[09:11] Diego` |
| ADR-002-ALT-01 | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Trade-off | DB triggers rejected: MySQL has no LISTEN/NOTIFY equivalent | TRANSCRIPT | `[09:09] Diego` |
| ADR-002-ALT-02 | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Trade-off | Worker inside API rejected: restart kills delivery | TRANSCRIPT | `[09:11] Diego` |
| ADR-002-ALT-03 | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Trade-off | Multiple workers deferred: breaks per-order ordering | TRANSCRIPT | `[09:13] Diego` |
| ADR-002-CON-01 | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Consequence | 2-second worst-case latency accepted | TRANSCRIPT | `[09:10] Larissa` |
| ADR-002-CON-02 | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Consequence | Ordering is a limitation, not a guarantee | TRANSCRIPT | `[09:13] Larissa` |
| ADR-002-CODE | docs/adrs/ADR-002-separate-worker-process-with-polling.md | Constraint | New entry point mirrors the existing server bootstrap | CODE | `src/server.ts` |
| ADR-003 | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Decision | 5 attempts, 1m/5m/30m/2h/12h, then dead-letter table | TRANSCRIPT | `[09:17] Larissa` |
| ADR-003-ALT-01 | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Trade-off | 3 attempts rejected: 30-minute window too short for real outages | TRANSCRIPT | `[09:16] Diego` |
| ADR-003-ALT-02 | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Trade-off | Indefinite retry rejected: events hang forever if a customer vanishes | TRANSCRIPT | `[09:15] Diego` |
| ADR-003-ALT-03 | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Trade-off | `failed` flag in outbox rejected in favour of a separate table | TRANSCRIPT | `[09:18] Diego` |
| ADR-003-CON-01 | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Consequence | ~15h worst-case delivery accepted by product | TRANSCRIPT | `[09:17] Marcos` |
| ADR-003-CON-02 | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Consequence | DLQ recovery is manual; no proactive alerting this phase | TRANSCRIPT | `[09:37] Larissa` |
| ADR-003-CODE | docs/adrs/ADR-003-retry-policy-with-backoff-and-dlq.md | Constraint | Replay endpoint reuses the existing role guard | CODE | `src/middlewares/auth.middleware.ts` |
| ADR-004 | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Decision | HMAC-SHA256, secret per endpoint, 24h rotation grace | TRANSCRIPT | `[09:22] Sofia` |
| ADR-004-CTX | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Context | Customer must verify origin and detect tampering | TRANSCRIPT | `[09:19] Sofia` |
| ADR-004-ALT-01 | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Trade-off | Global platform secret rejected: one leak compromises everything | TRANSCRIPT | `[09:21] Sofia` |
| ADR-004-ALT-02 | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Trade-off | No-rotation rejected: no safe remediation path after a leak | TRANSCRIPT | `[09:21] Sofia` |
| ADR-004-CON-01 | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Consequence | Two secrets valid during the 24h window | TRANSCRIPT | `[09:21] Sofia` |
| ADR-004-CON-02 | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Consequence | Security review is a scheduling constraint on delivery | TRANSCRIPT | `[09:46] Sofia` |
| ADR-004-CODE | docs/adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md | Constraint | Existing logger redaction list must cover webhook secrets | CODE | `src/shared/logger/index.ts` |
| ADR-005 | docs/adrs/ADR-005-at-least-once-delivery-with-event-id.md | Decision | At-least-once with `X-Event-Id` for customer dedup | TRANSCRIPT | `[09:26] Larissa` |
| ADR-005-ALT-01 | docs/adrs/ADR-005-at-least-once-delivery-with-event-id.md | Trade-off | Exactly-once rejected: two-sided coordination, Stripe/GitHub precedent | TRANSCRIPT | `[09:25] Diego` |
| ADR-005-CON-01 | docs/adrs/ADR-005-at-least-once-delivery-with-event-id.md | Consequence | Dedup responsibility shifts to the customer | TRANSCRIPT | `[09:25] Sofia` |
| ADR-005-CON-02 | docs/adrs/ADR-005-at-least-once-delivery-with-event-id.md | Consequence | Requires prominent developer-portal documentation | TRANSCRIPT | `[09:26] Marcos` |
| ADR-005-CODE | docs/adrs/ADR-005-at-least-once-delivery-with-event-id.md | Constraint | UUID identifiers follow existing `@db.Char(36)` convention | CODE | `prisma/schema.prisma` |
| ADR-006 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Decision | Maximum reuse of existing project patterns | TRANSCRIPT | `[09:30] Larissa` |
| ADR-006-ALT-01 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Trade-off | Shared PrismaClient rejected: a client is per process | TRANSCRIPT | `[09:30] Bruno` |
| ADR-006-ALT-02 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Trade-off | Webhook-specific error hierarchy — plausible, not debated | TRANSCRIPT | `[09:29] Bruno` |
| ADR-006-ALT-03 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Trade-off | Standalone notifications service — plausible, not debated | TRANSCRIPT | `[09:07] Diego` |
| ADR-006-CODE-01 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Constraint | `AppError` base class shape | CODE | `src/shared/errors/app-error.ts` |
| ADR-006-CODE-02 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Constraint | Domain error subclass precedent | CODE | `src/shared/errors/http-errors.ts` |
| ADR-006-CODE-03 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Constraint | Centralised error serialisation, unchanged | CODE | `src/middlewares/error.middleware.ts` |
| ADR-006-CODE-04 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Constraint | Manual DI wiring in `buildControllers()` | CODE | `src/app.ts` |
| ADR-006-CODE-05 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Constraint | Zod validation middleware pattern | CODE | `src/middlewares/validate.middleware.ts` |
| ADR-006-CON-01 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Consequence | `WEBHOOK_` prefix on all module error codes | TRANSCRIPT | `[09:29] Larissa` |
| ADR-006-CON-02 | docs/adrs/ADR-006-reuse-of-existing-project-patterns.md | Consequence | `OrderService` becomes coupled to the webhooks module | TRANSCRIPT | `[09:40] Bruno` |
| ADR-007 | docs/adrs/ADR-007-rendered-payload-snapshot-at-insert.md | Decision | Rendered payload snapshotted at insert time | TRANSCRIPT | `[09:52] Larissa` |
| ADR-007-ALT-01 | docs/adrs/ADR-007-rendered-payload-snapshot-at-insert.md | Trade-off | Render at send time rejected: event would not reflect the moment of change | TRANSCRIPT | `[09:51] Bruno` |
| ADR-007-ALT-02 | docs/adrs/ADR-007-rendered-payload-snapshot-at-insert.md | Trade-off | Full detail with items rejected: keeps the payload lean | TRANSCRIPT | `[09:43] Diego` |
| ADR-007-CON-01 | docs/adrs/ADR-007-rendered-payload-snapshot-at-insert.md | Consequence | Byte-stable body across retries, enabling stable signatures | TRANSCRIPT | `[09:52] Diego` |
| ADR-007-CON-02 | docs/adrs/ADR-007-rendered-payload-snapshot-at-insert.md | Consequence | Storage duplicated per event; compounds outbox growth | TRANSCRIPT | `[09:08] Diego` |

---

## Coverage summary

| Metric | Value | Requirement |
| --- | --- | --- |
| Total rows | 223 | — |
| Rows with `Source = TRANSCRIPT` | 182 (81.6%) | ≥ 70% |
| Rows with `Source = CODE` | 41 | ≥ 5 |
| Distinct code files referenced | 17 | — |
| Items marked `DERIVED` | 8 | flagged explicitly |

Per document: PRD 65 rows (61 transcript / 4 code) · RFC 24 (21 / 3) · FDD 83 (59 / 24) · ADRs 51 (41 / 10).

Every `CODE` location is a path that exists in this repository. Every `TRANSCRIPT` location is a `[hh:mm] Speaker` pair verified against [`TRANSCRIPT.md`](../TRANSCRIPT.md).
