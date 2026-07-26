# Fixture Document

Valid citations: `[10:00] Ana` and `[10:02] Carla`.
Shared-timestamp partner, also valid: `[10:00] Bruno`.
Fabricated — Ana did not speak then: `[10:02] Ana`.
Unknown timestamp: `[10:59] Ana`.
Bare timestamp with no speaker: `[10:01]`.
Case sensitivity — must not match Bruno: `[10:00] BRUNO`.

## Paths

No slash, never a candidate: `notes.txt`.
Exists relative to root: `sub/nested.txt`.
Missing and undeclared: `sub/ghost.ts`.
Missing, declared new in a sibling document: `planned/entry.ts`.
Missing, beneath a declared-new directory: `planned/mod/deep.ts`.
Not paths: `application/json` and `POST /admin/x/:id/y`.
Placeholder, not a real path: `src/modules/<domain>/`.
Empty code span must not hang the scanner: `` and text after it.

## Links

Resolves: [tracker](tracker.md). Broken: [missing](nope.md).
External, skipped: [example](https://example.com/a/b.html).
