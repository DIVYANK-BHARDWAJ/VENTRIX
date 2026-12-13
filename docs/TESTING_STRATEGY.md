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

## Round 2 Finalization Verification (EWE-010R1)

- `supabase/tests/r2_finalization_verification.sql` verifies `NO_ACTIVE_JUDGES`, `JUDGING_INCOMPLETE`, arithmetic mean, cumulative score, 5-level tie-break hierarchy, `ROUND_TWO_FINALIZED` score lock, `ROUND_TWO_NOT_FINALIZED` R3 guard, idempotency, `Q=0` safety, and participant results privacy.
- Variable judge (`J=1, 2, 4, 8`), variable team/limit (`Q=1, 5, 8, 12, 20`; `L=8, 10, 15`), and concurrent finalization tests pass.

## Round 3 Founder Offer Authority Verification (EWE-011R1)

- `supabase/tests/r3_trading_verification.sql` verifies `CEO` accept/reject, `CTO`/`CFO`/`CMO` rejection (`CEO_AUTHORITY_REQUIRED`) leaving offer `PENDING`, wallet/equity/ledger unchanged, `CTO`/`CFO`/`CMO` read-only incoming-offer access, and investor `WITHDRAW`.
- `src/test/trading.test.tsx` verifies `/team/arena` renders Accept/Reject controls for `CEO` and omits them for `CTO`/`CFO`/`CMO`.


## Live Arena Market Rules Verification (EWE-012R1)

- `supabase/tests/r3_arena_rules_verification.sql` verifies deterministic seeded shuffle (`r3_pitch_sequence`), immutability (`PITCH_ORDER_IMMUTABLE`), `INVESTMENT_WINDOW_CLOSED` across `IDLE`/`PITCH`/`QA`/`COMPLETE`, `STARTUP_NOT_CURRENTLY_TRADING` for non-active finalists, `NEGOTIATE`-window trading, slot-end expiry (`PENDING -> EXPIRED`) with `reserved_ec -> available_ec` refund, and market freeze interaction.
- Variable-scale & concurrency checks verify `F = 1, 5, 8, 10, 20`, double-admin `START_PITCH` race safety, and concurrent accept/withdraw vs slot-closure lock safety.
- `src/test/arena.test.tsx` and `src/test/event-state.test.tsx` verify `Init Pitch Order` controls, `MARKET OPEN` / `MARKET CLOSED` UI gating, and `EWE-012R1` error mappings.


## Admin Control Tower Verification (EWE-013)

- `supabase/tests/admin_control_tower_verification.sql` verifies `UNAUTHENTICATED` / `PARTICIPANT` / `JUDGE` rejection on `get_admin_control_tower_snapshot()`, full operational walkthrough (`LOBBY -> R3_MARKET_FROZEN`), failure guards (`ROUND_ONE_NOT_FINALIZED`, `R2_DEADLINE_NOT_SET`, `JUDGING_INCOMPLETE`, `ROUND_TWO_NOT_FINALIZED`, idempotent double freeze), and `audit_timeline`.
- Concurrency, stale-admin, variable-scale (`8/20/50/80` teams, `1/2/4/8` judges, `1/5/10/20` finalists), and snapshot performance (`9.51 ms` at 80 teams / 8 judges / 20 finalists) verified live.
- `src/test/admin-control-tower.test.tsx` verifies warning derivation, action availability, error mapping, zero-entity edge cases, audit timeline rendering, and irreversible confirmation UI.


## Final Scoring, Leaderboard & Awards Verification (EWE-014)

- `supabase/tests/final_scoring_verification.sql` verifies reference portfolio (`300 + 200*2.0 + 100*1.5 + 150*0.75 = 962.50 EC`), all 5 awards, `MULTIPLIER_NOT_ASSIGNED`, `R3_JUDGING_INCOMPLETE`, `RESERVED_BALANCE_NONZERO`, `COMPETITION_RESULTS_NOT_FINALIZED`, pre-publication privacy, and table immutability.
- `verify_ewe014_scale_concurrency.mjs` verifies `F = 1, 5, 8, 10, 20` (with `4.00` equality bonus), concurrent `finalize_competition_results()`, and concurrent `RESULTS_PUBLISHED` transition.
- `src/test/leaderboard.test.tsx` verifies Round 3 rubric schemas, error mapping, pre-publication view, and published standings/awards rendering.


