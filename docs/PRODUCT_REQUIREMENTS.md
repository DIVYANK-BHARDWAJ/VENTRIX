# Product Requirements Document — VENTRIX (Equity Wars Exchange)

**Platform**: VENTRIX | **Competition**: Equity Wars | **Authoritative Source**: `Equity_Wars_Exchange_PRD.pdf` (v1.0, Pages 1–9)

## 1. Functional Requirements (`FR-XXX`)

| ID | Requirement | Classification | PRD Ref |
| --- | --- | --- | --- |
| `FR-001` | Support 50+ competing teams with 4 individually authenticated members per team (`CEO`, `CTO`, `CFO`, `CMO`), 6–10 judges, 3–5 admins, and dynamically assigned spectators. | `PRD_REQUIREMENT` | Sec 1–2 (p. 1–2) |
| `FR-002` | Enforce unique team role claims per team (`UNIQUE (team_id, team_role)`) via `/login` email/password or magic-link auth + Team Code onboarding. | `PRD_REQUIREMENT` | Sec 2, 6, 7 (p. 1, 6, 7) |
| `FR-003` | Automatically transition eliminated teams (`ELIMINATED_R1`, `ELIMINATED_R2`) to read-only `SPECTATOR` access for Leaderboard, Breaking News ticker, and Round 3 Startup Directory. | `PRD_REQUIREMENT` | Sec 2, 4.1, 4.2 (p. 1, 3, 4) |
| `FR-004` | Govern UI and API authorization via the `event_state` singleton (`LOBBY` -> `R1_ACTIVE` -> `R1_ELIMINATION_LOCKED` -> `R2_BUILD` -> `R2_JUDGING` -> `R3_ARENA_LIVE` -> `R3_MARKET_FROZEN` -> `RESULTS_PUBLISHED`). | `PRD_REQUIREMENT` | Sec 3, 6 (p. 2, 5) |
| `FR-005` | Assign each team one of 6 problem domains (`FinTech`, `Healthcare`, `Sustainability`, `Education`, `Smart Cities`, `Agriculture`) and initialize Round 1 vitals: `R_0 = 1,000 EC`, `U_0 = 500`, `S_0 = 100%`, `E_0 = 100%`. | `PRD_REQUIREMENT` | Sec 4.1, 6 (p. 2, 5) |
| `FR-006` | Execute 8 timed Round 1 turns (90s per turn + 15s automated debrief card) covering Playbook Cards (Turns 1, 2, 4, 6), Capital Allocation Sliders (Turns 3, 7), Predatory Term-Sheet Trap (Turn 5), and Multiplayer Market Shock (Turn 8). *(Organizer-approved V1 clarification `DEC-018`: Turn 8 Top-15 cutoff ranks by `bid_ec DESC`, ties broken by database-authoritative `time_remaining_ms DESC`, then `team_id ASC`; if `< 15` eligible teams bid, all eligible bidders win.)* | `PRD_REQUIREMENT` | Sec 4.1 (p. 2) |
| `FR-007` | Require CEO decision lock plus at least one teammate (`CTO`, `CFO`, or `CMO`) Co-Sign before `turn_ends_at`; apply Indecision Penalty (`\Delta R = -150 EC`, `\Delta S = -15%`) on failure. | `PRD_REQUIREMENT` | Sec 4.1 (p. 3) |
| `FR-008` | Apply deterministic Round 1 per-turn transitions (`R_t`, `U_t`, `S_t`, `E_t` clamped to `[0, 100]` for `S_t` and `E_t`, `[0, \infty)` for `U_t`) and instant mid-round bankruptcy knockout (`R_t <= 0 OR S_t <= 0` -> `ELIMINATED_R1`). | `PRD_REQUIREMENT` | Sec 4.1 (p. 3) |
| `FR-009` | Rank surviving Round 1 teams descending by `V_R1 = (R_8 + (U_8 * S_8 / 100)) * (E_8 / 100)`, break ties by highest `\bar{T}_rem` (ms), promote Top 12 (`r1_advance_limit`) to `QUALIFIED_R2`, and normalize to 20-pt scale with 10-pt floor (`15.00` if `V_max,top12 = V_min,top12`). *(Variable Team Count Principle: runtime qualification is `LEAST(r1_advance_limit, survivor_count)`; 50 teams is a test fixture only. Organizer-approved V1 timing clarification `DEC-020`: `r1_avg_time_rem_ms = ROUND(SUM(COALESCE(time_remaining_ms, 0)) / 8.0)` with constant 8-turn denominator where missed/un-locked turns contribute `0 ms`.)* | `PRD_REQUIREMENT` | Sec 4.1 (p. 3) |
| `FR-010` | Provide Round 2 Submission Hub (`/team/build`) for Startup Profile, Prototype/Demo & Pitch Deck URLs, and Financial Offer Declaration (`V_pre > 0`, `E_max` in `1%–49%`, `I_min >= 50 EC`) with live cap-table preview (`V_post`, `I_target`, `E_founder`). | `PRD_REQUIREMENT` | Sec 4.2, 6, 7 (p. 3, 6, 8) |
| `FR-011` | Provide Round 2 Judge Portal (`/judge/round-2`) with split-screen viewer and 5 digital rubric sliders (Proto 10, Exec 5, Biz 5, Fin 5, Pitch 5 = 30 pts); compute `Score_R2` average and `Cumulative_R2 = Score_R1 + Score_R2`, promoting Top 10 (`r2_advance_limit`) to `QUALIFIED_R3` with clean `1,000 EC` wallets. | `PRD_REQUIREMENT` | Sec 4.2, 7 (p. 3–4, 8) |
| `FR-012` | Provide Round 3 Arena (`/team/arena`) with 4-tab workspace: Live Stage & Startup Directory with synced `4:00 / 2:00 / 1:00` pitch timer (`PITCH`, `QA`, `NEGOTIATE`, `IDLE`), Investment Panel with mandatory rationale (`>= 15` chars), Founder Deal Room & Equity Register, and Portfolio Dashboard. | `PRD_REQUIREMENT` | Sec 4.3, 6, 7 (p. 4, 6, 8) |
| `FR-013` | Support Round 3 offer lifecycle (`PENDING`, `COUNTERED`, `ACCEPTED`, `REJECTED`, `WITHDRAWN`, `EXPIRED`) and default proportional equity formula `Equity Received (%) = (Invested EC / V_post) * 100` (unless counter-offer negotiated). | `PRD_REQUIREMENT` | Sec 4.3, 6 (p. 4, 6) |
| `FR-014` | Provide Round 3 Judge Portal (`/judge/round-3`) for Live Pitch (20 pts), Startup Performance (10 pts), Investor Dossier (12 pts), and Final Multiplier (`2.0x`, `1.5x`, `1.0x`, `0.75x`). | `PRD_REQUIREMENT` | Sec 2, 4.3, 7 (p. 1, 4, 8) |
| `FR-015` | Compute `Portfolio Value_i`, `Portfolio Bonus_i` (0–8), `Score_inv,i` (0–20), `Total Score_i` (100 pts), and 5 automated awards (Equity Wars Champion, Best Startup, Master Investor, Most Innovative Solution, Best Pitch) on `/leaderboard`. | `PRD_REQUIREMENT` | Sec 4.3, 7 (p. 4, 7) |
| `FR-016` | Provide Admin Control Tower (`/admin/control`, `/admin/market`, `/admin/ledger`) for phase transitions, R1 turn launcher, R3 pitch queue, Breaking News / Market Shock composer, Angel Investor Bonus injector, Wallet Freeze kill switch, audited reversals, and CSV exports. | `PRD_REQUIREMENT` | Sec 2, 7, 8 (p. 2, 8) |
| `FR-017` | Provide persistent `/team` HUD with Global Phase Badge, Countdown Timer, Breaking News / Market Shock Ticker, and Wallet Pill (`Available EC | Reserved EC`). | `PRD_REQUIREMENT` | Sec 7 (p. 7) |

