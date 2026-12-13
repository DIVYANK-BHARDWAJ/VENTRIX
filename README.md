# VENTRIX — Equity Wars Exchange (EWE)

**Build. Survive. Invest. Dominate.**

VENTRIX is a real-time, multiplayer startup competition and virtual investment platform currently being developed to operate the **Equity Wars** competition.

## 1. Project Identity

| Attribute | Value |
| --- | --- |
| **Platform / Software Brand** | VENTRIX |
| **Competition Name** | Equity Wars |
| **Event Specification** | Equity Wars Exchange (EWE) |
| **Application Identifier** | `equity-wars` |
| **Repository Name** | `equity-wars-exchange` |
| **Initial Version** | `1.0.0` |
| **PRD Version** | `v1.0 (50+ Team Online Scale)` |
| **Organiser** | Innovation & Innovative Council |
| **Status** | Phase 1 — Project Initialization & Engineering Foundation (Documentation Complete; Implementation Not Started) |

## 2. Competition Overview

VENTRIX digitizes the Equity Wars core loop—*Build a Solution -> Present Its Value -> Attract Investment -> Make Smart Investments*—across a three-round progressive elimination funnel for **50+ teams (200–250+ participants)**, **6–10 judges**, **3–5 administrators**, and **spectators** (**300+ concurrent WebSocket connections**):

