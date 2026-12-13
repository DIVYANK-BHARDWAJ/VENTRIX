# System Architecture — VENTRIX

**Platform**: VENTRIX | **Competition**: Equity Wars | **Authoritative Spec**: `Equity_Wars_Exchange_PRD.pdf` (v1.0)

## 1. Architectural Model

VENTRIX adopts a **Modular Monolithic Architecture** (`ENGINEERING_DECISION`) built on **Next.js 16 (App Router, strict TypeScript)** deployed on Vercel and **Supabase (PostgreSQL 16, Auth, Atomic RPCs, Realtime Broadcast)** (`PRD_REQUIREMENT`, Page 1 & Page 5).

- **Unified Deployable**: All UI routes (`/login`, `/leaderboard`, `/team/*`, `/judge/*`, `/admin/*`), Server Actions / Route Handlers, and domain modules reside in one repository.
- **PostgreSQL as Single Source of Truth**: Competition phase, timers, team status, Round 1 vitals, submissions, wallets, escrow, equity pools, `transactions_ledger`, `judge_scores`, and final rankings are authoritative in PostgreSQL.
- **Database-Layer Atomicity**: Critical state transitions and financial mutations execute inside PostgreSQL `SECURITY DEFINER` RPCs with row-level locking (`SELECT ... FOR UPDATE`).

## 2. System Architecture Diagram

```mermaid
flowchart TD
    subgraph Clients["Connected Clients (300+ Concurrent)"]
        P["Participants (CEO, CTO, CFO, CMO)"]
        J["Judges (6-10)"]
        A["Admins (3-5)"]
        S["Spectators / Public"]
    end

    subgraph Edge["Vercel / Next.js 16 App Router"]
        MW["Auth & Role-Gate Middleware"]
        UI["UI Routes (/team, /judge, /admin, /leaderboard)"]
        API["Server Actions & Route Handlers (Zod Validated)"]
        EXT["External Stage Link (Discord / Meet)"]
    end

    subgraph Supa["Supabase Platform (Pro Tier)"]
        AUTH["Supabase Auth (JWT)"]
        POOL["Supavisor Pooler (Port 6543)"]
        RT["Realtime Broadcast Channels"]
        subgraph PG["PostgreSQL 16"]
            RLS["Row-Level Security (RLS)"]
            RPC["Atomic SECURITY DEFINER RPCs"]
            TBL["Core Tables & Append-Only Ledger"]
        end
    end

    subgraph Ops["Backups & Exports"]
        CSV["Admin CSV Export API"]
        GS["Scheduled Google Sheets Sync"]
    end

    Clients --> MW --> UI
    UI --> API
    Clients <--> RT
    UI -.-> EXT
    API --> POOL --> PG
    Clients --> AUTH
    RPC --> RT
    API --> CSV
    API --> GS
```

## 3. Event State Machine

Governed by the `event_state` singleton row (`id = 1`) and broadcast to all clients via Supabase Realtime (`PRD_REQUIREMENT`, Page 2 & Page 5):

```mermaid
stateDiagram-v2
    [*] --> LOBBY
    LOBBY --> R1_ACTIVE : Admin starts Round 1 (Turns 1-8)
    R1_ACTIVE --> R1_ELIMINATION_LOCKED : Turn 8 resolved & Top 12 locked
    R1_ELIMINATION_LOCKED --> R2_BUILD : Admin opens Round 2 Build
    R2_BUILD --> R2_JUDGING : Build submission closes
    R2_JUDGING --> R3_ARENA_LIVE : Top 10 (r2_advance_limit) promoted & 1000 EC wallets initialized
    R3_ARENA_LIVE --> R3_MARKET_FROZEN : Admin freezes market (pending bids auto-expire & refund)
    R3_MARKET_FROZEN --> RESULTS_PUBLISHED : Multipliers locked & final 100-pt scores/awards computed
    RESULTS_PUBLISHED --> [*]
```

## 4. Module Boundaries & Responsibilities

