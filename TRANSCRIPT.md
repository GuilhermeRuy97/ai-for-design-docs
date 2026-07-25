# Technical Meeting — Order Status Notification Webhooks System

**Date:** Thursday, 09:00
**Duration:** ~55 minutes
**Location:** Remote call (Meet)

**Participants:**
- Larissa (Tech Lead, facilitating)
- Marcos (Product Manager)
- Bruno (Mid-level Engineer, Orders team)
- Diego (Senior Engineer, Platform team)
- Sofia (Security Engineer)

---

[09:00] Larissa: Good morning, everyone. I'll start even though Diego is missing — he said he's wrapping up an infra team call and should join in about 5 minutes. Marcos, open the context for us.

[09:00] Marcos: Good morning. So, last week we received a formal request from three B2B customers: Atlas Commercial, MaxDistribution, and Nova Cargo. All three want to be notified in real time when their order statuses change on our platform. Today they keep hitting GET /orders from time to time to see if anything changed, and that is making the integration slow and expensive for them. Atlas even suggested that if we don't deliver this by the end of the quarter, they may migrate to our competitor.

[09:01] Bruno: Did they mean real time for real, or an acceptable delay?

[09:02] Marcos: I asked that specifically. For them, anything under 10 seconds already counts as "real time". The important thing is that it doesn't hang and they don't have to keep refreshing manually.

[09:02] Sofia: Before we get into architecture, can I ask a scope question? Will the webhooks only go out from our system to them, or do they also send to us?

[09:02] Marcos: Only outbound from us to them. They want to receive, not send.

[09:03] Sofia: Got it. So it's outbound webhook — simpler.

[09:03] Larissa: I think the first question is: do we fire this synchronously in the orders service when status changes, or do we use some kind of queue/outbox?

[09:04] Bruno: Synchronous is a no-go. The status-change transaction today is already heavy — it updates orders, inserts into order_status_history, decrements stock_quantity for the order's products. If we add an HTTP call in the middle of that, any slow customer will stall status changes for other orders.

[09:04] Larissa: Agreed. I thought the same thing.

[09:04] Bruno: Not to mention — if the customer is down, what do we do, roll back the status change? That doesn't work.

[09:05] *Diego joined the call.*

[09:05] Diego: Hey, sorry for the delay — the infra call ran over.

[09:05] Larissa: No worries, we're just getting started. We're deciding whether the webhook should be synchronous inside the orders service or go to some queue. Bruno was arguing against synchronous.

[09:06] Diego: Synchronous is out of the question. Actually, I wouldn't even call it a "queue" — what we want here is an outbox pattern.

[09:06] Bruno: For anyone not familiar, quick explanation?

[09:06] Diego: Outbox works like this: when an order status changes, inside the same SQL transaction that updates orders and order_status_history, we also insert a row into a table like webhook_outbox with the event. A separate worker keeps reading that table and firing the HTTP calls. That guarantees that if the main transaction committed, the event was recorded, and if it rolled back, the event disappears with it. No possible inconsistency.

[09:07] Larissa: Makes sense. The alternative would be Redis Streams or something similar, but then we'd need to stand up more infra.

[09:07] Diego: Exactly, and we're a small team. Standing up a Redis Cluster for this is overengineering. Outbox on the existing MySQL solves it.

[09:07] Bruno: And performance? If a lot of events pile up in the table, doesn't the worker get slow?

[09:08] Diego: The table has an index on the status field (pending, processing, failed, delivered) and on created_at. The worker only reads pending ones in a small batch, processes them, marks as delivered. Delivered rows we archive after about 30 days or so — out of scope for this feature.

[09:08] Larissa: Decided then: outbox in MySQL. Next point: how does the worker read that?

[09:09] Diego: Polling in a loop. Every 2 seconds, fetch the oldest pending events, process, mark.

[09:09] Bruno: Can't we use a database trigger to be more reactive?