## 2. Non-Functional Requirements (`NFR-XXX`)

| ID | Requirement | Classification | PRD Ref |
| --- | --- | --- | --- |
| `NFR-001` | Sustain 300+ simultaneous WebSocket connections (50–60 teams x 4 members + judges + admins + spectators) with sub-second state synchronization; proposed stress-test target of 500 concurrent users (unverified until load-tested). | `PRD_REQUIREMENT` / `UNVERIFIED_ASSUMPTION` | Sec 1, 5 (p. 1, 5) |
| `NFR-002` | Emit lightweight Supabase Realtime Broadcast payloads (`phase_changed`, `turn_started`, `market_shock`, `cap_table_updated`) instead of `postgres_changes` on high-write tables, keeping DB CPU under 15%. | `PRD_REQUIREMENT` | Sec 5 (p. 5) |
| `NFR-003` | Route all Next.js server database queries through Supavisor transaction pooling (port `6543`). | `PRD_REQUIREMENT` | Sec 5 (p. 5) |
| `NFR-004` | Acquire `SELECT ... FOR UPDATE` row locks in deterministic UUID order and add `0–1500ms` random client jitter on Round 1 auto-submissions at `00:00`. | `PRD_REQUIREMENT` | Sec 5 (p. 5) |
| `NFR-005` | Build responsive, accessible UI using Next.js 16 (App Router, strict TypeScript), Tailwind CSS, shadcn/ui, Zustand, and Recharts. | `PRD_REQUIREMENT` | Sec 5 (p. 5) |
| `NFR-006` | Reconcile client Zustand state against an authoritative server snapshot on WebSocket reconnect or browser refresh. | `ENGINEERING_DECISION` | Sec 5, 8 (p. 5, 8) |

