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