[09:09] Diego: MySQL doesn't have a native listener like Postgres NOTIFY/LISTEN. We do have triggers in the database, but they don't notify an external process — they only run SQL. To notify the worker we'd have to improvise something like writing to a file or hitting an endpoint — that's weird. 2-second polling easily meets the "under 10 seconds" requirement.

[09:10] Marcos: 2 seconds works, perfect.

[09:10] Larissa: Let's record this as a decision. Worker with polling, 2s. Minimum latency will be 2 seconds in the worst case. We accept that.

[09:11] Diego: One important thing: the worker has to run as a separate process, not inside the same API instance. Otherwise if the API restarts, you lose the worker.

[09:11] Larissa: There's room for a new entry point in the project. Like what we already have in src/server.ts — create a src/worker.ts and an "npm run worker" script.

[09:11] Bruno: That works, but it will need to connect to the same database and use the same Prisma client.

[09:11] Diego: Yes, same database, same stack. Just not the same process.

[09:12] Larissa: Noted. Now, ordering. If order X goes PAID, then PROCESSING, then SHIPPED in quick succession, does the customer receive them in the right order?

[09:12] Diego: It depends. If we have a single worker running, it processes in outbox created_at order. Then the customer receives them in order. If we scale to multiple workers in parallel later, we lose that guarantee. For now, single-worker and implicit ordering per order_id.

[09:13] Bruno: And if we ever want to scale?

[09:13] Diego: Then we can partition by order_id, or use a pessimistic lock. But that's a future problem, not now.

[09:13] Larissa: We document it as a known limitation. It's not a global ordering guarantee — only per order_id and while we're single-worker.

[09:14] Marcos: Customers never asked for a global ordering guarantee; they just want to know when each of their orders changed.

[09:14] Larissa: Good. Let's move to retry. If the customer is offline, what do we do?

[09:15] Diego: Exponential backoff. Try again after some time, keep increasing the interval, and after a ceiling of attempts treat it as a permanent failure and move to the DLQ.

[09:15] Bruno: How many attempts?

[09:15] Diego: I suggest 5. Some people argue for indefinite retry with backoff, but that brings the problem of an event hanging forever if the customer disappeared. Five already covers a window of up to 12 or 24 hours.

[09:16] Bruno: Isn't 3 better? More aggressive.

[09:16] Diego: 3 is too few. If the customer had morning downtime, we'd retry three times in 30 minutes and kill it. We've already had a customer with two hours of downtime for planned maintenance.

[09:16] Larissa: Five is good. What's the backoff progression?

[09:17] Diego: I was thinking 1 minute, 5 minutes, 30 minutes, 2 hours, 12 hours. Almost 15 hours total between first failure and last attempt.

[09:17] Marcos: If one of my customers is down for 15 hours, they already have a serious problem on their side. I think it's acceptable.

[09:17] Larissa: Decided: 5 attempts, backoff 1m/5m/30m/2h/12h. Next: DLQ. Do we use a separate table or mark as "failed" in the outbox itself?

[09:18] Diego: I'd do a separate webhook_dead_letter table, with the payload, failure reason, and timestamp. Keeps the main outbox cleaner to read, and it stays as evidence for debug and reprocessing.

[09:18] Bruno: Makes sense. And who reprocesses? Is there an endpoint?

[09:18] Diego: Manual via an admin endpoint. Something like POST /admin/webhooks/dead-letter/:id/replay. Puts it back in the outbox as pending.

[09:19] Larissa: Note that too. Admin endpoint for manual DLQ replay. Sofia, from here on it's your part. Security.

[09:19] Sofia: Good. First thing: we're exposing events with order data to an endpoint outside our infra. The customer has to be able to validate that the request really came from us, and that nobody tampered with the payload in transit.

[09:20] Sofia: The standard is HMAC. We sign the payload with a shared secret between us and the customer, send the signature in a header like X-Signature. The customer verifies on their side.

[09:20] Bruno: HMAC with which algorithm?

[09:20] Sofia: SHA-256. HMAC-SHA256 is the market standard; every serious customer has a library for it.

