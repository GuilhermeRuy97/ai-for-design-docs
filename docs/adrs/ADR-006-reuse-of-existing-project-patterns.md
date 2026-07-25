# ADR-006 — Maximum reuse of existing project patterns for the webhooks module

## Status

**Accepted** — decided in the technical meeting recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md), `[09:30] Larissa`.

- **Deciders:** Larissa (Tech Lead), Bruno (Mid-level Engineer, Orders), Diego (Senior Engineer, Platform), Sofia (Security)
- **Related:** [ADR-001](ADR-001-outbox-pattern-in-mysql.md), [ADR-002](ADR-002-separate-worker-process-with-polling.md), [ADR-003](ADR-003-retry-policy-with-backoff-and-dlq.md), [ADR-004](ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md)

## Context

The webhooks feature is the first genuinely new subsystem added to the Order Management System since it went to production. It introduces things the codebase has never had: outbound HTTP, background processing, and a second runtime process. That combination makes it tempting to treat it as a greenfield component with its own conventions.

The existing codebase, however, has a consistent and enforced structure, which Bruno summarised in the meeting (`[09:27] Bruno`). The question put to the team was whether the webhooks module should follow it.

## Decision

**The webhooks feature is built as an ordinary module of this codebase, reusing existing patterns wherever they exist.** Larissa recorded it as: maximum reuse of what already exists — `AppError`, Pino, the error middleware, the module pattern, the Zod schema pattern, and the error-code pattern; webhook becomes a module like the others (`[09:30] Larissa`).

Concretely, the module reuses the following, each of which exists in the repository today:

| Existing asset | Path | How webhooks uses it |
| --- | --- | --- |
| Module layout | `src/modules/<domain>/` — controller, service, repository, routes, schemas | A new `src/modules/webhooks/` folder with the same five-file structure (`[09:27] Bruno`) |
| Base error class | `src/shared/errors/app-error.ts` | `AppError(message, statusCode, errorCode, details)` is the base for all webhook errors (`[09:28] Bruno`) |
| Domain error subclasses | `src/shared/errors/http-errors.ts` | Follows the precedent of `InsufficientStockError` and `InvalidStatusTransitionError`, which pair a subclass with a string code such as `INSUFFICIENT_STOCK` and `INVALID_STATUS_TRANSITION` (`[09:28] Bruno`) |
| Centralised error handling | `src/middlewares/error.middleware.ts` | Already serialises `AppError`, `ZodError`, and Prisma `P2002`/`P2025` into `{ error: { code, message, details? } }`. It will catch webhook errors **without modification** (`[09:29] Bruno`) |
| Role guard | `src/middlewares/auth.middleware.ts` | `requireRole('ADMIN')` gates the DLQ replay endpoint (`[09:36] Larissa`) |
| Request validation | `src/middlewares/validate.middleware.ts` | Zod schemas per route, including the HTTPS-only URL rule (`[09:23] Sofia`) |
| Logger | `src/shared/logger/index.ts` | The existing Pino instance is used as-is; nothing new is introduced (`[09:29] Bruno`) |
| Process entry point | `src/server.ts` | `src/worker.ts` is added as a sibling entry point (`[09:11] Larissa`) |
| Data conventions | `prisma/schema.prisma` | UUID `@db.Char(36)` primary keys and `snake_case` table names via `@@map`, as every existing model does (`[09:51] Larissa`) |
| Transaction seam | `src/modules/orders/order.service.ts` | `changeStatus()` gains the outbox insert inside its existing `prisma.$transaction` (`[09:40] Bruno`) |

Two specifics follow from this decision:

- **All error codes in the module carry the `WEBHOOK_` prefix** (`[09:29] Larissa`). Bruno named `WEBHOOK_NOT_FOUND`, `WEBHOOK_INVALID_URL`, and `WEBHOOK_SECRET_REQUIRED` as examples (`[09:28] Bruno`); the complete matrix belongs in the FDD.
- **The worker instantiates its own `PrismaClient`.** A Prisma client is per process, so the worker points at the same database and the same `DATABASE_URL` but does not share the API's client instance (`[09:29] Diego` asking, `[09:30] Bruno` answering).