## 3. Security Requirements (`SEC-XXX`)

| ID | Requirement | Classification | PRD Ref |
| --- | --- | --- | --- |
| `SEC-001` | Require individual authentication (`auth.users`) per participant, judge, and admin; prohibit shared team logins. | `PRD_REQUIREMENT` | Sec 2, 6 (p. 1, 6) |
| `SEC-002` | Enforce system role (`PARTICIPANT`, `JUDGE`, `ADMIN`), team role (`CEO`, `CTO`, `CFO`, `CMO`), and derived `SPECTATOR` authorization at server and PostgreSQL RLS/RPC layers. | `PRD_REQUIREMENT` | Sec 2, 8 (p. 1–2, 8) |
| `SEC-003` | Revoke direct `SELECT` on `r1_scenarios` for participants so browser DevTools/Network inspection cannot leak hidden intel or `resolution_rules`. | `PRD_REQUIREMENT` | Sec 6, 8 (p. 6, 8) |
| `SEC-004` | Serve Round 1 turn payloads strictly via `get_my_turn_view(p_turn)` (`SECURITY DEFINER`) using `auth.uid()` with restricted `search_path` and explicit role/phase checks. | `PRD_REQUIREMENT` | Sec 4.1, 6, 8 (p. 2, 7, 8) |
| `SEC-005` | Isolate Judge Portal views (`/judge/round-2`, `/judge/round-3`) from live Round 3 investor bid counts and total EC raised. | `PRD_REQUIREMENT` | Sec 1, 2, 8 (p. 1, 8) |
| `SEC-006` | Keep `SUPABASE_SERVICE_ROLE_KEY` and privileged admin operations exclusively in server environments; validate all untrusted client inputs with Zod. | `ENGINEERING_DECISION` | Sec 5, 8 (p. 5, 8) |
| `SEC-007` | Classify Round 1 role-split + Co-Sign mechanics as resistance to simple single-player/LLM copy-paste exploits rather than guaranteed AI prevention. | `PRD_REQUIREMENT` | Sec 1, 4.1 (p. 1–3) |

