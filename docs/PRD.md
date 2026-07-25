# PRD — Order Status Notification Webhooks System

| | |
| --- | --- |
| **Status** | Approved for implementation |
| **Date** | 2026-07-25 |
| **Product owner** | Marcos (Product Manager) |
| **Technical owner** | Larissa (Tech Lead) |
| **Contributors** | Bruno (Orders), Diego (Platform), Sofia (Security) |
| **Source** | [`TRANSCRIPT.md`](../TRANSCRIPT.md) and the existing codebase |
| **Related** | [`RFC.md`](RFC.md) · [`FDD.md`](FDD.md) · [`adrs/`](adrs/README.md) · [`TRACKER.md`](TRACKER.md) |

> Product-level document: *why* this feature exists and *what* it must do. The technical approach is in the RFC, the individual decisions in the ADRs, and the implementation specification in the FDD. Every item traces to a `[hh:mm] Speaker` citation or to a repository file.

---

## 1. Feature summary and context

The Order Management System will notify B2B customers automatically whenever the status of one of their orders changes, by sending a signed HTTP callback to an endpoint they register with us.

Customers register one or more HTTPS endpoints, choose which order statuses each endpoint should receive, and get a delivery history they can inspect. Every delivery is cryptographically signed so the customer can verify it genuinely came from us and was not tampered with in transit.

The feature is outbound only: we send to customers, they do not send to us (`[09:02] Marcos`, `[09:03] Sofia`).

## 2. Problem and motivation

Three B2B customers — **Atlas Commercial, MaxDistribution, and Nova Cargo** — formally requested real-time order status notifications (`[09:00] Marcos`).

Today they detect changes by polling `GET /orders` on a timer. That approach is:

- **Slow.** A change is only noticed at the next poll, so customers refresh manually when they need certainty (`[09:02] Marcos`).
- **Expensive.** Every customer repeatedly requests data that has usually not changed, consuming their integration budget and our API capacity (`[09:00] Marcos`).

There is also direct commercial pressure: **Atlas indicated they may migrate to a competitor** if this is not delivered by the end of the quarter (`[09:00] Marcos`).

The system has no notification, event, queue, or webhook mechanism of any kind today, so nothing can be extended — this is net-new capability.

## 3. Target audience and use scenarios

**Primary audience:** technical integrators at B2B customers who consume the OMS API and need to react to order lifecycle changes in their own systems.

**Secondary audience:** our internal operations and support staff, who need visibility into whether notifications are actually reaching customers.

| # | Scenario | Detail |
| --- | --- | --- |
| US-1 | **Replace polling with push** | An integrator registers an endpoint and stops polling `GET /orders`. Their system reacts when a status changes instead of on a timer (`[09:00] Marcos`) |
| US-2 | **Subscribe selectively** | A customer only cares about shipping. They subscribe an endpoint to `SHIPPED` and `DELIVERED` only, and are not notified of earlier transitions (`[09:33] Marcos`) |
| US-3 | **Survive an outage** | The customer's endpoint is down for a planned two-hour maintenance window. Events are retried and arrive once they recover, with nothing lost (`[09:16] Diego`) |
| US-4 | **Diagnose a failure** | An integrator suspects they missed a notification and inspects the delivery history to see what we sent, what came back, and how long it took (`[09:34] Marcos`) |
| US-5 | **Rotate a leaked secret** | A customer discovers their signing secret in their own application logs and rotates it, with 24 hours to migrate before the old one stops working (`[09:21] Sofia`, `[09:22] Diego`) |
| US-6 | **Recover a dead-lettered event** | Support escalates a permanently failed notification; an administrator replays it after the customer confirms they are back (`[09:18] Diego`, `[09:35] Diego`) |

## 4. Goals and success metrics

| # | Goal | Metric | Target |
| --- | --- | --- | --- |
| **G-1** | Deliver status changes fast enough to count as real time | End-to-end latency from status change to customer receipt | **Under 10 seconds** (`[09:02] Marcos`) |
| **G-2** | Onboard the customers who requested the feature | Number of requesting customers live on webhooks | **3 of 3** — Atlas, MaxDistribution, Nova Cargo — by end of November (`[09:00] Marcos`, `[09:45] Marcos`) |
| **G-3** | Retain Atlas Commercial | Atlas contract renewed rather than migrated to a competitor | **Retained** (`[09:00] Marcos`) |
| **G-4** | Eliminate polling as the integration mechanism | Volume of `GET /orders` polling from onboarded customers | **Material reduction** — no numeric target was set in the meeting |
| **G-5** | Lose no event to a transient customer outage | Share of events delivered without reaching the dead-letter queue | **No target set.** The retry policy is designed to absorb outages up to ~15 hours (`[09:17] Diego`) |