[09:21] Sofia: Another important thing: each customer webhook endpoint must have a unique secret. Not one global secret for our platform. Otherwise if one leaks, everything leaks.

[09:21] Bruno: So the webhook configuration table stores url + secret + customer_id + active state?

[09:21] Sofia: Yes. And the secret must be rotatable. An endpoint for the customer to request a new secret via the API. When they rotate, the old one stays valid for 24 hours in parallel so they have time to migrate their systems. After that, the old one dies.

[09:22] Diego: That's important. We've already had a customer who leaked a secret in their application logs once.

[09:22] Sofia: Right. Decided: HMAC-SHA256 over the request body, secret per endpoint, rotation support with a 24h grace period.

[09:22] Larissa: Anything else on security?

[09:23] Sofia: TLS required. The webhook URL must be https. If the customer registers http, we refuse with a validation error. That's not really an architectural decision — it's just a Zod schema validation.

[09:23] Sofia: And one more thing: payload size limit. If for some reason the event is 500KB, we don't send it. Truncate? Error? I'm in favor of error. If it got that big, something is wrong.

[09:24] Diego: I think 64KB is already a generous ceiling. None of our events will get close to that.

[09:24] Larissa: 64KB limit, error if exceeded. Noted, but I don't see it as a separate architectural decision — it's just a non-functional requirement.

[09:24] Diego: Back to delivery: we'll guarantee at-least-once. The customer may receive the same event twice. They have to be prepared.

[09:25] Bruno: And how do they tell them apart?

[09:25] Diego: We send an event_id in the header, X-Event-Id, with a UUID generated when the event enters the outbox. It's unique per event. If the customer received it twice, they dedupe by event_id on their side.

[09:25] Sofia: That puts the responsibility on the customer.

[09:25] Diego: It does, but it's the market standard. Stripe does it, GitHub does it. Guaranteeing exactly-once would require coordination on both sides and gets much more complex. At-least-once with event_id solves 99% of cases.

[09:26] Marcos: I can document that prominently in the developer portal for customers, no problem.

[09:26] Larissa: Good. At-least-once with X-Event-Id for customer-side dedup. Decision.

[09:27] Larissa: We're almost an hour in — I'll try to wrap faster. Next block: code structure and patterns. Bruno, go.

[09:27] Bruno: We have a clear pattern in the codebase. Each domain is a module under src/modules with controller, service, repository, routes, and schemas. Webhook should follow the same. I'll propose a src/modules/webhooks folder with the full structure. Make sense?

[09:28] Diego: It does. And where does the worker live?

[09:28] Bruno: I'd put src/worker.ts as a separate entry point, and the processing logic in a file inside the module, like src/modules/webhooks/webhook.worker.ts or webhook.processor.ts.

[09:28] Diego: Good.

[09:28] Bruno: On errors: we already have a pattern. There's an AppError class, specific classes like InsufficientStockError, InvalidStatusTransitionError. They all use codes like INSUFFICIENT_STOCK, INVALID_STATUS_TRANSITION. I want to follow the same for webhook. Codes like WEBHOOK_NOT_FOUND, WEBHOOK_INVALID_URL, WEBHOOK_SECRET_REQUIRED, etc.

[09:29] Larissa: WEBHOOK_ prefix for everything in the module.

[09:29] Bruno: And the logger, which is Pino, is already across the whole project. We're not adding anything new. The centralized error middleware already handles AppError, Zod, and Prisma. It will catch our errors without needing changes.

[09:29] Diego: On shared infrastructure: the Prisma connection pool is already there. Does the worker open the same PrismaClient or a separate one?

[09:30] Bruno: Separate. PrismaClient is per process. Same database, same DATABASE_URL, but a new instance because it's another Node process.

[09:30] Larissa: Decision: maximum reuse of what already exists. AppError, Pino, error middleware, module pattern, Zod schemas pattern, error-code pattern. Webhook becomes a module like the others.

