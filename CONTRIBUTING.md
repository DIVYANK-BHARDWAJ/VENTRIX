# Contributing to VENTRIX

Thank you for your interest in improving VENTRIX.

VENTRIX is a security-sensitive competition platform. A seemingly small change can affect authorization, event progression, scoring, wallet balances, equity settlement, or fairness. Contributions are therefore expected to preserve explicit system invariants and include appropriate verification.

## Before You Start

Read:

- [README.md](README.md)
- [AGENTS.md](AGENTS.md)
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [docs/ENGINEERING_STANDARDS.md](docs/ENGINEERING_STANDARDS.md)
- [docs/SECURITY_MODEL.md](docs/SECURITY_MODEL.md)
- [docs/TESTING_STRATEGY.md](docs/TESTING_STRATEGY.md)
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

For security issues, do not open a public bug report. Follow [SECURITY.md](SECURITY.md).

## Development Setup

```bash
git clone https://github.com/DIVYANK-BHARDWAJ/VENTRIX.git
cd VENTRIX
npm install
cp .env.example .env.local
npm run db:start
npm run db:reset
npm run db:types
npm run dev
```

Use the Node/npm versions documented in the README where practical.

## Branches

Create a focused branch from the latest `main`.

Examples:

```text
feat/r2-startup-filtering
fix/r3-escrow-race
docs/security-disclosure
test/r1-concurrency-regression
refactor/admin-snapshot-parser
```

Avoid mixing unrelated product changes, refactors, formatting rewrites, and migrations in one pull request.

## Engineering Rules

### Preserve Server Authority

Do not move authoritative competition logic into the browser.

The client may render state, collect input, and provide optimistic UX where safe, but the database/server must remain authoritative for:

- authentication and role identity;
- phase transitions;
- timers used for enforcement;
- qualification;
- wallet balances;
- equity;
- offer settlement;
- score finalization;
- leaderboard results.

### Preserve RLS

Never disable RLS or add broad table permissions as a shortcut.

If a feature needs additional access, design the narrowest policy or RPC required and test both allowed and denied cases.

### Harden SECURITY DEFINER Functions

Every privileged RPC must:

- explicitly validate the caller;
- verify role/team/phase/status as applicable;
- use a safe explicit `search_path`;
- have carefully scoped `EXECUTE` grants;
- validate inputs;
- lock rows when concurrency matters;
- remain idempotent where retries are possible.

### Protect Financial Invariants

Changes involving Round 3 trading must preserve:

- non-negative available EC;
- non-negative reserved EC;
- no self-investment;
- no equity oversell;
- no settlement without escrow;
- correct refund behavior;
- market-freeze enforcement;
- immutable/auditable settlement history.

### Preserve Determinism

Round 1 scenario generation, qualification, tie-breaks, score calculation, pitch ordering, and final awards must remain reproducible.

Do not introduce randomness that cannot be replayed or audited.

### Keep Secrets Server-Side

Never commit real credentials.

Never expose server-only variables through `NEXT_PUBLIC_*`.

Do not log:

- JWTs;
- service-role keys;
- bootstrap secrets;
- participant private information;
- temporary passwords;
- hidden judge material;
- unreleased scenario information.

## Database Migrations

Database changes must be represented as version-controlled migrations under `supabase/migrations/`.

A migration should be:

- deterministic;
- forward-safe;
- explicit about constraints and permissions;
- tested locally from a clean reset;
- compatible with generated TypeScript types.

After changing the schema:

```bash
npm run db:reset
npm run db:types
```

Commit generated type changes when the repository convention requires them.

Do not silently edit an old production migration to change behavior already deployed. Add a new migration.

## Testing Expectations

At minimum, run:

```bash
npm run typecheck
npm run lint
npm run test:run
npm run format:check
```

Run Playwright when changing user journeys:

```bash
npm run test:e2e
```

Run relevant Supabase SQL verification suites for database/RLS/RPC work.

Concurrency-sensitive changes should include a race test, not just a happy-path test.

Examples:

- simultaneous role claims;
- simultaneous finalization;
- simultaneous wallet spends;
- simultaneous accept attempts for scarce equity;
- stale admin phase transitions.

## Pull Request Expectations

A strong pull request explains:

### Problem

What behavior is wrong or missing?

### Solution

What changed and why is this approach appropriate?

### Security / Invariants

Which authorization, data, scoring, or financial invariants are affected?

### Verification

Which tests were added or run?

### Migration Impact

Does the change add or alter database migrations?

### Operational Impact

Does production require new environment variables, a manual step, data migration, or runbook update?

### Screenshots

Include screenshots or recordings for meaningful UI changes.

## Documentation Is Part of the Feature

Update documentation in the same pull request when changing:

- architecture;
- event rules;
- scoring;
- security boundaries;
- roles;
- environment variables;
- production operations;
- database invariants;
- public routes.

If an architectural decision changes, update the decision log as well.

## Commit Quality

Use clear commit messages.

Examples:

```text
feat: add Round 2 readiness guard
fix: prevent duplicate escrow settlement
test: cover concurrent CEO accept race
docs: document staff bootstrap recovery
security: revoke unsafe anon RPC execution
```

## Code Review Standard

Reviewers should verify:

- correctness;
- type safety;
- authorization;
- RLS impact;
- transaction safety;
- concurrency;
- idempotency;
- deterministic behavior;
- error handling;
- observability;
- tests;
- documentation.

A change that "works in the UI" but weakens a database invariant is not acceptable.

## Licensing of Contributions

By submitting a contribution, you agree to the contribution terms in [LICENSE](LICENSE).

VENTRIX is source-available and is not distributed under an open-source license.

## Conduct

All contributors must follow [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

The project may reject or close contributions that are unsafe, out of scope, insufficiently tested, inconsistent with the architecture, or incompatible with event fairness.


## Change Risk Classification

Classify substantial changes before review:

| Class | Examples | Minimum expectation |
| --- | --- | --- |
| Low | Copy, styling, non-sensitive UI | lint/typecheck + focused tests |
| Medium | New route, participant workflow, read model | unit/integration coverage + authorization review |
| High | RLS, SECURITY DEFINER RPC, auth, event transitions, scoring, qualification | database verification + regression tests + architecture/security review |
| Critical | Wallets, escrow, settlement, market freeze, final result computation | invariant analysis + concurrency/idempotency testing + maintainer approval |

When uncertain, use the higher class.

## Pull Request Evidence

A strong pull request should answer:

- What behavior changed?
- Why is the change necessary?
- Which trust boundary or domain module is affected?
- Which invariants must remain true?
- Which tests prove the change?
- Are migrations backward-compatible with the current deployment?
- Is rollback safe?
- Does documentation need to change?
- Does the change alter competition rules, scoring, qualification, or participant-visible fairness?

Screenshots are useful for visual work, but screenshots are not evidence of authorization, concurrency, migration, or scoring correctness.

## Database and Migration Rules

Never rewrite an already-applied production migration to change history. Add a new migration.

Security-sensitive database functions should:

1. derive caller identity from the authenticated session;
2. validate role and phase server-side;
3. use explicit locking where concurrent writes can violate invariants;
4. use exact numeric types for financial-style state;
5. revoke unsafe default execution privileges;
6. use hardened search paths;
7. remain idempotent where retries are expected.

## Definition of Done

A change is complete only when code, tests, migrations, generated types, and documentation agree with one another. "Works locally" is not sufficient for changes that affect event integrity.