> G-4 and G-5 are deliberately unquantified. No target for either was agreed in the meeting, and inventing one would misrepresent what was decided.

## 5. Scope

### In scope

- Registration and management of customer webhook endpoints, including per-endpoint selection of which order statuses to receive.
- Automatic, asynchronous notification on every order status change for subscribed endpoints.
- Cryptographic signing of every delivery, with customer-initiated secret rotation.
- Automatic retry of failed deliveries, and persistence of permanently failed ones for later recovery.
- Customer-visible delivery history.
- An administrative path to replay a permanently failed notification.

### Out of scope

Each item below was **explicitly discarded or deferred during the meeting**.

| Item | Reason | Source |
| --- | --- | --- |
| **Email alerting when a customer's endpoint keeps failing** | Deferred to a future phase, after the impact of this one is measured | `[09:37] Marcos` proposed, `[09:37] Larissa` deferred |
| **Visual dashboard for customers to view their webhooks** | Not now — API endpoints only. The panel is a separate project owned by the frontend team | `[09:39] Marcos` proposed, `[09:40] Larissa` declined |
| **Inbound webhooks (customer → OMS)** | Scoped out at the start; customers want to receive, not send | `[09:02] Marcos` |
| **Outbound rate limiting per customer** | Observe first; implement only if it becomes a real problem | `[09:39] Diego`, `[09:39] Larissa` |
| **Archival of delivered events after ~30 days** | Explicitly excluded from this feature | `[09:08] Diego` |
| **Horizontal scaling to multiple workers** | A future problem, not a current one | `[09:13] Diego` |
| **Exactly-once delivery** | Rejected as disproportionately complex | `[09:25] Diego` |

## 6. Functional requirements

| # | Requirement | Priority | Source |
| --- | --- | --- | --- |
| **FR-01** | A customer can register a webhook endpoint by providing an HTTPS URL and the order statuses it should receive. A signing secret is generated by us and returned once, at creation | Must | `[09:31] Marcos` |
| **FR-02** | A customer can list their registered endpoints | Must | `[09:33] Bruno` |
| **FR-03** | A customer can update an existing registration | Must | `[09:33] Bruno` |
| **FR-04** | A customer can delete a registration | Must | `[09:33] Bruno` |
| **FR-05** | Each endpoint subscribes to a chosen subset of order statuses and receives only those. Filtering is applied when the event is recorded, so unsubscribed transitions are never queued | Must | `[09:33] Marcos`, `[09:34] Bruno` |
| **FR-06** | Every order status change generates a notification to each subscribed endpoint of that order's customer, automatically and without operator action | Must | `[09:00] Marcos`, `[09:06] Diego` |
| **FR-07** | Every delivery is signed so the customer can verify origin and integrity | Must | `[09:19] Sofia`, `[09:20] Sofia` |
| **FR-08** | A customer can rotate an endpoint's signing secret. The previous secret keeps working for 24 hours so they can migrate without downtime | Must | `[09:21] Sofia` |
| **FR-09** | Failed deliveries are retried automatically on a backoff schedule, without customer or operator intervention | Must | `[09:15] Diego`, `[09:17] Larissa` |
| **FR-10** | A notification that fails permanently is preserved with its payload and failure reason rather than discarded | Must | `[09:18] Diego` |
| **FR-11** | An administrator can replay a permanently failed notification. The action is restricted to the ADMIN role and records who performed it | Must | `[09:35] Diego`, `[09:36] Sofia`, `[09:36] Larissa` |
| **FR-12** | A customer can inspect the delivery history of an endpoint — outcome, payload sent, response received, and response time | Must | `[09:34] Marcos` |
| **FR-13** | Every delivery carries a unique event identifier, stable across retries, so customers can discard duplicates | Must | `[09:25] Diego` |

*The remaining webhook configuration endpoints are available to any authenticated role for this phase; only the replay action is role-restricted (`[09:36] Marcos`, `[09:37] Sofia`).*

## 7. Non-functional requirements