[09:31] Larissa: Now a quick dump of the functional requirements. Marcos, list what you need to show up.

[09:31] Marcos: The customer needs to register a webhook. POST endpoint. Fields: url, secret is generated by us and returned on creation. List of statuses they want to receive. Customer_id implicit from the JWT.

[09:32] Bruno: Wait — the current JWT is for the operator user, not the customer. Does the customer register through their panel or through our API directly?

[09:32] Marcos: Through our API directly, authenticated with a JWT from our system. We have users that represent the customer.

[09:32] Larissa: So it's a normal authenticated endpoint, and customer_id is passed in the body or path. It doesn't come from the JWT.

[09:33] Bruno: Noted. Continuing: PATCH to edit, DELETE to remove, GET to list a customer's webhooks. Per endpoint we can choose which events to receive.

[09:33] Marcos: Yes. The event filter is a list of statuses the webhook wants to listen to. Like "I only want to know when it becomes SHIPPED and DELIVERED", and we filter when inserting into the outbox.

[09:34] Diego: Filter on outbox insert or at send time?

[09:34] Bruno: On insert. If no webhook for that customer wants that status, don't even insert. Saves a row in the table.

[09:34] Diego: Agreed.

[09:34] Marcos: One more: the customer needs to be able to see the delivery history. Like "these are the last 100 webhooks you sent me, success/failure, payload, response, response time". GET /webhooks/:id/deliveries.

[09:35] Larissa: Noted. That admin endpoint to reprocess the DLQ that Diego mentioned.

[09:35] Diego: Yes. POST /admin/webhooks/dead-letter/:id/replay.

[09:35] Larissa: Who is admin? Does it have to be the ADMIN role from the JWT?

[09:36] Sofia: It has to be ADMIN, yes. Touching a notification delivery queue is not an operator thing. And the admin endpoint has to log who did the replay, for audit.

[09:36] Larissa: Decided, ADMIN role required on replay and we reuse the requireRole that already exists.

[09:36] Marcos: Can the rest of the webhook configuration CRUD be any authenticated role?

[09:37] Sofia: For now yes. Later we can harden it.

[09:37] Marcos: Last requirements question. Is there a way to notify the customer when their webhook is having problems? Like if it failed 3 times in a row, send them an email.

[09:37] Larissa: No. Email is out of scope for this phase. Maybe next phase, after we measure the impact.

[09:38] Marcos: Fine, noted as "future".

[09:38] Diego: Another thing stuck in my head: outbound rate limiting to the customer. If the customer has 50 orders changing status in one minute, do we bombard them with 50 calls?

[09:39] Larissa: Good question. Is that in scope?

[09:39] Diego: I don't think so. We observe and implement if it becomes a problem. But worth recording as an open point.

[09:39] Larissa: OK. It stays as "observe and decide later".

[09:39] Marcos: Visual dashboard? Like a panel for the customer to see their webhooks?

[09:40] Larissa: No, not now. Endpoints only. The panel is a separate project for the frontend team.

[09:40] Marcos: OK. I'll document it in the portal so customers know how to integrate via API.

[09:40] Bruno: On integration with the current code: the critical change is inside the orders service, in the changeStatus method. Today the transaction updates the order, inserts into history, and updates stock. We'll insert into webhook_outbox inside the same transaction. If the outbox insert fails, rollback. There cannot be a case where status changes and the event doesn't go out.

[09:41] Diego: Essential. If it stays outside the transaction, you lose the whole guarantee.

[09:41] Bruno: That will force me to pass a webhook repository into OrderService or an "enqueue event" function. I'll propose a publishWebhookEvent(tx, order, fromStatus, toStatus) function that accepts the tx client from the current transaction. Then order.service calls that.

[09:41] Diego: Nice — a pure function receiving the tx. No need to inject the whole repository.

[09:42] Larissa: Flowing well. Any other business rules?

[09:42] Sofia: Timeout for the worker's HTTP call. How long?

