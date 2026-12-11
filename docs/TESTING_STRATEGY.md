# Testing & Verification Strategy — VENTRIX

**Platform**: VENTRIX | **Competition**: Equity Wars | **Authoritative Spec**: `Equity_Wars_Exchange_PRD.pdf` (v1.0)

## 1. Test Pyramid & Tooling (`ENGINEERING_DECISION`)

| Layer | Tooling | Scope & Target Coverage |
| --- | --- | --- |
| **Unit Tests** | Vitest | R1 state transitions, Indecision Penalty, `V_R1`, `Score_R1` normalization (`15.00` edge case), `V_post`/`I_target`, `Score_R2`, `Portfolio Value_i`, `Total Score_i`, 5 awards |
| **Database & RPC Integration** | Vitest + Local/Staging Supabase (`supabase/tests/schema_verification.sql`, `supabase/tests/rls_verification.sql`, `supabase/tests/onboarding_verification.sql`, `supabase/tests/event_state_verification.sql`, `supabase/tests/round_one_verification.sql`, `supabase/tests/turn8_auction_verification.sql`, `supabase/tests/r1_finalization_verification.sql`) | All `CHECK` constraints, `UNIQUE (team_id, team_role)`, `r1_scenarios` RLS denial, `SECURITY DEFINER` RPCs, `transactions_ledger` immutability (35-case R1 finalization suite + 8/20/50/80/250-team variable-scale benchmarks verified in EWE-008; 10-case timing tie-break suite (`r1_timing_tiebreak_verification.sql`) verified in EWE-008R1) |
| **Concurrency & Race Tests** | Node/Vitest parallel runner (`Promise.all`) | PRD Gate (Phase 4): 20 simultaneous `accept_investment_offer` calls on last `5%` equity -> **1 succeeds, 19 fail cleanly**; parallel `place_investment_offer` double-spend prevention |
| **End-to-End (E2E)** | Playwright | Role-gated flows across `/login`, `/team/gauntlet` (Co-Sign lock), `/team/build`, `/team/arena`, `/judge/*` (bid-volume isolation), `/admin/*`, `/leaderboard` |
| **Load & Realtime Scale** | k6 | Verify `NFR-001` (`UNVERIFIED` until run): 300+ simultaneous WebSockets (500 stress target), R1 `00:00` burst with `0–1500ms` jitter, DB CPU `< 15%`, 0 dropped WS |
| **Recovery & Chaos Tests** | Playwright + Admin Runbook | WebSocket disconnect/reconnect snapshot reconciliation, browser refresh mid-turn, `wallets_frozen = TRUE` during in-flight offers, CSV export parity |

## 2. Performance Engineering Targets

> [!NOTE]
> These latency and concurrency thresholds are **proposed engineering targets** (`UNVERIFIED_ASSUMPTION`) until verified by Phase 17 k6 execution.

| Metric | Target | Verification Method |
| --- | --- | --- |
| **Authentication / Role Claim** | p95 `< 500ms` | k6 `/login` + onboarding ramp |
| **Dashboard / Snapshot Load** | p95 `< 800ms` | k6 + Playwright Web Vitals |
| **R1 Submission / R3 Offer RPC** | p95 `< 300ms` | k6 parallel RPC benchmark |
| **Realtime Broadcast Fanout** | `< 1,000ms` end-to-end | k6 WebSocket timestamp delta across 250–500 clients |
| **PostgreSQL CPU Utilization** | `< 15%` at 300+ users | Supabase metrics during k6 burst |

## 3. Mandatory Pre-Launch Verification Gates

1. **50-Team R1 Simulation (PRD Phase 2 Gate)**: Confirm instant bankruptcy knockouts, `\bar{T}_rem` tie-breakers, and Top 12 normalization.
2. **20-Way Equity Race Test (PRD Phase 4 Gate)**: Confirm zero equity overselling under `SELECT ... FOR UPDATE`.
3. **250–500 WS Dress Rehearsal (PRD Phase 5 Gate)**: Confirm zero dropped WebSockets on Supabase Pro, simulated wallet freeze/recovery, and accurate 100-pt + 5-award computation.

## Round 2 Semantics Verification (EWE-009R1)

- `supabase/tests/r2_submission_verification.sql` verifies `min_investment_ec <= target_investment` (below, exact, above, and valuation/equity changes), deadline finality, `R2_DEADLINE_NOT_SET` / `R2_SUBMISSION_WINDOW_OPEN` transition guards, `get_round_two_readiness()` invariant (`ready + incomplete = qualified`), and `get_round_two_judgeable_startups()` exclusion of `INCOMPLETE`/missing startups and `PARTICIPANT` callers.
- Variable-scale verification tests `Q = 1, 5, 8, 12, 20` with mixed `READY`, `INCOMPLETE`, and missing teams plus concurrent same-team edits.

## Round 2 Judging & Portal Verification (EWE-010)

- `supabase/tests/r2_judging_verification.sql` verifies judge-only scoring (`submit_round_two_score`), 30-point rubric bounds, `READY`-only startup filtering, judge independence (`get_judge_round_two_workspace`), and dynamic `get_admin_judging_matrix()`.
- `src/test/judging.test.tsx` verifies Zod rubric bounds, total preview, RPC error mapping, dynamic matrix parsing, and `/judge/round-2` workspace navigation/submission.
- `finalize_round_two()` and `R2_JUDGING -> R3_ARENA_LIVE` transition guard remain deferred (`PARTIAL`) pending organizer resolution of `OQ-005`, `OQ-022`, and `OQ-023`.
