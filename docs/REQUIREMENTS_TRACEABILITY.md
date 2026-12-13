# Requirements Traceability Matrix — VENTRIX

**Platform**: VENTRIX | **Competition**: Equity Wars | **Authoritative Source**: `Equity_Wars_Exchange_PRD.pdf` (v1.0)

Every requirement ID below maps directly to [docs/PRODUCT_REQUIREMENTS.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/PRODUCT_REQUIREMENTS.md), [docs/IMPLEMENTATION_ROADMAP.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/IMPLEMENTATION_ROADMAP.md), and [docs/TESTING_STRATEGY.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/TESTING_STRATEGY.md).

| Req ID | PRD Source | Implementation Phase(s) | Planned Verification Method |
| --- | --- | --- | --- |
| `FR-001` | Sec 1–2 (p. 1–2) | Phase 3, 4, 5 | Vitest DB integration + Playwright multi-role E2E |
| `FR-002` | Sec 2, 6, 7 (p. 1, 6, 7) | Phase 3, 4, 5 | Phase 5 Gate: 4 users claim distinct roles; duplicate rejected by DB |
| `FR-003` | Sec 2, 4.1, 4.2 (p. 1, 3, 4) | Phase 4, 8, 10, 14 | Playwright E2E: eliminated team restricted to read-only Spectator views |
| `FR-004` | Sec 3, 6 (p. 2, 5) | Phase 3, 6 | Vitest state-machine transition tests + Realtime Broadcast check |
| `FR-005` | Sec 4.1, 6 (p. 2, 5) | Phase 3, 7 | DB schema default check + R1 initialization integration test |
| `FR-006` | Sec 4.1 (p. 2) | Phase 7 | Vitest scenario resolution tests across all 4 turn mechanics (Turns 1–8) |
| `FR-007` | Sec 4.1 (p. 3) | Phase 7 | Vitest + Playwright: CEO lock + teammate Co-Sign; Indecision Penalty test |
| `FR-008` | Sec 4.1 (p. 3) | Phase 7, 8 | Vitest: clamping + instant bankruptcy (`R_t <= 0` or `S_t <= 0`) |
| `FR-009` | Sec 4.1 (p. 3) | Phase 8 | Phase 8 Gate: 50-team Node simulation (cutline, `\bar{T}_rem`, `15.00` edge case) |
| `FR-010` | Sec 4.2, 6, 7 (p. 3, 6, 8) | Phase 9 | Phase 9 Gate: `10,000 EC` + `20%` -> `12,500 EC` post-money, `2,500 EC` target |
| `FR-011` | Sec 4.2, 7 (p. 3–4, 8) | Phase 10 | Vitest + Playwright: 30-pt rubric average, Top 10 promotion, `1,000 EC` wallet |
| `FR-012` | Sec 4.3, 6, 7 (p. 4, 6, 8) | Phase 12 | Playwright E2E: 4-tab Arena, synced `4:00/2:00/1:00` timer, `>= 15` char rationale |
| `FR-013` | Sec 4.3, 6 (p. 4, 6) | Phase 11, 12 | Vitest RPC tests for offer statuses & proportional equity formula |
| `FR-014` | Sec 2, 4.3, 7 (p. 1, 4, 8) | Phase 10 | Playwright E2E: R3 Pitch/Perf/Dossier scoring & Multiplier selection |
| `FR-015` | Sec 4.3, 7 (p. 4, 7) | Phase 14 | Vitest reference vectors for `Portfolio Value_i`, `Total Score_i`, 5 awards |
| `FR-016` | Sec 2, 7, 8 (p. 2, 8) | Phase 6, 13 | Playwright + integration: Admin controls, Angel Bonus, Freeze, Reversal, CSV |
| `FR-017` | Sec 7 (p. 7) | Phase 5 | Playwright E2E: persistent HUD renders phase, timer, ticker, and wallet pill |
| `NFR-001` | Sec 1, 5 (p. 1, 5) | Phase 17, 18 | k6 load test: 300+ WS (500 stress target), sub-second sync |
| `NFR-002` | Sec 5 (p. 5) | Phase 6, 15, 17 | Code audit (no `postgres_changes` on high-write tables) + k6 DB CPU `< 15%` |
| `NFR-003` | Sec 5 (p. 5) | Phase 2, 17 | Config audit (`DATABASE_URL` port `6543`) + k6 connection pool stability |
| `NFR-004` | Sec 5 (p. 5) | Phase 7, 11, 17 | SQL lock-order review + k6 burst test with `0–1500ms` client jitter |
| `NFR-005` | Sec 5 (p. 5) | Phase 2, 5, 12 | TypeScript strict build + Playwright responsive/accessibility checks |
| `NFR-006` | Sec 5, 8 (p. 5, 8) | Phase 6, 15 | Playwright chaos test: WS drop & refresh restores authoritative server state |
| `SEC-001` | Sec 2, 6 (p. 1, 6) | Phase 4, 5 | Auth integration test: unauthenticated requests rejected |
| `SEC-002` | Sec 2, 8 (p. 1–2, 8) | Phase 4, 16 | Vitest RLS/middleware matrix across `PARTICIPANT`, `JUDGE`, `ADMIN`, `SPECTATOR` |
| `SEC-003` | Sec 6, 8 (p. 6, 8) | Phase 4, 7, 16 | DB integration test: direct `SELECT` on `r1_scenarios` fails for participants |
| `SEC-004` | Sec 4.1, 6, 8 (p. 2, 7, 8) | Phase 4, 7, 16 | Vitest + Playwright DevTools check: `get_my_turn_view` returns only caller role |
| `SEC-005` | Sec 1, 2, 8 (p. 1, 8) | Phase 10, 16 | Playwright/API test: Judge Portal responses exclude bid counts & total raised |
| `SEC-006` | Sec 5, 8 (p. 5, 8) | Phase 2, 4, 16 | Bundle inspection (no service-role key) + Zod boundary fuzz tests |
| `SEC-007` | Sec 1, 4.1 (p. 1–3) | Phase 7 | Verified by role-split payload isolation + Co-Sign lock enforcement |
| `FIN-001` | Sec 1, 4.2, 6 (p. 1, 4, 5–6) | Phase 3, 10, 11 | DB integration: `r1_runway` changes never mutate `available_ec`/`reserved_ec` |
| `FIN-002` | Sec 1, 6, 8 (p. 1, 6, 8) | Phase 3, 9, 11, 16 | DB constraint tests: negative wallet or equity `< 0` / `> 49%` rejected |
| `FIN-003` | Sec 1, 6, 8 (p. 1, 7, 8) | Phase 3, 11, 16 | DB + RPC test: `place_investment_offer` on own startup rejected |
| `FIN-004` | Sec 4.3, 6 (p. 4, 7) | Phase 11, 16 | Vitest RPC test: atomic `available_ec` -> `reserved_ec` + freeze guard |
| `FIN-005` | Sec 4.3, 6 (p. 4, 7) | Phase 11, 16, 17 | Phase 11 Gate: 20 simultaneous accepts on last `5%` -> 1 succeeds, 19 fail |
| `FIN-006` | Sec 6 (p. 7) | Phase 11, 16 | Vitest RPC test: `withdraw_or_reject_offer` refunds `reserved_ec` -> `available_ec` |
| `FIN-007` | Sec 4.3, 6 (p. 4, 7) | Phase 11, 14, 16 | Vitest RPC test: `freeze_and_reconcile_market` expires `PENDING` & refunds escrow |
| `FIN-008` | Sec 1, 6 (p. 1, 7) | Phase 3, 11, 16 | DB RLS/privilege test: `UPDATE` and `DELETE` on `transactions_ledger` denied |
| `OPS-001` | Sec 5, 9 (p. 5, 9) | Phase 17, 18 | Pre-event checklist: Supabase Pro tier active (500 WS limit verified) |
| `OPS-002` | Sec 5 (p. 5) | Phase 12, 18 | Arena header link verified in dress rehearsal |
| `OPS-003` | Sec 5, 8 (p. 5, 8) | Phase 13, 15 | CSV export parity test + Google Sheets sync verification |
| `OPS-004` | Sec 8 (p. 8) | Phase 13, 15, 18 | Simulated wallet freeze, export, reconcile, and resume in Phase 18 rehearsal |
| `OPS-005` | Sec 9 (p. 9) | Phase 18 | Phase 18 Gate: full 3-round volunteer dress rehearsal passed |