## Final Scoring Rule Formalization Verification (EWE-014R1)

- `supabase/tests/final_scoring_verification.sql` verifies `set_startup_assessment_band()` role guards, zero-finalist `NO_QUALIFIED_FINALISTS` rejection, and exact tie-break winners (including `team_id ASC` fallback) for all 5 awards.


## Realtime Recovery & Resilience Verification (EWE-015)

- `src/test/realtime-resilience.test.tsx` verifies in-flight coalescing (`1` active + `1` trailing), exponential backoff + bounded jitter, out-of-order snapshot timestamp rejection, `+5m`/`-5m` clock-drift compensation, `focus`/`visibility`/`online` triggers, and leak-free subscription cleanup across mount/unmount cycles.
- `verify_ewe015_resilience.mjs` verifies 10-client 210-event convergence (including duplicate, out-of-order, and malicious payloads) and p50/p95 snapshot timings at 80 teams / 8 judges / 20 finalists.


## Combined Security, Load & Concurrency Verification (EWE-016)

- `supabase/tests/security_hardening_verification.sql` verifies catalog RLS (`19/19`), `SECURITY DEFINER` `search_path` (`46/46`), `anon` RPC revocation, direct table write revocation, cross-team isolation, and system/team role escalation blocks.
- `verify_ewe016_load_integration.mjs` verifies full 80-team / 320-participant / 8-judge / 3-admin / 20-finalist synthetic event (`LOBBY -> RESULTS_PUBLISHED`), R1 480-op burst (`p50=185.03ms`, `p95=298.92ms`), R2 160-scorecard load (`0` errors), hot wallet (`30 x 100 EC -> 10 reserved, 20 rejected`), hot equity (`19 x 2% -> 10 accepted, 0% remaining`), `499` R3 financial ops (`0` negative wallets), and `50`-client / `510`-event realtime convergence (`25500` deliveries, `0` divergent).


## Full Production Rehearsal Verification (EWE-017)

- `verify_ewe017_rehearsal.mjs` executes a full 80-team / 320-participant / 8-judge / 3-admin / 20-finalist rehearsal (`LOBBY -> RESULTS_PUBLISHED`) with `admin_provision_teams(80)` (`54.8ms`), `get_pre_event_readiness()` (`11.3ms`), 8 R1 turns, 160 R2 scorecards, 20 R3 pitch slots + trading, 480 R3 scorecards, failure injection, financial invariant checks, and privacy checks.


## Dynamic Round 1 Scenario Verification (EWE-018)

- `supabase/tests/r1_dynamic_scenarios_verification.sql` verifies `NOT_ADMIN` guards, revoked direct `SELECT`, idempotency, bit-for-bit determinism, `R1_DYNAMIC_V2` version isolation, `NOT_READY` on late-added team, fairness bounds, post-`R1_ACTIVE` lock, Fog of War role slices, and persisted-rule turn resolution.
- `verify_ewe018_scale_perf.mjs` verifies `8`, `20`, `50`, `80` (concurrent), and `250` (`2000` instances in `350.2ms`) scales and 80-team unique payload variation (`80/80` on Turns 1–7, `68` on Turn 8).


## Round 1 Case Simulation & Balance Testing (EWE-021)
- 1,500-run deterministic strategy simulation (`simulate_ewe021_balance.mjs`) validates survival/bankruptcy curves across Strong, Balanced, Growth-at-all-costs, Cash-hoarder, Random, and Consistently Poor strategies.
- Live database verification (`verify_ewe021_advanced_r1.mjs`) validates `R1_CASE_V2` generation, archetype distribution, role intel isolation, modifier persistence/surcharges, and `get_my_turn_view()` latency (`p50=8.0ms`, `p95=19.9ms`).