| Module | Primary Responsibility | Key Data / Interfaces |
| --- | --- | --- |
| **Authentication** | Individual user sign-in via Supabase Auth (email/password or magic link); session JWT validation | `auth.users`, `/login` |
| **Authorization** | Enforces `PARTICIPANT`, `JUDGE`, `ADMIN`, derived `SPECTATOR`, and `CEO/CTO/CFO/CMO` gates at middleware, server, and RLS/RPC layers | `profiles`, RLS policies |
| **Team Management** | Team creation/seeding, `team_code` onboarding, unique role-slot claiming (`UNIQUE (team_id, team_role)`) | `teams`, `profiles` |
| **Event State Management** | Manages `event_state` singleton, phase transitions, Round 1 turn timer, Round 3 pitch timer (`PITCH/QA/NEGOTIATE/IDLE`), and `wallets_frozen` | `event_state` |
| **Round 1 Simulation** | Serves role-gated intel via `get_my_turn_view(p_turn)`, records CEO lock + teammate Co-Sign (`submit_r1_decision`), resolves deterministic rule trees (`resolve_r1_turn`), applies Indecision Penalty (`-150 EC`, `-15%`) | `r1_scenarios`, `r1_submissions`, `teams` |
| **Round 1 Elimination** | Instant mid-round knockout (`R_t <= 0 OR S_t <= 0`), computes `V_R1`, breaks ties by `\bar{T}_rem`, promotes Top 12 (`QUALIFIED_R2`), normalizes to 20-pt scale (10-pt floor) | `teams.status`, `r1_survival_score`, `r1_normalized_score` |
| **Round 2 Submissions** | Captures Startup Profile, Prototype/Demo & Pitch Deck URLs, financial offer (`V_pre`, `E_max` 1–49%, `I_min >= 50 EC`), computes `V_post` & `I_target` | `startups`, `/team/build` |
| **Judge Evaluation** | Split-screen Round 2 rubric (30 pts), Round 3 Pitch (20 pts) & Performance (10 pts), Investor Dossier (12 pts), and Multiplier (`2.0x/1.5x/1.0x/0.75x`) while hiding live bid hype | `judge_scores`, `startups.assessment_band`, `/judge/*` |
| **Round 3 Investment Trading** | Manages offer lifecycle (`PENDING`, `COUNTERED`, `ACCEPTED`, `REJECTED`, `WITHDRAWN`, `EXPIRED`) and mandatory rationale (`>= 15` chars) | `offers`, `/team/arena` |
| **Wallet & Escrow Management** | Enforces non-negative `available_ec` / `reserved_ec`, atomic escrow reservation, deduction on accept, refund on reject/withdraw/expire, and `wallets_frozen` checks | `teams`, `place_investment_offer`, `accept_investment_offer`, `withdraw_or_reject_offer` |
| **Portfolio Valuation** | Freezes market, auto-expires `PENDING` bids, computes `Portfolio Value_i`, `Portfolio Bonus_i` (0–8), and `Score_inv,i` (0–20) | `freeze_and_reconcile_market`, `teams.final_portfolio_value` |
| **Leaderboard & Awards** | Computes `Total Score_i` (100 pts) and 5 automated awards (Champion, Best Startup, Master Investor, Most Innovative, Best Pitch); serves public/spectator view | `/leaderboard` |
| **Realtime Synchronization** | Emits lightweight Broadcast events (`phase_changed`, `turn_started`, `market_shock`, `cap_table_updated`) from server RPCs/actions; triggers client snapshot reconciliation on reconnect | Supabase Realtime Broadcast |
| **Administration** | Phase transitions, R1 turn launcher, R3 pitch queue, Breaking News / Market Shock composer, Angel Bonus, Wallet Freeze kill switch, audited reversals | `/admin/control`, `/admin/market`, `/admin/ledger` |
| **Audit Logging** | Append-only financial ledger (`INVESTMENT`, `ADMIN_REVERSAL`, `ANGEL_BONUS`) and administrative action records | `transactions_ledger` |
| **Observability** | Structured server logging, RPC latency/error tracking, DB CPU & pooler monitoring, and client disconnect telemetry | Server logs, Supabase metrics |
| **Testing & Recovery** | Automated simulation/concurrency test harnesses, CSV export API, scheduled Google Sheets sync, and outage reconciliation runbooks | `/api/admin/export`, Vitest/Playwright/k6 |

## 5. Concurrency, Locking & Realtime Strategy

1. **Supavisor Transaction Pooling**: All Next.js server queries route through Supavisor (port `6543`) to prevent connection exhaustion during turn-end or pitch-end bursts (`PRD_REQUIREMENT`, Page 5).
2. **Deterministic Row Locking**: Multi-row RPCs (`accept_investment_offer`) acquire `SELECT ... FOR UPDATE` locks in consistent order (`offers` -> `startups` -> `teams` in UUID order) to prevent deadlocks.
3. **Client Submission Jitter**: Round 1 auto-submissions at `00:00` apply `0–1500ms` random client jitter to smooth thundering-herd spikes (`PRD_REQUIREMENT`, Page 5).
4. **Idempotency (`ENGINEERING_DECISION`)**: Critical mutations (`submit_r1_decision`, `place_investment_offer`, `accept_investment_offer`) must be idempotent against duplicate network deliveries via unique constraints (`UNIQUE(team_id, turn_number)`) and status-guarded `UPDATE`/`FOR UPDATE` checks.
5. **Realtime Broadcast & Reconnect Reconciliation**: Clients never subscribe to `postgres_changes` on high-write tables. Broadcast payloads signal state changes; on WebSocket reconnect or browser refresh, clients fetch an authoritative server snapshot and reconcile Zustand store state.