## EWE-012R1 Decisions Traceability Note
- `OQ-025`, `OQ-026`, `OQ-027`, and `OQ-028` resolved by `DEC-032`, `DEC-033`, `DEC-034`, and `DEC-035` (`20261212043000_arena_market_rules_formalization.sql`), verified in `supabase/tests/r3_arena_rules_verification.sql`.

- **EWE-013 Admin Control Tower**: `get_admin_control_tower_snapshot()` (`20261213010000_admin_control_tower_snapshot.sql`), `AdminControlTower` (`src/modules/admin/`), verified in `supabase/tests/admin_control_tower_verification.sql` and `src/test/admin-control-tower.test.tsx`.

- **EWE-014 Final Scoring, Leaderboard & Awards**: `20261213020000_final_scoring_and_awards.sql`, `src/modules/leaderboard/`, `/judge/round-3`, `/leaderboard`, verified in `supabase/tests/final_scoring_verification.sql` and `src/test/leaderboard.test.tsx`. (`OQ-029`–`OQ-031` open.)

- **EWE-014R1 Final Scoring Rules**: `OQ-029`, `OQ-030`, and `OQ-031` resolved by `DEC-037`, `DEC-038`, and `DEC-039` (`20261213030000_final_scoring_tie_breaks.sql`), verified in `supabase/tests/final_scoring_verification.sql`.

