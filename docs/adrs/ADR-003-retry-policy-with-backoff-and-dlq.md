# ADR-003 — Retry with exponential backoff and a dedicated dead-letter table

## Status

**Accepted** — decided in the technical meeting recorded in [`TRANSCRIPT.md`](../../TRANSCRIPT.md), `[09:17] Larissa` (retry policy) and `[09:19] Larissa` (DLQ).

- **Deciders:** Larissa (Tech Lead), Diego (Senior Engineer, Platform), Bruno (Mid-level Engineer, Orders), Marcos (PM), Sofia (Security)
- **Related:** [ADR-001](ADR-001-outbox-pattern-in-mysql.md), [ADR-002](ADR-002-separate-worker-process-with-polling.md), [ADR-005](ADR-005-at-least-once-delivery-with-event-id.md)

## Context

Customer endpoints are outside our infrastructure and will be unavailable sometimes. The team has direct experience of a customer being down for two hours during planned maintenance (`[09:16] Diego`). The worker must therefore decide how many times to retry a failed delivery, how long to wait between attempts, and what to do with an event that never succeeds (`[09:14] Larissa`).

A delivery attempt counts as failed if the customer's endpoint does not respond within the HTTP timeout, set at 10 seconds (`[09:42] Diego`, `[09:42] Sofia`).

## Decision

**Exponential backoff, 5 attempts, then a dedicated dead-letter table.**

The retry schedule is **1 minute, 5 minutes, 30 minutes, 2 hours, 12 hours** — five attempts spanning almost 15 hours between the first failure and the last attempt (`[09:17] Diego`, `[09:17] Larissa`).

After the fifth failed attempt, the event is treated as a permanent failure and moved to a **separate `webhook_dead_letter` table**, storing the payload, the failure reason, and the timestamp (`[09:18] Diego`).

Dead-lettered events are **reprocessed manually** through an admin endpoint, `POST /admin/webhooks/dead-letter/:id/replay`, which puts the event back into the outbox with `pending` status (`[09:18] Diego`, `[09:35] Diego`). That endpoint requires the `ADMIN` role and reuses the existing `requireRole` middleware in `src/middlewares/auth.middleware.ts`; touching a notification delivery queue is not an operator-level action, and the replay must record who performed it for audit purposes (`[09:36] Sofia`, `[09:36] Larissa`).

## Alternatives Considered

### 1. Three attempts instead of five

Rejected. Bruno argued three would be more aggressive and simpler (`[09:16] Bruno`). Diego pushed back: with an aggressive schedule, three attempts exhaust the budget inside roughly 30 minutes, which would dead-letter every event of a customer having a normal morning outage. The team had already seen a customer down for two hours of planned maintenance (`[09:16] Diego`).

**Trade-off that killed it:** faster failure detection, paid for with dead-lettering events that would have succeeded on their own.

### 2. Indefinite retry with backoff

Rejected. Some designs retry forever with an ever-growing interval. Diego rejected it because an event can then hang in the system permanently if the customer simply disappears (`[09:15] Diego`).

**Trade-off that killed it:** eventual delivery in every recoverable case, paid for with unbounded queue growth and events that never reach a terminal state.

### 3. Marking failures in the outbox itself instead of a separate table

Rejected. Larissa raised the option of a `failed` status on the outbox row rather than a second table (`[09:17] Larissa`). Diego preferred a separate `webhook_dead_letter` table: it keeps the main outbox clean to read, and the dead-letter rows stand as durable evidence for debugging and reprocessing (`[09:18] Diego`). Bruno agreed (`[09:18] Bruno`).

**Trade-off that killed it:** one table instead of two, paid for with an outbox that accumulates terminal failures and becomes harder to scan and reason about.

## Consequences

### Positive

- A customer can be unavailable for nearly 15 hours and still receive every event once they recover (`[09:17] Diego`). Marcos accepted the window explicitly: a customer down for 15 hours has a serious problem on their own side (`[09:17] Marcos`).
- Backoff protects an already-struggling customer endpoint from being hammered.
- The dead-letter table preserves payload and failure reason, so failures can be investigated after the fact rather than only observed in logs (`[09:18] Diego`).
- The main outbox stays limited to live work, which keeps the worker's polling query cheap (see [ADR-002](ADR-002-separate-worker-process-with-polling.md)).
- Replay is an explicit, audited, ADMIN-gated action rather than an automatic behaviour (`[09:36] Sofia`).

### Negative

- Worst-case delivery of an event to a recovering customer is nearly 15 hours after the status change — far outside the 10-second target that applies to the happy path.
- Recovery from the DLQ is **manual**. No one is proactively alerted when deliveries start failing: notifying the customer by email after repeated failures was raised and explicitly deferred to a future phase (`[09:37] Marcos`, `[09:37] Larissa`). Until then, a broken integration is only discovered by someone looking.
- A second table (`webhook_dead_letter`) must be modelled, migrated, and operated.
- Replayed events re-enter the outbox as new delivery attempts, which interacts with the at-least-once guarantee in [ADR-005](ADR-005-at-least-once-delivery-with-event-id.md): a customer may receive an event they had already processed.
- Retry state (attempt count, next attempt timestamp) has to be persisted per event, adding fields and update traffic to the outbox.

### Explicit trade-off

We accept **a nearly 15-hour worst-case delivery window, manual DLQ recovery, and a second table** in exchange for **surviving realistic customer outages without losing events and without unbounded retry**.