## 4. Financial Integrity Requirements (`FIN-XXX`)

| ID | Requirement | Classification | PRD Ref |
| --- | --- | --- | --- |
| `FIN-001` | Maintain strict logical separation between Round 1 startup `r1_runway` (1,000 EC) and Round 3 investment wallets (`available_ec = 1,000`, `reserved_ec = 0`), with zero real-world monetary value. | `PRD_REQUIREMENT` | Sec 1, 4.2, 6 (p. 1, 4, 5–6) |
| `FIN-002` | Enforce non-negative wallet balances (`available_ec >= 0`, `reserved_ec >= 0`) and equity pool ceilings (`remaining_equity_pct >= 0`, `max_equity_pct` in `(0, 49]`, `min_investment_ec >= 50`) in PostgreSQL. | `PRD_REQUIREMENT` | Sec 1, 6, 8 (p. 1, 6, 8) |
| `FIN-003` | Enforce hard self-investment bans (`CHECK (investor_team_id <> target_team_id)`) at database and RPC layers. | `PRD_REQUIREMENT` | Sec 1, 6, 8 (p. 1, 7, 8) |
| `FIN-004` | Execute `place_investment_offer` atomically: verify `R3_ARENA_LIVE` and `wallets_frozen = FALSE`, lock investor row `FOR UPDATE`, verify `available_ec >= p_amount`, move EC to `reserved_ec`, and insert `PENDING` offer. | `PRD_REQUIREMENT` | Sec 4.3, 6 (p. 4, 7) |
| `FIN-005` | Execute `accept_investment_offer` atomically: lock `offers`, `startups`, and investor `teams` rows `FOR UPDATE`, verify founder ownership and `remaining_equity_pct >= requested_equity_pct`, deduct `reserved_ec` and `remaining_equity_pct`, append to `transactions_ledger`, and broadcast cap-table update. | `PRD_REQUIREMENT` | Sec 4.3, 6 (p. 4, 7) |
| `FIN-006` | Execute `withdraw_or_reject_offer` atomically: refund `amount_ec` from `reserved_ec` to `available_ec` and set status to `WITHDRAWN` or `REJECTED`. | `PRD_REQUIREMENT` | Sec 6 (p. 7) |
| `FIN-007` | Execute `freeze_and_reconcile_market` atomically: set `R3_MARKET_FROZEN`, auto-expire all `PENDING` bids, refund all `reserved_ec`, and compute `final_portfolio_value` and normalized scores once multipliers are locked. | `PRD_REQUIREMENT` | Sec 4.3, 6 (p. 4, 7) |
| `FIN-008` | Maintain `transactions_ledger` as an append-only immutable audit table (`INVESTMENT`, `ADMIN_REVERSAL`, `ANGEL_BONUS`) with `UPDATE`/`DELETE` revoked. | `PRD_REQUIREMENT` | Sec 1, 6 (p. 1, 7) |

## 5. Operational Requirements (`OPS-XXX`)

| ID | Requirement | Classification | PRD Ref |
| --- | --- | --- | --- |
| `OPS-001` | Upgrade Supabase to Pro tier ($25/mo) for the event month to support 500 concurrent Realtime connections, daily backups, and zero project pausing. | `PRD_REQUIREMENT` | Sec 5, 9 (p. 5, 9) |
| `OPS-002` | Embed external Discord Stage / Google Meet link (or LiveKit Cloud) in the Arena header for live pitch audio/video at zero EWE media bandwidth cost. | `PRD_REQUIREMENT` | Sec 5 (p. 5) |
| `OPS-003` | Provide Admin CSV Export API (`transactions_ledger`, `teams` balances) and Scheduled Google Sheets Sync for outage reconciliation and backups. | `PRD_REQUIREMENT` | Sec 5, 8 (p. 5, 8) |
| `OPS-004` | Support Outage Recovery Protocol: Admin toggles `wallets_frozen = TRUE`, exports ledger/balances, reconciles disputed state, and resumes trading cleanly. | `PRD_REQUIREMENT` | Sec 8 (p. 8) |
| `OPS-005` | Conduct a full dress rehearsal with volunteers covering all 3 rounds and a simulated wallet freeze prior to the live event. | `PRD_REQUIREMENT` | Sec 9 (p. 9) |