## 6. Database Migration & Precision Policy (EWE-003)

- **Version-Controlled Migrations**: Schema changes live in `supabase/migrations/` (`20261211025600_initial_schema.sql`), paired with local workflow scripts (`db:start`, `db:stop`, `db:reset`, `db:types`).
- **Financial Precision (`DEC-013`)**: All EC balances/amounts use `NUMERIC(12,2)`, valuations use `NUMERIC(14,2)`, equity/scores use `NUMERIC(5,2)`, and multipliers use `NUMERIC(3,2)`. `FLOAT`/`REAL` types are prohibited.
- **V1 Offer Model (`DEC-012` / `OQ-008`)**: Counter-offers (`COUNTERED` status) are deferred from V1 and omitted from `offers`.
- **Ledger Integrity (`DEC-007` / `OQ-016`)**: `transactions_ledger` allows `offer_id`, `target_startup_id`, and `equity_pct` to be `NULL` for `ANGEL_BONUS`, while enforcing all three as `NOT NULL` for `INVESTMENT`.
- **Auth & RLS Foundation (`DEC-014` / `DEC-015`)**: `20261212002000_auth_and_rls.sql` provisions `profiles` via `on_auth_user_created` (`PARTICIPANT` default, nullable `full_name`) and enables deny-by-default RLS across all 10 tables, paired with `src/proxy.ts` session refresh and `server-only` guards in `src/modules/auth/server/guards.ts`.
- **Participant Onboarding & Shell (EWE-005)**: `20261212004000_team_onboarding_rpcs.sql` provides `get_team_role_availability` and `join_team_and_claim_role`, consumed by Server Actions in `src/modules/teams/server/actions.ts` to power `/team/onboarding` and the authenticated `/team` shell (`ParticipantShell`, `TeamOverview`).
- **Global Event State Machine (EWE-006)**: `20261212005500_event_state_machine.sql` adds `event_state_transitions` and hardened RPCs (`get_event_snapshot`, `transition_event_phase`, `set_r1_turn_state`, `set_pitch_state`) enforcing strict forward transitions (`LOBBY` -> `RESULTS_PUBLISHED`), deterministic phase normalization, and PostgreSQL `NOW()` server-time authority across `/admin`, `/team`, and `/judge`.
- **Round 1 Simulation Engine (EWE-007)**: `20261212010500_round_one_engine.sql` adds `r1_submissions.resolved_at`, seeds the 8-turn deterministic scenario bank (`PLAYBOOK`, `SLIDER`, `TERM_SHEET`, `AUCTION`), and provides `get_my_turn_view`, `get_r1_team_vitals`, `submit_r1_decision` (CEO-only + server `time_remaining_ms`), `cosign_r1_decision` (teammate idempotent co-sign), `resolve_r1_turn` (idempotent + Indecision Penalty), and `get_r1_turn_debrief` powering `/team/gauntlet`.
- **Round 1 Elimination & Variable Team Count Principle (EWE-008)**: `20261212012000_round_one_finalization.sql` adds `teams.r1_rank`, `r1_finalizations`, `finalize_round_one()`, `get_r1_results()`, and guards `R1_ELIMINATION_LOCKED -> R2_BUILD`. The competition engine operates strictly on the runtime number of eligible teams (50 teams is a simulation fixture only) and advances `LEAST(event_state.r1_advance_limit, survivor_count)` teams.

## Round 2 Submission & Judgeable Set Architecture (EWE-009 / EWE-009R1)

- All Round 2 startup mutations execute through `public.upsert_round_two_startup()` (`SECURITY DEFINER`, `SET search_path = ''`) locking the team row `FOR UPDATE` and enforcing `QUALIFIED_R2`, `R2_BUILD`, `r2_submission_ends_at`, safe URLs, and `min_investment_ec <= target_investment`.
- `public.get_round_two_judgeable_startups()` (`JUDGE`/`ADMIN` only, `R2_JUDGING`+) exposes only `READY` startups belonging to `QUALIFIED_R2` teams.

## Round 2 Finalization Architecture (EWE-010R1)

