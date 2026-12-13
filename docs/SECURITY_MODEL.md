# Security & Financial Integrity Model — VENTRIX

**Platform**: VENTRIX | **Competition**: Equity Wars | **Authoritative Spec**: `Equity_Wars_Exchange_PRD.pdf` (v1.0)

## 1. Trust Boundaries

| Boundary | Trust Level | Enforcement Mechanism |
| --- | --- | --- |
| **Browser / Client (Zustand, React UI)** | **Untrusted** | All inputs validated with Zod; client-side timers, balances, and role views are display-only |
| **Next.js 16 Server / Middleware** | **Trusted (Application)** | Validates Supabase JWT, enforces route gates (`/team`, `/judge`, `/admin`), routes DB calls via Supavisor |
| **Supabase Auth** | **Trusted (Identity)** | Issues signed JWTs with `auth.uid()`; individual login per participant |
| **PostgreSQL RLS & `SECURITY DEFINER` RPCs** | **Authoritative (Data & Money)** | Enforces row-level visibility, role isolation, phase checks, and atomic financial invariants |
| **Service Role Key** | **Highly Privileged** | Server-only environment variable; never exposed to client bundles or browser |

## 2. Role-Based Access Control (RBAC)

- **System Roles (`profiles.system_role`)**: `PARTICIPANT`, `JUDGE`, `ADMIN`.
- **Team Roles (`profiles.team_role`)**: `CEO`, `CTO`, `CFO`, `CMO` — enforced unique per team via `UNIQUE (team_id, team_role)`.
- **Derived `SPECTATOR` Access**: Automatically derived when `teams.status IN ('ELIMINATED_R1', 'ELIMINATED_R2')`. Spectators are restricted to read-only access on `/leaderboard`, Breaking News ticker, and Round 3 Startup Directory.
- **Role Action Matrix**:
  - **Round 1**: `CTO`, `CFO`, `CMO` view only their role-specific intel; `CEO` locks decisions; at least one of `CTO`/`CFO`/`CMO` must co-sign.
  - **Round 2–3**: All 4 team members view shared workspace; only `CEO` or `CFO` may submit Round 2 declarations or execute Round 3 financial offers/acceptances.
  - **Judge**: Accesses `/judge/round-2` and `/judge/round-3`; isolated from live Round 3 investor bid counts and total EC raised.
  - **Admin**: Accesses `/admin/control`, `/admin/market`, `/admin/ledger`; controls phase transitions, turn launcher, Market Shock/Breaking News, Angel Bonus, Wallet Freeze, reversals, and exports.

## 3. Round 1 "Fog of War" & Fair-Play Isolation

- **Revoked Direct Access (`SEC-003`)**: Direct `SELECT` on `r1_scenarios` is revoked for all `PARTICIPANT` users (`PRD_REQUIREMENT`, Page 6 & Page 8).
- **Filtered Payload Delivery (`SEC-004`)**: `get_my_turn_view(p_turn INT)` reads `auth.uid()` from `profiles`, verifies `event_state.phase = 'R1_ACTIVE'` and turn eligibility, and returns **only** the caller's `team_role` payload (`ceo_payload`, `cto_payload`, `cfo_payload`, or `cmo_payload`). `resolution_rules` and teammates' payloads are never returned.
- **Anti-AI & Solo-Click Resistance (`SEC-008`)**: Role-split payloads + CEO-lock/teammate-Co-Sign mechanics provide *resistance* against single-player or single-prompt LLM copy-paste exploits (classified as resistance, not absolute prevention).

## 4. `SECURITY DEFINER` Hardening Standard

Every PostgreSQL `SECURITY DEFINER` RPC (`get_my_turn_view`, `submit_r1_decision`, `resolve_r1_turn`, `place_investment_offer`, `accept_investment_offer`, `withdraw_or_reject_offer`, `freeze_and_reconcile_market`) MUST:
1. Set `SET search_path = public, pg_temp;` to prevent search-path hijacking.
2. `REVOKE ALL ON FUNCTION ... FROM PUBLIC;` and `GRANT EXECUTE ... TO authenticated;` (or admin-only guard inside the function).
3. Explicitly check `auth.uid()` is non-null and verify `profiles.system_role`, `profiles.team_id`, `profiles.team_role`, `teams.status`, and `event_state.phase` before mutating state.