## Round 2 Submission Semantics Clarifications (EWE-009R1)

- **Minimum Investment Consistency (`OQ-019` / `DEC-022`)**: `min_investment_ec >= 50` and `min_investment_ec <= (post_money_val - pre_money_val)` enforced in PostgreSQL and Zod.
- **Deadline-Based Finality (`OQ-020` / `DEC-023`)**: Latest valid persisted `startups` row at or before `event_state.r2_submission_ends_at` is final; no separate irreversible Final Submit button.
- **Readiness & Judging Transition (`OQ-021` / `DEC-024`)**: `R2_BUILD -> R2_JUDGING` requires `r2_submission_ends_at` to exist and `NOW() >= r2_submission_ends_at`; missing/incomplete teams are classified `INCOMPLETE` and excluded from `get_round_two_judgeable_startups()`, without blocking judging.

## Round 2 Finalization & Qualification Clarifications (EWE-010R1)

- **Judge Coverage (`OQ-005`, `OQ-022` / `DEC-026`, `DEC-027`)**: Every active `JUDGE` must score every `READY` Round 2 startup (`J * Q` required scorecards). Missing scores are neither `0` nor excluded; `finalize_round_two()` is blocked (`NO_ACTIVE_JUDGES` / `JUDGING_INCOMPLETE`) until complete.
- **Round 2 Ranking & Cutoff Tie-Break (`OQ-023` / `DEC-028`)**: Rank `READY` teams by `cumulative_r2 DESC`, `round2_score DESC`, `r1_normalized_score DESC`, `r1_avg_time_rem_ms DESC`, `team_id ASC`, promoting `LEAST(r2_advance_limit, eligible_complete_teams)` to `QUALIFIED_R3` and marking remaining/incomplete teams `ELIMINATED_R2`.

## Round 3 Founder Offer Authority Clarification (EWE-011R1 / OQ-024)

- **Binding Authority (`DEC-030`)**: Only the target founder team's `CEO` (`team_role = 'CEO'`) may `ACCEPT` or `REJECT` incoming `PENDING` offers.
- **Executive Visibility**: `CTO`, `CFO`, and `CMO` retain read-only visibility into incoming offers (`get_my_round_three_offers()`) for collaborative analysis; direct `accept_investment_offer()` or founder `withdraw_or_reject_offer()` calls by non-CEO roles fail with `CEO_AUTHORITY_REQUIRED`.
- **Investor Withdrawal**: Unchanged (`investor_team_id` member may `WITHDRAW`).


## Live Arena Market Rules Formalization (EWE-012R1 / DEC-032 to DEC-035)

- **Deterministic Pitch Order (`OQ-025` / `DEC-032`)**: `r3_pitch_sequence` persists a deterministic seeded shuffle (`md5(seed_reference || ':' || startup_id)`) of all `QUALIFIED_R3` finalists (`1..F`), immutable once generated (`PITCH_ORDER_IMMUTABLE`).
- **Negotiation-Only Investment Window (`OQ-026` / `DEC-033`)**: Offer placement, acceptance, rejection, and withdrawal are allowed only when `event_state.pitch_stage = 'NEGOTIATE'` (`INVESTMENT_WINDOW_CLOSED`).
- **Current Startup Only (`OQ-027` / `DEC-034`)**: Offers and settlements may target only `event_state.active_pitch_startup_id` (`STARTUP_NOT_CURRENTLY_TRADING`).
- **Slot-End Expiry (`OQ-028` / `DEC-035`)**: Closing `NEGOTIATE` via `ADVANCE_STAGE` or `NEXT_PITCH` atomically expires all still-`PENDING` offers for `active_pitch_startup_id` (`PENDING -> EXPIRED`) and refunds `reserved_ec -> available_ec` before advancing.