- `public.finalize_round_two()` locks `event_state` `FOR UPDATE`, validates `J >= 1` and per-team `J * Q` coverage, writes immutable `public.r2_results` and `public.r2_finalizations`, updates `teams.status` (`QUALIFIED_R3` / `ELIMINATED_R2`), and is idempotent.
- `submit_round_two_score()` acquires `event_state` `FOR SHARE` and rejects mutations once `r2_finalizations` exists (`ROUND_TWO_FINALIZED`).
- `transition_event_phase('R3_ARENA_LIVE')` requires `r2_finalizations` (`ROUND_TWO_NOT_FINALIZED`).

## Round 3 Wallet, Escrow & Trading Foundation (EWE-011)

- **Wallet Initialization**: `initialize_round_three_wallets()` funds `QUALIFIED_R3` teams (`1,000.00 EC` default, `0.00 EC` reserved) idempotently via `public.r3_wallet_initializations`.
- **Escrow & Settlement**: `place_investment_offer()` reserves `amount_ec` from `available_ec` into `reserved_ec`; `withdraw_or_reject_offer()` refunds `reserved_ec -> available_ec`; `accept_investment_offer()` consumes `reserved_ec`, deducts `startups.remaining_equity_pct`, and appends an immutable `INVESTMENT` row to `public.transactions_ledger`.
- **Market Freeze**: `freeze_and_reconcile_market()` (and `transition_event_phase('R3_MARKET_FROZEN')`) atomically expires all `PENDING` offers and refunds `reserved_ec -> available_ec`.
- **Open Question**: `OQ-024` (`HIGH`) tracks whether `accept_investment_offer` should be restricted to `CEO`-only or remain open to any `QUALIFIED_R3` target founder-team member.

## Live Arena Market Rules Formalization (EWE-012R1 / OQ-025..028)

- **Pitch Order (`DEC-032`)**: Deterministic shuffled `public.r3_pitch_sequence` seeded from `r2_finalizations` (`md5(seed || ':' || startup_id)`), persisted once and immutable.
- **NEGOTIATE-Only & Current-Startup-Only (`DEC-033`, `DEC-034`)**: `place_investment_offer`, `accept_investment_offer`, and `withdraw_or_reject_offer` require `pitch_stage = 'NEGOTIATE'` (`INVESTMENT_WINDOW_CLOSED`) and `target_startup_id = active_pitch_startup_id` (`STARTUP_NOT_CURRENTLY_TRADING`).
- **Slot-End Expiry (`DEC-035`)**: Closing `NEGOTIATE` (`ADVANCE_STAGE` or `NEXT_PITCH`) atomically expires all `PENDING` offers for that startup and refunds `reserved_ec -> available_ec` via `_close_active_pitch_slot()`.


## Admin Control Tower Architecture (EWE-013)

- **Snapshot RPC (`20261213010000_admin_control_tower_snapshot.sql`)**: `public.get_admin_control_tower_snapshot()` returns `phase_status`, `team_counts`, `round_one`, `round_two`, `judging`, `round_three` (including `market`), and `audit_timeline` (last 30 events across `event_state_transitions`, `r1_finalizations`, `r2_finalizations`, `r3_wallet_initializations`, and `r3_pitch_sequence`).
- **Action & Warning Derivation (`src/modules/admin/utils/helpers.ts`)**: `deriveAdminWarnings()` and `deriveAdminActionAvailability()` compute advisory UI state from the authoritative server snapshot, while PostgreSQL RPCs remain the final authority for all state and financial guards.
- **Multi-Admin & Reconnect Safety**: Broadcast hints (`subscribeArenaBroadcast`) trigger `getAdminControlTowerSnapshotAction()` re-fetch; stale admin actions rejected by PostgreSQL automatically reconcile the UI snapshot.


## Final Scoring & Leaderboard Architecture (EWE-014)

- **Immutable Result Tables (`20261213020000_final_scoring_and_awards.sql`)**: `competition_finalizations`, `final_results`, and `award_results`.
- **Authoritative Finalization**: `finalize_competition_results()` (`ADMIN`-only `SECURITY DEFINER`) validates `R3_MARKET_FROZEN`, `wallets_frozen = TRUE`, R1/R2 finalizations, zero `PENDING` offers, zero `reserved_ec`, all startup `assessment_band` assignments, and complete `3 * J * F` Round 3 judge scorecards before computing deterministic `NUMERIC` standings and awards.
- **UI**: [final-leaderboard-view.tsx](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/src/modules/leaderboard/components/final-leaderboard-view.tsx) (`/leaderboard`), [judge-round-three-workspace.tsx](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/src/modules/leaderboard/components/judge-round-three-workspace.tsx) (`/judge/round-3`), and Admin Final Scoring panel.