## 5. Financial Integrity Invariants (Database-Enforced)

| Invariant | PostgreSQL Enforcement |
| --- | --- |
| **Non-negative available wallet** | `teams.available_ec NUMERIC NOT NULL DEFAULT 1000 CHECK (available_ec >= 0)` |
| **Non-negative reserved escrow** | `teams.reserved_ec NUMERIC NOT NULL DEFAULT 0 CHECK (reserved_ec >= 0)` |
| **No self-investment** | `offers CHECK (investor_team_id <> target_team_id)` + check in `place_investment_offer` |
| **No equity overselling** | `startups.remaining_equity_pct NUMERIC(5,2) NOT NULL CHECK (remaining_equity_pct >= 0)` + `FOR UPDATE` check `remaining_equity_pct >= requested_equity_pct` |
| **Valid equity & min investment bounds** | `max_equity_pct > 0 AND max_equity_pct <= 49`, `min_investment_ec >= 50` |
| **Mandatory investment rationale** | `offers CHECK (char_length(rationale_text) >= 15)` |
| **Append-only audit ledger** | `transactions_ledger` allows `INSERT` only via trusted RPCs; `UPDATE` and `DELETE` revoked for all application roles |
| **Wallet Freeze kill switch** | `place_investment_offer` and `accept_investment_offer` reject mutations when `event_state.wallets_frozen = TRUE` or `phase <> 'R3_ARENA_LIVE'` |

## 6. Threat Scenarios & Mitigations

| Threat | Impact | Mitigation |
| --- | --- | --- |
| **DevTools / Network inspection in R1** | Participant reads teammates' clues or scoring rules | `r1_scenarios` RLS/SELECT revoked; `get_my_turn_view` strips other roles & `resolution_rules` |
| **Concurrent `accept_investment_offer` race** | Two offers accepted for last 5% equity, overselling cap table | `SELECT ... FOR UPDATE` on `offers`, `startups`, `teams`; second transaction sees `remaining_equity_pct < requested_equity_pct` and aborts cleanly |
| **Double-spend via parallel `place_investment_offer`** | Negative `available_ec` or spending same EC twice | `SELECT ... FOR UPDATE` on investor `teams` row + `CHECK (available_ec >= 0)` |
| **Team-code brute-force / slot hijacking** | Unauthorized user joins team or steals CEO/CFO slot | Rate-limited onboarding endpoint, `UNIQUE (team_id, team_role)`, admin-controlled team codes (see `OQ-014`) |
| **Judge bias from live market hype** | Judges inflate scores for startups with high bid volume | Judge Portal queries exclude bid counts and total EC raised during Round 3 |

## 7. Authentication & RLS Implementation (EWE-004)