| # | Requirement | Value | Source |
| --- | --- | --- | --- |
| **NFR-01** | Perceived delivery latency | Under 10 seconds | `[09:02] Marcos` |
| **NFR-02** | Detection interval for new events | 2 seconds | `[09:09] Diego`, `[09:10] Larissa` |
| **NFR-03** | Timeout per delivery attempt | 10 seconds, then treated as a failure | `[09:42] Diego` |
| **NFR-04** | Retry policy | 5 attempts at 1m / 5m / 30m / 2h / 12h | `[09:17] Diego`, `[09:17] Larissa` |
| **NFR-05** | Transport security | HTTPS only; an `http` URL is rejected at registration | `[09:23] Sofia` |
| **NFR-06** | Signature algorithm | HMAC-SHA256, unique secret per endpoint | `[09:20] Sofia`, `[09:21] Sofia` |
| **NFR-07** | Maximum payload size | 64KB — exceeding it is an error, never a truncation | `[09:23] Sofia`, `[09:24] Diego`, `[09:24] Larissa` |
| **NFR-08** | Delivery guarantee | At-least-once; customers deduplicate on the event identifier | `[09:24] Diego`, `[09:26] Larissa` |
| **NFR-09** | Ordering | Per order only, and only while a single worker runs. **Not** a global ordering guarantee | `[09:13] Larissa`, `[09:14] Marcos` |
| **NFR-10** | Consistency | An event is recorded if and only if the status change commits | `[09:06] Diego`, `[09:40] Bruno` |
| **NFR-11** | Infrastructure | No new production infrastructure | `[09:07] Diego` |
| **NFR-12** | Codebase consistency | Built with the existing project's module, error, validation, and logging patterns | `[09:30] Larissa` |
| **NFR-13** | Security sign-off | Minimum two business days of dedicated security review before deploy | `[09:46] Sofia`, `[09:47] Larissa` |

## 8. Main decisions and trade-offs

Seven decisions were closed in the meeting. Each is recorded in full in its own ADR; summarised here at product level with the cost we accepted.

| Decision | Trade-off accepted | ADR |
| --- | --- | --- |
| Record events in the existing database, in the same transaction as the status change | Delivery is not instant, and the event table grows without a retention policy — in exchange for it being impossible to change a status without emitting the event | [ADR-001](adrs/ADR-001-outbox-pattern-in-mysql.md) |
| Deliver from a separate background process that checks every 2 seconds | Up to 2 seconds of added latency and a second process to operate — in exchange for delivery that survives API restarts, with no new infrastructure | [ADR-002](adrs/ADR-002-separate-worker-process-with-polling.md) |
| Retry 5 times over ~15 hours, then park the event for manual recovery | A recovering customer may receive an event many hours late, and recovery is manual — in exchange for absorbing realistic outages without losing anything | [ADR-003](adrs/ADR-003-retry-policy-with-backoff-and-dlq.md) |
| Sign with HMAC-SHA256 using a secret unique per endpoint | We must store and rotate a secret per endpoint — in exchange for a leak compromising one endpoint instead of the whole platform | [ADR-004](adrs/ADR-004-hmac-sha256-signature-with-secret-per-endpoint.md) |
| Guarantee at-least-once and let customers deduplicate | Customers must handle duplicates, and we must document that clearly — in exchange for avoiding a complex two-sided coordination protocol | [ADR-005](adrs/ADR-005-at-least-once-delivery-with-event-id.md) |
| Build it as an ordinary module of the existing codebase | Asynchronous delivery semantics have to fit patterns designed for synchronous requests — in exchange for zero new conventions and no changes to existing middleware | [ADR-006](adrs/ADR-006-reuse-of-existing-project-patterns.md) |
| Store the notification content as it was when the status changed | Data is duplicated per event — in exchange for notifications that remain faithful records even when delivered hours later | [ADR-007](adrs/ADR-007-rendered-payload-snapshot-at-insert.md) |

## 9. Dependencies

| Dependency | Type | Note |
| --- | --- | --- |
| Order status change flow (`src/modules/orders/order.service.ts`) | Internal / technical | The feature hooks into the existing `changeStatus` transaction; no other business flow is touched |
| Existing MySQL database and Prisma layer | Internal / technical | Reused as-is. No new infrastructure (`[09:07] Diego`) |
| Existing authentication and role model (`src/middlewares/auth.middleware.ts`) | Internal / technical | Reused for authenticated access and the ADMIN restriction on replay (`[09:36] Larissa`) |
| **Customers implementing signature verification and deduplication** | **External** | The security and duplicate-handling guarantees only work if customers do their half (`[09:25] Sofia`, `[09:25] Diego`) |
| Developer portal documentation | Organizational | Marcos owns documenting the integration and the duplicate-delivery contract for customers (`[09:26] Marcos`, `[09:40] Marcos`) |
| Security review by Sofia | Organizational | Minimum two business days before deploy; a release gate, not a parallel activity (`[09:46] Sofia`) |
| Frontend team | Organizational | Only for the future dashboard, which is out of scope here (`[09:40] Larissa`) |

## 10. Risks and mitigation

