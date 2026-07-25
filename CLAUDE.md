# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repository is

This is a **documentation challenge**, not a software project. The deliverable is a design-docs package (PRD, RFC, FDD, ADRs, Tracker, README) for a feature that does **not** exist yet: an *Order Status Notification Webhooks System*.

The repo ships a working Node.js + TypeScript Order Management System (OMS) that serves purely as **reference context**. The full brief, acceptance criteria and deliverable structure live in `GOALS.md`, which is kept outside version control; the source material is `TRANSCRIPT.md` (a 55-minute technical meeting, `[hh:mm] Name: speech`) plus the existing code.

### Hard constraints

- **Never modify `src/`, `prisma/`, `tests/`, or build/tooling config.** The code is read-only reference. This restriction is absolute per the challenge brief.
- **Never modify `TRANSCRIPT.md`.**
- **Every statement in the docs must be traceable** to either a transcript timestamp (`[09:17] Larissa`) or a real file path in the repo. If a claim has no identifiable source, it is a hallucination — remove it, do not soften it.
- **Never reference a file path that does not exist in the repo.** Verify paths before writing them into a document.
- The meeting explicitly **discards and defers** several ideas. Those belong in "Out of scope" / "Open questions", never as requirements.

### Document altitudes (do not duplicate content across them)

| Doc | Answers | Depth |
| --- | --- | --- |
| `docs/PRD.md` | Why & what — problem, audience, metrics, scope | Product |
| `docs/RFC.md` | What we propose & why; what is still open | Architecture, 2–4 pages, links to ADRs |
| `docs/adrs/ADR-NNN-*.md` | Why exactly this decision | One decision per file, MADR format |
| `docs/FDD.md` | How to build it | Deep implementation spec |
| `docs/TRACKER.md` | Where each item came from | Cross-cutting table |

Duplicated content across documents is the main quality failure mode here. The RFC speaks in decisions; the FDD speaks in implementation. Suggested production order is ADRs → RFC → FDD → PRD → Tracker → README.

### Current state

**The package is complete.** `docs/PRD.md`, `docs/RFC.md`, `docs/FDD.md` and `docs/TRACKER.md` are written, `docs/adrs/` holds seven ADRs plus an index, and `README.md` documents the production process. All citations and code paths have been verified mechanically against `TRANSCRIPT.md` and the filesystem. Any edit from here must preserve that: re-run the verification described in the README's *Custom prompts* section after touching a document.

`docs/prompts/` holds course-supplied prompt templates (originally Portuguese, translated to English for this delivery). They are reference material, not part of the deliverable.

The `adrs-management` plugin is enabled in `.claude/settings.local.json`, exposing `/adr-map`, `/adr-identify`, `/adr-generate`, `/adr-link`. It was **not** used to produce these ADRs: it mines decisions *from a codebase*, whereas this challenge's decisions come from the **transcript**.

`main.py`, `pyproject.toml`, `uv.lock`, `.python-version` and `.venv/` are vestigial scaffolding, unrelated to both the OMS and the deliverable. They are gitignored and exist only in the working tree.

## Commands (reference app)

`node_modules/` is not installed by default; run `npm install` first if you need to execute anything.

```bash
docker compose up -d mysql   # MySQL 8 on :3306, credentials from .env / .env.example
npm run db:migrate           # prisma migrate dev
npm run db:seed              # tsx prisma/seed.ts
npm run dev                  # tsx watch src/server.ts
npm run build                # tsc -p tsconfig.build.json
npm run lint                 # eslint . --ext .ts
npm run format               # prettier --write .
npm test                     # vitest run
```

Tests are **integration tests against a live MySQL** — no mocks. `tests/setup.ts` truncates every table in `beforeEach`, so point `DATABASE_URL` at a throwaway database. `vitest.config.ts` forces a single fork with `fileParallelism: false` because of that shared state.

```bash
npx vitest run tests/orders.test.ts               # one file
npx vitest run tests/orders.test.ts -t "debits"   # one test by name
```

## Architecture of the reference OMS

Express 4 + Prisma 5 + MySQL, ESM (`"type": "module"`, so **relative imports carry a `.js` extension** even in `.ts` sources). Strict TypeScript with `noUncheckedIndexedAccess`.

**Composition root.** `src/app.ts` manually wires every `Repository → Service → Controller` chain in `buildControllers()` and mounts `buildApiRouter()` at `/api/v1`. There is no DI container. `src/server.ts` is the process entry point; `src/config/env.ts` validates env with Zod and `process.exit(1)`s on failure. A webhooks worker would be a **new sibling entry point** to `server.ts` (this is exactly what the meeting decided).

**Module shape.** Every feature under `src/modules/<name>/` repeats the same five files: `*.routes.ts` (builder function taking the controller), `*.controller.ts`, `*.service.ts` (business rules + transactions), `*.repository.ts` (Prisma access), `*.schemas.ts` (Zod). Routers apply `authenticate` then per-route `validate({ params, body, query })`.

**Errors.** `src/shared/errors/app-error.ts` defines `AppError(message, statusCode, errorCode, details)`; `http-errors.ts` subclasses it per HTTP status and adds domain errors like `InvalidStatusTransitionError` and `InsufficientStockError`, each carrying a **string error code** (`INVALID_STATUS_TRANSITION`, `INSUFFICIENT_STOCK`). `src/middlewares/error.middleware.ts` is the single serialization point, emitting `{ error: { code, message, details? } }` and mapping Zod and Prisma `P2002`/`P2025` failures. New `WEBHOOK_*` codes described in the FDD must follow this pattern and extend these classes.

**Order state machine.** `src/modules/orders/order.status.ts` holds the transition table (`PENDING → PAID → PROCESSING → SHIPPED → DELIVERED`, with `CANCELLED` reachable from the first three) plus `shouldDebitStock` / `shouldReplenishStock`.

**The integration seam.** `OrderService.changeStatus()` in `src/modules/orders/order.service.ts` runs a single `prisma.$transaction` that validates the transition, adjusts stock, updates `orders`, and appends an `OrderStatusHistory` row. This is the transaction the outbox insert must join — it is the primary hook the documents need to describe.

**Auth & observability.** `src/middlewares/auth.middleware.ts` provides JWT `authenticate` and the `requireRole('ADMIN' | 'OPERATOR')` guard (relevant for admin-only webhook endpoints). `src/shared/logger/index.ts` is a Pino logger with a redaction list and `service`/`env` base fields; `request-logger.middleware.ts` attaches request IDs.

**Data model.** `prisma/schema.prisma` — `User`, `Customer`, `Product`, `Order`, `OrderItem`, `OrderStatusHistory`, `OrderNumberSequence` (a counter table backing `ORD-NNNNNN` numbers). All ids are `Char(36)` UUIDs, money is stored as integer cents, tables are `snake_case` via `@@map`.

There is **no** eventing, queue, outbox, or outbound HTTP anywhere in the codebase. That absence is deliberate and is the gap the documented feature fills.