[09:42] Diego: 10 seconds. A slow customer that doesn't respond in 10s we treat as failure and mark for retry.

[09:42] Sofia: Good.

[09:43] Marcos: And what's the payload format?

[09:43] Diego: JSON with event_id, event_type like "order.status_changed", ISO 8601 timestamp, order_id, order_number, from_status, to_status, customer_id, and basic order fields like total_cents. Don't send items so we don't bloat it. If the customer wants details, they hit GET /orders/:id afterward.

[09:44] Bruno: Good, keeps the payload lean.

[09:44] Marcos: What headers go on the request?

[09:44] Diego: X-Event-Id with the UUID, X-Signature with the HMAC, X-Timestamp with the send timestamp (so the customer can detect replay attacks if they want), Content-Type application/json. Any other suggestions?

[09:44] Sofia: Add an X-Webhook-Id as well, with the webhook endpoint id, so a customer with several can tell which registration that delivery hit.

[09:45] Diego: Good, X-Webhook-Id too.

[09:45] Larissa: Closing well. Marcos, on timeline?

[09:45] Marcos: Atlas wants it by end of November. Larissa, how many sprints?

[09:46] Larissa: I'll estimate. Outbox and DLQ modeling is one sprint. Worker and retry is one sprint. Configuration CRUD and deliveries is half a sprint. Integration in order.service and end-to-end tests is another half. HMAC, schemas, validations, a bit more. I'd guess three sprints including Sofia's review.

[09:46] Sofia: Reserve at least two business days for me to review the security code before deploy. I want to look carefully at HMAC and secret generation.

[09:47] Larissa: Agreed. Three sprints with Sofia's review included at the end.

[09:47] Marcos: Atlas will like that. I'll confirm the deadline with them.

[09:47] Larissa: Quick summary for everyone to confirm before we wrap:

[09:48] Larissa: Outbox pattern in MySQL, atomic transaction with status change. Separate worker polling every 2 seconds. Retry with exponential backoff 1m/5m/30m/2h/12h, 5 attempts total, then DLQ persisted in a separate table. HMAC-SHA256 over payload, secret per endpoint, rotation with 24h grace period. Idempotency via X-Event-Id, at-least-once guarantee. Project patterns reused: AppError, Pino, error middleware, module under src/modules/webhooks, WEBHOOK_ prefix on error codes. Normal authenticated configuration CRUD endpoints, DLQ replay endpoint requires ADMIN role. Email as fallback stays for next phase. Outbound rate limiting we observe. Visual dashboard out of scope. Timeline three sprints. Anything wrong or missing?

[09:49] Diego: Locked in.

[09:49] Bruno: Fine by me.

[09:49] Sofia: OK, just don't forget to schedule me for the security review before we ship.

[09:49] Marcos: Sounds good. I'll update the customers this afternoon.

[09:50] Larissa: Great. I'll open the feature design doc and schedule a session for Bruno and Diego to review with me before we start coding. Thanks, everyone.

[09:50] *Marcos left.*

[09:50] *Sofia left.*

[09:50] Diego: Larissa, can I just tell you something quickly?

[09:50] Larissa: Sure.

[09:51] Diego: When we model the outbox, do you prefer auto-increment id or UUID?

[09:51] Larissa: UUID, follow the rest of the project's pattern. Everything is uuid.

[09:51] Diego: Good, just wanted to confirm.

[09:51] Bruno: I also have one last question: does the outbox event store the rendered payload already, or only order_id and render at send time?

[09:52] Larissa: Good question. I prefer already rendered, at insert time. If the order changes later, the event still reflects the state when the status changed. Otherwise you get weird cases.

[09:52] Diego: Agreed, snapshot at insert.

[09:52] Bruno: Good, snapshot. Decided.

[09:53] Larissa: Anything else? Otherwise we close.

[09:53] Diego: Good for me.

[09:53] Bruno: Good.

[09:53] Larissa: Talk later. Bye.

[09:53] *End of call.*