1. **Round 1 — The Genesis (*The Founder's Gauntlet*)**: 50+ teams enter an 8-turn, zero-manual-judging, asymmetric-role ("Fog of War") startup survival simulation. Weak teams go bankrupt live; the Top 12 surviving teams (`r1_advance_limit`) advance. (20 Points)
2. **Round 2 — The Build & Value**: Top 12 teams build MVPs/prototypes, declare pre-money valuations and equity pools (`1%–49%`), and are scored digitally by judges. The Top 8–10 teams (`r2_advance_limit`, default 10) advance. (30 Points)
3. **Round 3 — The Equity Arena**: Finalists pitch live on a globally synced timer (`4:00 / 2:00 / 1:00`), negotiate equity, and invest virtual **Equity Credits (EC)** (zero real-world monetary value) using an atomic escrow engine, followed by judge-assigned valuation multipliers (`2.0x`, `1.5x`, `1.0x`, `0.75x`). (50 Points)

## 3. Architecture Overview

VENTRIX uses a **modular monolithic architecture** deployed on **Vercel** and **Supabase**:

- **Frontend**: Next.js 16 (App Router, strict TypeScript), Tailwind CSS, shadcn/ui, Zustand, Recharts.
- **Backend & Data**: Supabase (PostgreSQL 16, Supabase Auth, `SECURITY DEFINER` / atomic PostgreSQL RPC functions, Supavisor transaction pooling on port 6543, and Supabase Realtime Broadcast).
- **Live Pitch Stage**: External Discord Stage / Google Meet link embedded in the Arena header (or LiveKit Cloud).
- **Backups & Exports**: Admin CSV Export API and Scheduled Google Sheets Sync.

## 4. Documentation Index

| Document | Purpose |
| --- | --- |
| [AGENTS.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/AGENTS.md) | Persistent repository-level engineering instructions for coding agents |
| [docs/PRODUCT_REQUIREMENTS.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/PRODUCT_REQUIREMENTS.md) | Structured, source-traceable requirements extracted from `Equity_Wars_Exchange_PRD.pdf` |
| [docs/ARCHITECTURE.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/ARCHITECTURE.md) | System architecture, module boundaries, concurrency model, and Mermaid diagrams |
| [docs/ENGINEERING_STANDARDS.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/ENGINEERING_STANDARDS.md) | TypeScript, validation, database, error handling, and workflow standards |
| [docs/IMPLEMENTATION_ROADMAP.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/IMPLEMENTATION_ROADMAP.md) | 18 dependency-aware implementation phases with measurable acceptance gates |
| [docs/SECURITY_MODEL.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/SECURITY_MODEL.md) | Trust boundaries, RBAC, RLS, `SECURITY DEFINER` hardening, and financial invariants |
| [docs/OPEN_QUESTIONS.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/OPEN_QUESTIONS.md) | Requirements gaps, ambiguities, contradictions, and proposed resolutions awaiting approval |
| [docs/TESTING_STRATEGY.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/TESTING_STRATEGY.md) | Unit, integration, database, security, E2E, concurrency, load, and recovery testing |
| [docs/DECISION_LOG.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/DECISION_LOG.md) | Architectural and engineering decisions with rationale and approval status |
| [docs/REQUIREMENTS_TRACEABILITY.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/REQUIREMENTS_TRACEABILITY.md) | End-to-end mapping from PRD sections to requirement IDs, phases, and verification |

## 5. Local Development Setup

### Prerequisites

- Node.js `v24.x` (tested on `v24.14.0`)
- npm `11.x` (tested on `11.9.0`)

### Installation & Environment

1. Install dependencies:
   ```bash
   npm install
   ```
2. Copy `.env.example` to `.env.local` and populate public and server-only Supabase values when provisioning begins in Phase 3+:
   ```bash
   cp .env.example .env.local
   ```
3. Start the local development server:
   ```bash
   npm run dev
   ```

### Available npm Scripts

| Script | Purpose |
| --- | --- |
| `npm run dev` | Start Next.js development server |
| `npm run build` | Build production bundle |
| `npm run start` | Start production server |
| `npm run typecheck` | Run strict TypeScript check (`tsc --noEmit`) |
| `npm run lint` | Run ESLint across the repository |
| `npm run test` | Run Vitest in watch mode |
| `npm run test:run` | Execute Vitest unit/component tests once |
| `npm run test:coverage` | Run Vitest with v8 coverage report |
| `npm run test:e2e` | Run Playwright end-to-end tests |
| `npm run format` | Format source files with Prettier |
| `npm run format:check` | Verify Prettier formatting |
| `npm run db:start` | Start local Supabase stack (requires Docker) |
| `npm run db:stop` | Stop local Supabase stack |
| `npm run db:reset` | Reset local DB and apply all migrations |
| `npm run db:types` | Generate TypeScript types from local DB |

## 6. Current Status

- **Phase 1 (EWE-001R1)**: Foundation documentation complete.
- **Phase 2 (EWE-002)**: Application scaffolding, modular monolith boundaries, shadcn/ui foundation, strict TypeScript, Prettier, Vitest, and Playwright configuration complete.
- **Phase 3 (EWE-003 / EWE-003R1)**: Local Supabase stack verified (`PostgreSQL 17.11`), initial schema migration (`20261211025600_initial_schema.sql`) applied cleanly via `npm run db:reset`, all 26 live SQL invariant tests passed (`supabase/tests/schema_verification.sql`), and `src/types/database.generated.ts` generated via `npm run db:types`.
- **Phase 4 (EWE-004 / EWE-004R1)**: Supabase browser/server/admin client boundaries, Zod env validation, Next.js 16 `src/proxy.ts` session refresh, `20261212002000_auth_and_rls.sql` (profile trigger + deny-by-default RLS on all 10 tables), server auth guards, `/login` + guarded `/team`, `/judge`, `/admin` placeholders, live Auth/JWT & 18-case RLS verification (`supabase/tests/rls_verification.sql`), repeatability `db:reset`, and regenerated `src/types/database.generated.ts` all verified.
- **Phase 5 (EWE-005)**: Hardened `SECURITY DEFINER` onboarding RPCs (`get_team_role_availability`, `join_team_and_claim_role`), `/team/onboarding` & `/team` participant shell (`ParticipantShell`, `TeamOverview`, `logoutAction`), live 17-case SQL onboarding tests, simultaneous concurrency race test (`1` winner / `1` `ROLE_ALREADY_CLAIMED`), and component/unit tests all verified.
- **Phase 6 (EWE-006)**: Global Event State Machine (`20261212005500_event_state_machine.sql`) with `event_state_transitions` audit table, `get_event_snapshot`, `transition_event_phase`, `set_r1_turn_state`, `set_pitch_state`, `/admin` `EventControlCard`, `/team` & `/judge` live phase labels, 26-case SQL verification, and Admin transition race test (`1` winner / `1` `INVALID_TRANSITION` / `1` audit row) all verified.
- **Phase 7 (EWE-007 / EWE-007R1)**: Round 1 Simulation Engine (`20261212010500_round_one_engine.sql`) with 8-turn deterministic scenarios, `get_my_turn_view`, `get_r1_team_vitals`, `submit_r1_decision`, `cosign_r1_decision`, `resolve_r1_turn`, `get_r1_turn_debrief`, `/team/gauntlet` role-asymmetric UI, 30-case SQL verification, 11-case Turn 8 tie-break suite, concurrency race tests, and 50-team simulation all verified.
- **Phase 8 (EWE-008)**: Round 1 Elimination, Survival Valuation & Qualification (`20261212012000_round_one_finalization.sql`) with `r1_finalizations` audit table, `finalize_round_one()` (set-based `VR1`, timing tie-break, dynamic `LEAST(r1_advance_limit, survivors)`, `10–20` / `15.00` normalization), `get_r1_results()`, R2 transition guard, dynamic `RoundOneLeaderboard`, 35-case SQL suite, and 8/20/50/80/250-team scale benchmarks all verified.
- **Next Phase**: `EWE-009` — Round 2 Startup Submission & Valuation.


## Admin Control Tower (EWE-013)

- **Unified Command Surface (`/admin`)**: [AdminControlTower](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/src/modules/admin/components/admin-control-tower.tsx) unifies Global Phase Control, Round 1, Round 2 Submissions, Judging Progress, Round 3 Initialization, Live Arena Controls, Market Freeze & Reconciliation, Operational Warnings, Action Availability Matrix, and Audit Timeline.
- **Single-Call Snapshot**: `get_admin_control_tower_snapshot()` (`ADMIN`-only `SECURITY DEFINER`) aggregates all competition counts and audit events in one PostgreSQL pass without N+1 queries.
- **Downstream Scope**: `RESULTS_PUBLISHED` (final portfolio valuation, judge multiplier, investment strategy score, grand total scoring, and awards) remains disabled until **EWE-014**.


## Final Scoring, Leaderboard & Awards (EWE-014)

- **100-Point Grand Total**: `Round 1 (0–20) + Round 2 (0–30) + Round 3 Pitch (0–20) + Investment Strategy (0–20: 0–12 Judge Dossier + 0–8 Portfolio Bonus) + Performance (0–10)`.
- **Portfolio Valuation & Normalization**: `Available EC + SUM(Accepted Investment EC * Target Startup Multiplier)` (`2.0x / 1.5x / 1.0x / 0.75x`), with `4.00 / 8.00` equality midpoint (`OQ-006` / `DEC-008`).
- **Routes**: `/judge/round-3` (Round 3 Judge Portal) and `/leaderboard` (Final Standings & 5 Automated Awards, gated on `RESULTS_PUBLISHED`).


## Production Deployment & Event Rehearsal (EWE-017)

- **Health Endpoint**: `GET /api/health` ([route.ts](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/src/app/api/health/route.ts)) reports safe operational status (`ok`/`degraded`, `commitSha`, `dbReachable`, `serverTimestamp`) with `Cache-Control: no-store`.
- **Operations Documentation**: [PRODUCTION_RUNBOOK.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/PRODUCTION_RUNBOOK.md) and [EVENT_DAY_CHECKLIST.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/EVENT_DAY_CHECKLIST.md).
- **Pre-Event Readiness & Provisioning**: `admin_provision_teams(p_teams)` and `get_pre_event_readiness()` (`20261213050000_production_readiness_and_provisioning.sql`).


## Dynamic Round 1 Team-Specific Scenario Engine (EWE-018)

- **Version & Seed**: `R1_DYNAMIC_V1` seeded deterministically via `md5('R1_DYNAMIC_V1:' || team_id || ':' || turn_number)` inside PostgreSQL (`_generate_r1_team_scenario_payload`), requiring zero external/paid APIs.
- **Persistence & Immutability**: `public.r1_team_scenarios` (`UNIQUE(team_id, turn_number)`) stores each team's 8 resolved scenarios; `initialize_round_one_team_scenarios()` (`ADMIN`-only, `LOBBY`-only, idempotent) generates missing instances without rerolling existing teams.
- **Readiness Gate**: `get_pre_event_readiness()` requires `8/8` dynamic scenarios for every `ACTIVE_R1` team.


## VENTRIX Design System & UI Architecture (EWE-019)

- **Design System Spec**: See [docs/DESIGN_SYSTEM.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/DESIGN_SYSTEM.md).
- **Primitives**: `src/components/ventrix/index.tsx` and `src/components/ventrix/shell.tsx` implement the dark-first graphite financial/broadcast terminal UI (`Inter` + `JetBrains Mono`, `.tabular-financial`, semantic status pills, live badges, timers, and progress bars) using 100% free/open-source packages.


## Staff Provisioning & First-Admin Bootstrap (EWE-020)

- **Bootstrap Route**: `/setup/bootstrap-admin` provisions the initial `ADMIN` when `admin_count = 0` using server-only `VENTRIX_BOOTSTRAP_ADMIN_SECRET` and `bootstrap_claim_first_admin()`.
- **Staff Console**: `/admin/staff` (linked from `/admin` **Staff & Access**) lets authenticated `ADMIN` users create `ADMIN`/`JUDGE` accounts, manage roles, deactivate/reactivate access non-destructively, and reset temporary credentials. See [docs/STAFF_ACCESS_MANAGEMENT.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/STAFF_ACCESS_MANAGEMENT.md).
- **Participant Entry (`/join`) & Team Management (`/admin/teams`)**: Participants join passwordlessly via Supabase Anonymous Auth (`Team Code + Display Name + Role`), completely separated from Staff Login (`/login`). Admins provision teams and recover lost participant seats in `/admin/teams`.
- **Self-Service Team Creation (`/join`, EWE-020R3)**: Participants can choose **Create Team** (Team Name + Display Name → server-generated `EQT-XXXXXX` code, creator auto-assigned `CEO`) or **Join Team** (Team Code + Display Name + `CTO`/`CFO`/`CMO`).