The worker's processing logic lives inside the module — proposed as `src/modules/webhooks/webhook.worker.ts` or `webhook.processor.ts` — while only the process bootstrap lives in `src/worker.ts` (`[09:28] Bruno`, `[09:28] Diego`).

The outbox insert is exposed as a function taking the active transaction client, `publishWebhookEvent(tx, order, fromStatus, toStatus)`, rather than injecting a webhook repository into `OrderService`. Diego endorsed this specifically as a pure function receiving the `tx` (`[09:41] Bruno`, `[09:41] Diego`).

## Alternatives Considered

### 1. Sharing the API's `PrismaClient` instance with the worker — *discussed in the meeting*

Rejected. Diego raised it directly as a shared-infrastructure question: the Prisma connection pool already exists, so does the worker open the same `PrismaClient` or a separate one (`[09:29] Diego`)? Bruno's answer was separate — a `PrismaClient` is per process, so a worker running as its own Node process (see [ADR-002](ADR-002-separate-worker-process-with-polling.md)) necessarily instantiates its own client. It points at the same database through the same `DATABASE_URL`, but the instance is new (`[09:30] Bruno`).

**Trade-off that killed it:** a single centrally-configured connection pool, paid for with a process model that does not actually permit it. The consequence we accept instead is that the worker contributes its own pool to the database's connection budget, which has to be sized for two processes rather than one.

### 2. A webhook-specific error hierarchy and response shape — *plausible, not debated*

Rejected. This was not posed as an alternative in the meeting; it is recorded here as the option Bruno's proposal implicitly rules out. Outbound delivery failures are genuinely different from the request-validation errors the existing hierarchy models, which is a real argument for a separate taxonomy. Bruno nonetheless chose to extend the existing pattern, observing that the centralised middleware then requires no changes at all (`[09:28] Bruno`, `[09:29] Bruno`).

**Trade-off that killed it:** a taxonomy tailored to delivery semantics, paid for with a second error contract on the public API and modifications to a middleware that currently works.

### 3. A standalone notifications service with its own conventions — *plausible, not debated*

Rejected. Also not debated under this heading; recorded as the broadest alternative to Larissa's decision at `[09:30]`. The reasoning that settled the analogous infrastructure question in [ADR-001](ADR-001-outbox-pattern-in-mysql.md) applies directly: the team is small, and a separately-conventioned component means a second set of error shapes, logging, and validation to maintain for a single feature (`[09:07] Diego`).

**Trade-off that killed it:** freedom to design the module from scratch, paid for with divergent conventions in a codebase of five otherwise-identical modules.

## Consequences

### Positive

- `src/middlewares/error.middleware.ts` needs **no changes** — webhook errors are serialised correctly the moment they extend `AppError` (`[09:29] Bruno`).
- API consumers see one consistent error envelope across every module, and the `WEBHOOK_` prefix makes the module's failures immediately identifiable (`[09:29] Larissa`).
- No new libraries or logging infrastructure are introduced; Pino is already project-wide (`[09:29] Bruno`).
- Any engineer who knows one existing module can navigate the webhooks module immediately.
- The reused `requireRole` guard means the ADMIN restriction on DLQ replay is enforced by code already in production (`[09:36] Larissa`).

### Negative

- The module inherits the codebase's manual dependency wiring: every new repository, service, and controller must be constructed by hand in `buildControllers()` in `src/app.ts` and registered in `src/routes/index.ts`. There is no DI container to absorb that.
- Delivery-failure semantics have to be expressed in an error hierarchy designed for synchronous HTTP request handling, which is not a natural fit for asynchronous worker failures.
- `OrderService.changeStatus()` — currently self-contained — acquires a dependency on the webhooks module, coupling the core order lifecycle to a newer subsystem (`[09:40] Bruno`, see [ADR-001](ADR-001-outbox-pattern-in-mysql.md)).
- Reusing the existing patterns constrains future extraction: if webhooks ever needs to become a separate service, the shared error classes and logger become the seams that have to be cut.

### Explicit trade-off

We accept **fitting asynchronous delivery semantics into patterns designed for synchronous request handling, and coupling `OrderService` to the webhooks module** in exchange for **zero new conventions, no changes to existing middleware, and a codebase that stays uniform**.