## Final Scoring Tie-Break & Zero-Finalist Alignment (EWE-014R1)

- Updated `finalize_competition_results()` in `20261213030000_final_scoring_tie_breaks.sql` to enforce `DEC-037`, `DEC-038`, and `DEC-039`.


## Realtime Recovery & Resilience Architecture (EWE-015)

- **Hint-Only Broadcast (`src/modules/realtime/client/arena-channel.ts`)**: `subscribeArenaBroadcast()` delivers non-authoritative hints (`pitch_changed`, `market_changed`, `offer_changed`, `phase_changed`, `turn_changed`, `results_published`) and socket connection state (`live`, `reconnecting`, `offline`, `syncing`).
- **Standardized Reconcile Coordinator (`src/modules/realtime/client/use-resilient-reconcile.ts`)**: `createReconcileCoordinator()` + `useResilientReconcile()` coalesce concurrent triggers (`1` active + max `1` trailing), apply exponential backoff (`1.5s..15s`) with bounded `25%` jitter, subscribe to `focus`, `visibilitychange`, `online`/`offline`, and jittered periodic fallback (`15s` live surfaces / `30s` leaderboard).
- **Freshness & Clock Drift**: `isFreshServerTimestamp()` discards out-of-order stale snapshots, and `computeServerClockOffsetMs()` anchors countdowns to `serverNow` so `+5m`/`-5m` local clock drift cannot alter deadlines.


## Security & Hardening Architecture (EWE-016)

- **Security Headers (`next.config.ts`)**: Configured `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`, `Permissions-Policy: camera=(), microphone=(), geolocation=()`, and `Content-Security-Policy: frame-ancestors 'none'; base-uri 'self'; form-action 'self';`.
- **Least-Privilege RLS Helpers (`20261213040000_security_hardening_ewe016.sql`)**: Revoked `PUBLIC` and `anon` `EXECUTE` privileges on `current_system_role()` and `current_team_id()`, restricting execution to `authenticated`.


## Production Readiness & Provisioning Architecture (EWE-017)

- `GET /api/health` (`src/app/api/health/route.ts`) verifies DB reachability without leaking secrets or internal schema.
- `public.admin_provision_teams(p_teams JSONB)` and `public.get_pre_event_readiness()` (`20261213050000_production_readiness_and_provisioning.sql`) enforce `ADMIN`-only team provisioning during `LOBBY` and 13-point pre-event readiness validation.


## Dynamic Round 1 Scenario Architecture (EWE-018)

- `public.r1_team_scenarios` (`20261213060000_r1_dynamic_team_scenarios.sql`) persists deterministic per-team scenarios (`R1_DYNAMIC_V1`).
- `initialize_round_one_team_scenarios()` is `ADMIN`-only, `LOBBY`-only, and idempotent (`ON CONFLICT DO NOTHING`).
- `AdminControlTower` exposes `Init Dynamic R1 Scenarios` (`adminInitializeR1DynamicScenariosAction`).


## UI Component & Design System Layer (EWE-019)

- **Shared Presentation Primitives**: `src/components/ventrix/index.tsx` and `src/components/ventrix/shell.tsx` provide consistent dark-first terminal shells, panels, financial/metric cards, live indicators, timers, and state feedback across all 12 routes without coupling to domain logic.
- **Design Tokens**: `src/app/globals.css` defines `--surface-1`..`3`, `--positive`, `--negative`, `--warning`, `--strategic`, `--border-strong`, `.tabular-financial`, and `.ventrix-grid-bg`.


## Staff & Access Module (`src/modules/staff`) (EWE-020)

- **Routes**: `/setup/bootstrap-admin` (one-time setup) and `/admin/staff` (`ADMIN`-only IAM workspace).
- **Database**: `20261213070000_staff_provisioning_and_access.sql` adds `profiles.is_active`, `public.staff_audit_logs`, and hardened `SECURITY DEFINER` staff RPCs.
- **Self-Service Team Creation (`EWE-020R3`)**: `20261213090000_participant_self_service_team_creation.sql` adds `create_team_and_claim_ceo(p_team_name, p_display_name)` (`LOBBY`-only, atomic `teams` insert + `CEO` profile assignment + `TEAM_CREATED_BY_PARTICIPANT` audit).
- **Round 1 Advanced Cases (`EWE-021`)**: `teams.r1_archetype` and `teams.r1_modifiers` store deterministic archetype and cross-turn strategic modifiers; `admin_get_r1_simulation_overview()` exposes team states and active modifiers to Admins without leaking hidden role intel.