## Final Scoring, Portfolio Valuation & Awards (EWE-014)

- **Round 3 Judge Sections**: `R3_PITCH` (0–20), `R3_PERFORMANCE` (0–10), `R3_INVESTMENT_DOSSIER` (0–12) via `submit_round_three_score()`.
- **Assessment Band Multipliers**: `EXCEPTIONAL = 2.00`, `STRONG = 1.50`, `MEETS = 1.00`, `WEAK = 0.75` via `set_startup_assessment_band()`.
- **Awards**: `CHAMPION` (`argmax Total`), `BEST_STARTUP` (`argmax R2 + Perf`), `MASTER_INVESTOR` (`argmax InvStrategy`, tie-break `Portfolio Value`), `MOST_INNOVATIVE` (`argmax R2 Proto + R2 Exec + Perf`), `BEST_PITCH` (`argmax R3 Pitch`).
- **Publication Guard**: `R3_MARKET_FROZEN -> RESULTS_PUBLISHED` requires `competition_finalizations` (`COMPETITION_RESULTS_NOT_FINALIZED`).


## Final Scoring Formalizations (EWE-014R1 / DEC-037 to DEC-039)

- **Multiplier Authority (`DEC-037`)**: `ADMIN` locks consensus `assessment_band` via `set_startup_assessment_band()`.
- **Deterministic Tie-Breaks (`DEC-038`)**:
  - `CHAMPION`: `grand_total DESC, portfolio_value DESC, round2_score DESC, round1_score DESC, team_id ASC`
  - `BEST_STARTUP`: `round2_score + performance_score DESC, performance_score DESC, round2_score DESC, grand_total DESC, team_id ASC`
  - `MASTER_INVESTOR`: `investment_strategy_score DESC, portfolio_value DESC, portfolio_bonus DESC, grand_total DESC, team_id ASC`
  - `MOST_INNOVATIVE`: `r2_proto_avg + r2_exec_avg + performance_score DESC, r2_proto_avg DESC, r2_exec_avg DESC, performance_score DESC, team_id ASC`
  - `BEST_PITCH`: `round3_pitch_score DESC, grand_total DESC, round2_score DESC, team_id ASC`
- **Zero Finalists (`DEC-039`)**: `F = 0` fails with `NO_QUALIFIED_FINALISTS`.


## Dynamic Round 1 Team-Specific Scenarios (EWE-018 / R1_DYNAMIC_V1)

- **Fairness Envelopes**: All 8 turns vary bounded numeric parameters around baseline values while preserving option IDs, `DEC-018` Turn 8 auction rules (`top_k=15`, `max_bid_ec=500`, `loser_fee_pct=0.10`, `winner_user_multiplier=1.5`), `-150 EC / -15` indecision penalty, and `VR1` scoring.
- **Role Fog of War**: `get_my_turn_view()` returns only the caller's role slice (`ceo_payload`, `cto_payload`, `cfo_payload`, `cmo_payload`) from `public.r1_team_scenarios`; `resolve_r1_turn()` resolves against the persisted `resolution_rules`.


## Round 1 Advanced Case Simulation (EWE-021)
- `R1_CASE_V2` (`20261213100000_r1_advanced_case_simulation.sql`) upgrades all 8 Round 1 turns with 6 deterministic startup archetypes, structured multi-section business cases, role-specific fact arrays, and 8 compounding strategic modifiers (`r1_modifiers`). See [docs/R1_CASE_SIMULATION_MODEL.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/R1_CASE_SIMULATION_MODEL.md).