- **Supabase Client Separation**:
  - Browser: `src/lib/supabase/client.ts` (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`).
  - Server: `src/lib/supabase/server.ts` (`import "server-only"`, SSR cookie-backed `createServerClient`).
  - Admin/Service: `src/lib/supabase/admin.ts` (`import "server-only"`, `SUPABASE_SERVICE_ROLE_KEY`, never importable in client modules).
- **Session Refresh**: `src/proxy.ts` delegates to `src/lib/supabase/proxy.ts` (`supabase.auth.getUser()`) on non-static routes.
- **Profile Provisioning (`20261212002000_auth_and_rls.sql`)**: `on_auth_user_created` trigger (`handle_new_user()`, `SECURITY DEFINER SET search_path = ''`) inserts `public.profiles` with `system_role = 'PARTICIPANT'` and `full_name` from metadata (or `NULL` when omitted, never fabricated).
- **Deny-by-Default RLS**: Enabled on all 10 tables; `current_system_role()` and `current_team_id()` (`SECURITY DEFINER SET search_path = ''`) prevent policy recursion; `GRANT UPDATE (full_name)` on `profiles` prevents self-promotion to `JUDGE`/`ADMIN` or arbitrary `team_id`/`team_role` changes; `r1_scenarios` `SELECT` and `transactions_ledger` mutations are revoked for `anon` and `authenticated`.
- **Server Guards**: `src/modules/auth/server/guards.ts` (`requireUser`, `requireSystemRole`, `requireTeamMembership`, `requireTeamRole`) derives identity strictly from verified session + `public.profiles`.
- **Team Onboarding RPCs (`20261212004000_team_onboarding_rpcs.sql`)**: `join_team_and_claim_role(p_team_code, p_team_role)` and `get_team_role_availability(p_team_code)` (`SECURITY DEFINER SET search_path = ''`, `REVOKE ALL FROM PUBLIC, anon`, `GRANT EXECUTE TO authenticated`) derive `auth.uid()`, enforce `PARTICIPANT`-only onboarding, lock profile & team rows `FOR UPDATE`, rely on `UNIQUE (team_id, team_role)` to emit `ROLE_ALREADY_CLAIMED` under race conditions, and never expose member identities.
- **Event State Machine RPCs (`20261212005500_event_state_machine.sql`)**: `transition_event_phase`, `set_r1_turn_state`, and `set_pitch_state` (`SECURITY DEFINER SET search_path = ''`, `REVOKE ALL FROM PUBLIC, anon`) enforce `system_role = 'ADMIN'`, lock `event_state` `FOR UPDATE`, and atomically append to `event_state_transitions` (Admin-only `SELECT`; all user mutations revoked).
- **Round 1 Role Isolation & Idempotency (`20261212010500_round_one_engine.sql`)**: `get_my_turn_view(p_turn)` derives `team_role` from `profiles` and returns solely that role's `intel` for the active turn (never `resolution_rules`, other roles, or future turns); `submit_r1_decision` enforces `CEO`-only locking and server deadlines; `cosign_r1_decision` prevents self-cosigning; `resolve_r1_turn` enforces `ADMIN` and `resolved_at` once-only idempotency.

## Round 2 Submission Security Controls (EWE-009 / EWE-009R1)

- Direct `UPDATE` on `public.startups` is revoked from `authenticated`; `upsert_round_two_startup()` derives `auth.uid()` and team membership from `public.profiles`.
- `get_round_two_judgeable_startups()` is restricted to `JUDGE` and `ADMIN` roles starting in `R2_JUDGING` and filters strictly to `READY` submissions.

## Round 3 Founder Offer Authority (EWE-011R1 / DEC-030)

- `accept_investment_offer()` and founder-side `REJECT` in `withdraw_or_reject_offer()` verify `profile.team_role = 'CEO'` from `public.profiles` (`CEO_AUTHORITY_REQUIRED`), never trusting client-supplied roles.
- Non-CEO founder roles (`CTO`, `CFO`, `CMO`) retain read-only access to incoming offers via `get_my_round_three_offers()`.


## Live Arena Market Window & Sequence Security (EWE-012R1 / DEC-032 to DEC-035)

- Direct writes to `public.r3_pitch_sequence` are revoked; `initialize_r3_pitch_sequence()` is `ADMIN`-only (`SECURITY DEFINER SET search_path = ''`) and idempotent.
- `admin_control_arena_pitch()` rejects arbitrary `p_startup_id` overrides during `START_PITCH` / `NEXT_PITCH` (`PITCH_ORDER_IMMUTABLE`).
- `place_investment_offer()`, `accept_investment_offer()`, and `withdraw_or_reject_offer()` lock `event_state` (`FOR UPDATE` or deterministic lock order) and reject calls outside `pitch_stage = 'NEGOTIATE'` (`INVESTMENT_WINDOW_CLOSED`) or for non-active startups (`STARTUP_NOT_CURRENTLY_TRADING`).
- `_close_active_pitch_slot()` atomically locks `offers` and investor `teams` in deterministic order to expire and refund unresolved `PENDING` offers on slot closure.


## Admin Control Tower Security (EWE-013)

- `/admin` enforces `requireSystemRole("ADMIN")` server-side (`UnauthenticatedError` -> `/login`, `ForbiddenError` -> `ForbiddenView`).
- `get_admin_control_tower_snapshot()` (`SECURITY DEFINER SET search_path = ''`, `REVOKE ALL FROM PUBLIC, anon`, `GRANT EXECUTE TO authenticated`) rejects non-`ADMIN` callers (`UNAUTHENTICATED` / `NOT_ADMIN`).
- Audit timeline joins `profiles` only for safe `full_name` / `system_role` display labels (no emails, tokens, or secrets).
- `mapAdminRpcError()` maps database errors to safe operational messages without leaking constraint names, function bodies, or SQL text.


## Final Scoring & Leaderboard Security (EWE-014)

- `final_results` and `award_results` have `INSERT`/`UPDATE`/`DELETE` revoked from `anon` and `authenticated`; RLS `SELECT` is restricted to `ADMIN` before `RESULTS_PUBLISHED`.
- `get_final_leaderboard()` returns empty standings/awards to non-admins prior to `RESULTS_PUBLISHED` and omits judge identities and individual scorecards.
- `get_judge_round_three_workspace()` hides live target bid counts and total EC raised (`SEC-005`), exposing only anonymized investor dossier deal counts, sector counts, and rationales.


## Realtime Broadcast Security (EWE-015)

- Broadcast payloads never authorize phase transitions, wallet mutations, offer settlements, judge scores, or result publication; malicious fields in Broadcast payloads are ignored because clients always re-fetch authoritative state from `SECURITY DEFINER` PostgreSQL RPCs.


## Production Security Hardening Audit (EWE-016)

- **RLS Coverage**: Verified `19/19` `public` tables have `rowsecurity = true`.
- **SECURITY DEFINER Coverage**: Verified `46/46` `SECURITY DEFINER` functions enforce `SET search_path = ''`, and `anon` `EXECUTE` is revoked on all business RPCs and RLS helpers (`current_system_role()`, `current_team_id()`).
- **Dependency & Secret Audit**: `npm audit` reported `0` vulnerabilities (`0` critical/high/medium/low); `.env.local` is ignored by `.gitignore`; `SUPABASE_SERVICE_ROLE_KEY` is isolated to server-only modules.


## Production Deployment Security (EWE-017)

- `admin_provision_teams()` and `get_pre_event_readiness()` revoke `PUBLIC`/`anon` `EXECUTE` and enforce `ADMIN` role via `auth.uid()`.
- `/api/health` uses `Cache-Control: no-store` and returns only `status`, `app`, `version`, `commitSha`, `dbReachable`, and `serverTimestamp`.
- Dynamic authenticated routes (`/admin`, `/judge/*`, `/team/*`, `/leaderboard`) use `server-rendered on demand` (`ƒ (Dynamic)`), preventing static pre-publication caching.


## Dynamic Round 1 Scenario Security (EWE-018)

- Direct `SELECT`, `INSERT`, `UPDATE`, `DELETE` on `public.r1_team_scenarios` are revoked from `anon` and `authenticated`; RLS is enabled.
- `_generate_r1_team_scenario_payload()` is internal-only (`REVOKE ALL FROM PUBLIC, anon, authenticated`).
- `get_my_turn_view()` derives `team_id` and `team_role` strictly from `auth.uid()` + `public.profiles`; clients cannot choose seeds, versions, or reroll after `R1_ACTIVE`.


## Staff Provisioning & IAM Security (EWE-020)

- `SUPABASE_SERVICE_ROLE_KEY` and `VENTRIX_BOOTSTRAP_ADMIN_SECRET` are strictly server-only (`src/lib/env.server.ts`, `src/lib/supabase/admin.ts`).
- `bootstrap_claim_first_admin()`, `set_staff_system_role()`, `set_staff_active_status()`, and `record_staff_audit_event()` enforce `SET search_path = ''`, advisory transaction locks, `LAST_ADMIN_PROTECTION`, and `SELF_ROLE_CHANGE_FORBIDDEN` / `SELF_DEACTIVATION_FORBIDDEN`.
- `requireUser()` rejects deactivated profiles (`is_active = FALSE`) in addition to Auth-layer bans.
- `public.staff_audit_logs` is immutable and readable only by active `ADMIN` users.

- **Participant Anonymous Auth**: Participants authenticate via Supabase Anonymous Auth (`/join`) with Team Code + Display Name + Role (`CEO`/`CTO`/`CFO`/`CMO`), never collecting email or password. `join_team_and_claim_role()` enforces `NOT_PARTICIPANT` for staff and `UNIQUE(team_id, team_role)` under `FOR UPDATE` row locks.
- **Self-Service Team Creation Security (`EWE-020R3`)**: `create_team_and_claim_ceo()` locks the caller's `profiles` row `FOR UPDATE`, enforces `system_role = 'PARTICIPANT'`, `team_id IS NULL`, `phase = 'LOBBY'`, unique normalized team names, and server-side `pgcrypto` `EQT-XXXXXX` code generation with collision retry.