- **EWE-015 Realtime Recovery & Resilience**: `src/modules/realtime/client/use-resilient-reconcile.ts`, enhanced `arena-channel.ts`, wired across Admin Control Tower, Live Arena, Gauntlet, and Leaderboard; verified in `src/test/realtime-resilience.test.tsx`.

- **EWE-016 Security, Integration, Load & Concurrency Hardening**: `20261213040000_security_hardening_ewe016.sql`, `next.config.ts` security headers, verified in `supabase/tests/security_hardening_verification.sql` and 80-team/320-participant stress run.

- **EWE-017 Production Deployment & Rehearsal**: `src/app/api/health/route.ts`, `20261213050000_production_readiness_and_provisioning.sql`, `docs/PRODUCTION_RUNBOOK.md`, `docs/EVENT_DAY_CHECKLIST.md`, verified via 80-team rehearsal.

- **EWE-018 Dynamic Round 1 Scenarios**: `20261213060000_r1_dynamic_team_scenarios.sql`, `r1_team_scenarios`, `initialize_round_one_team_scenarios()`, verified in `supabase/tests/r1_dynamic_scenarios_verification.sql`.


## EWE-020 — Staff Provisioning & Access Management

| Requirement | Implementation | Verification |
| --- | --- | --- |
| First-Admin Bootstrap (`/setup/bootstrap-admin`) | `bootstrapFirstAdmin()`, `bootstrap_claim_first_admin()` | `src/test/staff.test.tsx`, `verify_ewe020_staff.mjs` |
| Staff Console (`/admin/staff`) | `StaffManagementWorkspace`, `createStaffUserAction`, `changeStaffRoleAction`, `toggleStaffStatusAction`, `resetStaffPasswordAction` | `src/test/staff.test.tsx`, `verify_ewe020_staff.mjs` |
| Last-Admin & Self-Demotion Protection | `set_staff_system_role()`, `set_staff_active_status()` | `verify_ewe020_staff.mjs` |
| Immutable Staff Audit Trail | `public.staff_audit_logs`, `record_staff_audit_event()` | `verify_ewe020_staff.mjs` |
| Self-Service Team Creation (`/join`) | `create_team_and_claim_ceo()`, `createTeamAction()`, `OnboardingForm` (`CREATE` / `JOIN`) | `src/test/self-service-team.test.tsx`, `verify_ewe020r3_self_service.mjs` |
| Round 1 Advanced Case Simulation (`R1_CASE_V2`) | `_generate_r1_team_scenario_payload()`, `resolve_r1_turn()` modifiers, `GauntletWorkspace` structured case UX | `src/test/r1-advanced-case.test.tsx`, `verify_ewe021_advanced_r1.mjs`, `simulate_ewe021_balance.mjs` |