| # | Risk | Probability | Impact | Mitigation |
| --- | --- | --- | --- | --- |
| **R-1** | **Atlas migrates to a competitor** because the feature misses the deadline | Medium | High — loss of a named B2B account | Three-sprint estimate committed with the security review included (`[09:47] Larissa`); Marcos confirming the end-of-November date directly with Atlas (`[09:47] Marcos`) |
| **R-2** | **A customer ignores the event identifier** and processes duplicate notifications as distinct events | Medium | Medium — duplicated business actions on the customer's side | The contract is explicit and documented prominently in the developer portal (`[09:26] Marcos`); the identifier is present on every delivery (`[09:25] Diego`) |
| **R-3** | **A broken customer integration goes unnoticed** until events have already been parked | Medium | Medium — the customer silently stops receiving notifications | Delivery history is customer-visible (`[09:34] Marcos`) and the replay path exists (`[09:35] Diego`). Proactive email alerting is deferred, so this is only partially mitigated in this phase (`[09:37] Larissa`) |
| **R-4** | **A signing secret leaks**, allowing forged notifications to a customer | Low | High — a customer acts on spoofed order data | One secret per endpoint bounds the blast radius (`[09:21] Sofia`); rotation with a 24-hour grace window enables remediation. There is precedent — a customer previously leaked a secret via their own logs (`[09:22] Diego`) |
| **R-5** | **The notification write fails and blocks a legitimate order status change** | Low | High — a core business operation is interrupted by a secondary feature | Accepted deliberately: there must be no case where a status changes and the event does not go out (`[09:40] Bruno`, `[09:41] Diego`). Contained by keeping the operation minimal and covering rollback behaviour with tests |
| **R-6** | **The three-sprint estimate slips**, compressing or skipping the security review | Medium | High — shipping unreviewed cryptographic code | The review is scoped into the estimate rather than added after it (`[09:47] Larissa`), and Sofia asked explicitly to be scheduled before shipping (`[09:49] Sofia`) |

## 11. Acceptance criteria

The feature is accepted when:

- [ ] A customer can register an endpoint, receive a signing secret once, and choose which order statuses it receives (FR-01, FR-05).
- [ ] Changing an order's status results in a notification to every subscribed endpoint of that customer, with no operator action (FR-06).
- [ ] A status change that no endpoint subscribes to produces no notification and no queued work (FR-05).
- [ ] A notification arrives at a healthy endpoint **within 10 seconds** of the status change (G-1, NFR-01).
- [ ] The customer can verify the signature of every delivery using their secret (FR-07).
- [ ] Rotating a secret leaves the previous one working for 24 hours, and not beyond (FR-08).
- [ ] An endpoint that is down receives its notifications once it recovers, within the retry window (FR-09, US-3).
- [ ] An endpoint that never recovers produces a preserved, inspectable record rather than a lost notification (FR-10).
- [ ] Only an ADMIN can replay a preserved notification, and the action records who did it (FR-11).
- [ ] A customer can see what was sent, what came back, and how long it took (FR-12).
- [ ] Retries of the same notification carry the same event identifier (FR-13).
- [ ] Registering a non-HTTPS URL is rejected (NFR-05).
- [ ] No existing order, customer, product, or authentication behaviour changes.
- [ ] Sofia's security review of signing and secret generation is complete before deploy (NFR-13).

## 12. Testing and validation strategy

**Automated tests** follow the pattern already established in `tests/` — Vitest with Supertest against a real MySQL database, with `tests/setup.ts` truncating tables between cases. No mocking of the database. Larissa scoped end-to-end tests into the integration sprint explicitly (`[09:46] Larissa`).

Coverage must include:

| Layer | What is validated |
| --- | --- |
| **Transactional consistency** | A committed status change always produces its notification records; a rolled-back one produces none (NFR-10) |
| **Filtering** | Only subscribed statuses generate notifications (FR-05) |
| **Delivery** | Against a controllable stub endpoint: success, non-2xx response, timeout, and connection failure |
| **Retry and recovery** | The full attempt sequence runs on schedule and terminates by preserving the event (FR-09, FR-10) |
| **Signing** | A signature generated with the endpoint's secret verifies; one generated with a different secret does not (FR-07) |
| **Rotation** | Both secrets validate during the grace window; the old one fails after it (FR-08) |
| **Authorization** | Replay succeeds for ADMIN and is refused for OPERATOR (FR-11) |
| **Regression** | The existing order, auth, and stock test suites continue to pass unchanged |

**Manual and organizational validation:**

- **Security review** by Sofia of the signing implementation and secret generation, minimum two business days, before deploy (`[09:46] Sofia`).
- **Design review** with Bruno and Diego before coding begins (`[09:50] Larissa`).
- **Customer validation** — Marcos confirms the integration contract and timeline with Atlas (`[09:47] Marcos`).

---

## 13. References

- Technical proposal and open questions: [`RFC.md`](RFC.md)
- Implementation specification: [`FDD.md`](FDD.md)
- Architectural decisions: [`adrs/README.md`](adrs/README.md)
- Traceability of every item above: [`TRACKER.md`](TRACKER.md)
- Source meeting: [`TRANSCRIPT.md`](../TRANSCRIPT.md)
