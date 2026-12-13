# Engineering Standards — VENTRIX

**Platform**: VENTRIX | **Competition**: Equity Wars | **Authoritative Spec**: `Equity_Wars_Exchange_PRD.pdf` (v1.0)

## 1. Language, Typing & Formatting

- **TypeScript Strict Mode**: Enable `"strict": true`, `"noUncheckedIndexedAccess": true`, and `"exactOptionalPropertyTypes": true` in `tsconfig.json`. Prohibit `any` and unsafe type assertions without a documented justification.
- **Formatting & Linting**: Use ESLint and Prettier (`ENGINEERING_DECISION`) enforced in pre-commit/CI checks.
- **Naming Conventions**:
  - Database tables, columns, and RPCs: `snake_case` matching PRD Section 6 (`event_state`, `available_ec`, `get_my_turn_view`).
  - TypeScript types/interfaces: `PascalCase`; functions/variables: `camelCase`; constants: `UPPER_SNAKE_CASE`.
  - Next.js App Router routes: `/login`, `/leaderboard`, `/team`, `/team/gauntlet`, `/team/build`, `/team/arena`, `/judge/round-2`, `/judge/round-3`, `/admin/control`, `/admin/market`, `/admin/ledger`.

## 2. Separation of Responsibilities

Maintain strict module boundaries inside the modular monolith:
1. **Presentation (`src/app/**`, `src/components/**`)**: UI rendering, accessibility, responsive layout, and Zustand client state. Zero direct SQL or business-formula duplication.
2. **Validation (`src/lib/validation/**`)**: Zod schemas at every Server Action and Route Handler boundary.
3. **Domain Logic (`src/modules/<domain>/**`)**: Single authoritative TypeScript implementation of scoring/cap-table helpers (mirroring PostgreSQL constraints/RPCs).
4. **Data Access & RPCs (`supabase/migrations/**`, `src/lib/supabase/**`)**: Version-controlled SQL migrations, RLS policies, and typed RPC wrappers routed through Supavisor (port `6543`).

## 3. Error Handling & Idempotency

- Return structured error objects (`{ code, message, retryable }`) from Server Actions and RPCs; never leak raw stack traces or internal DB details to clients.
- Guard all critical mutations against duplicate submissions using database unique constraints (`UNIQUE(team_id, turn_number)`) and row-locked state checks (`status = 'PENDING'`).

## 4. Environment & Secrets Management

- Never commit `.env.local` or live keys.
- Maintain a placeholder-only `.env.example` documenting `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `DATABASE_URL` (Supavisor 6543), and optional Google Sheets / Live Stage URLs.

## 5. Change Control & Verification

- **Database Migrations**: All schema, RLS, and RPC changes must be version-controlled SQL migrations—never manual dashboard edits in production.
- **Protected Operations**: Explicit user approval is required before destructive DB resets, paid infrastructure upgrades (Supabase Pro), or production deployments.
- **Verification**: Report only actually executed test results; mark unexecuted checks `NOT_RUN`.


## Realtime Resilience Standards (EWE-015)

- All live client surfaces must reconcile via `useResilientReconcile()` against authoritative PostgreSQL RPCs or server refresh; never treat Broadcast payloads as authoritative state.
- Mutations must never be blindly retried without server idempotency keys, `UNIQUE` constraints, or `SELECT ... FOR UPDATE` state guards.
- Subscriptions and `window`/`document` listeners must clean up deterministically on unmount.


## Security Headers & Dependency Hygiene (EWE-016)

- Maintain HTTP security headers in `next.config.ts` (`X-Content-Type-Options`, `Referrer-Policy`, `X-Frame-Options`, `Permissions-Policy`, `Content-Security-Policy` frame-ancestors).
- Every new `SECURITY DEFINER` function must explicitly `REVOKE ALL FROM PUBLIC, anon` and `SET search_path = ''`.


## Dynamic Scenario Versioning Standards (EWE-018)

- Any future changes to the Round 1 parameter generator must increment `generation_version` (e.g., `R1_DYNAMIC_V2`) and never mutate previously persisted `r1_team_scenarios` rows.


## UI & Design System Standards (EWE-019)

- All financial numbers, EC balances, equity percentages, countdown timers, and leaderboard scores must use `.tabular-financial` with `JetBrains Mono` (`font-mono`).
- Use shared `src/components/ventrix/` primitives (`VentrixShell`, `VentrixPanel`, `VentrixStatus`, `VentrixMetric`, `VentrixFinancialMetric`, `VentrixTimer`, `VentrixErrorState`, `VentrixSuccessState`) across routes rather than duplicating ad-hoc card/badge styling.
- Only 100% free/open-source UI libraries, icons, and fonts may be added to the repository.
