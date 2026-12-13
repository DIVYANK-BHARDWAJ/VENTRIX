# VENTRIX Event-Day Operations Checklist

## Pre-Event (Before Participants Enter)
- [ ] `GET /api/health` returns `200 OK` (`dbReachable: true`).
- [ ] All migrations applied; zero test/demo fixtures present.
- [ ] Admin & Judge accounts provisioned in `profiles`.
- [ ] Teams provisioned via `admin_provision_teams()`; team codes distributed privately.
- [ ] `get_pre_event_readiness()` returns `READY`.
- [ ] Take pre-event database backup.

## Round 1 — The Genesis
- [ ] Transition `LOBBY -> R1_ACTIVE` in Admin Control Tower.
- [ ] Open and resolve Turns 1–8 sequentially (`set_r1_turn_state`, `resolve_r1_turn`).
- [ ] Transition `R1_ACTIVE -> R1_ELIMINATION_LOCKED` (confirm prompt).
- [ ] Take pre-R1-finalization backup; execute **Finalize Round 1** (`finalize_round_one()`).

## Round 2 — Build & Value + Judging
- [ ] Transition `R1_ELIMINATION_LOCKED -> R2_BUILD`.
- [ ] Set Round 2 submission deadline (`set_r2_deadline()`).
- [ ] After deadline elapses, transition `R2_BUILD -> R2_JUDGING`.
- [ ] Monitor Judging Progress in Control Tower until `missingScorecards = 0` (`J * Q`).
- [ ] Take pre-R2-finalization backup; execute **Finalize Round 2** (`finalize_round_two()`).

## Round 3 — The Equity Arena
- [ ] Transition `R2_JUDGING -> R3_ARENA_LIVE`.
- [ ] Click **Initialize Wallets** (`initialize_round_three_wallets()`) and **Initialize Pitch Order** (`initialize_r3_pitch_sequence()`).
- [ ] Run each finalist slot (`Start Pitch` -> `Advance Stage` to `QA` -> `Advance Stage` to `NEGOTIATE` -> `Next Pitch`).
- [ ] Take pre-freeze backup; execute **Freeze & Reconcile Market** (`freeze_and_reconcile_market()`).

## Final Scoring & Publication
- [ ] Confirm all Round 3 judge scorecards (`3 * J * F`) are complete.
- [ ] Assign startup `assessment_band` (`EXCEPTIONAL`/`STRONG`/`MEETS`/`WEAK`) for all finalists.
- [ ] Take pre-finalization backup; execute **Finalize Results** (`finalize_competition_results()`).
- [ ] Execute **Publish Results** (`transition_event_phase('RESULTS_PUBLISHED')`) and verify `/leaderboard`.
- [ ] Initialize dynamic Round 1 scenarios (`initialize_round_one_team_scenarios()`) before running `get_pre_event_readiness()`.


## Staff & Access Readiness (EWE-020)

- [ ] First `ADMIN` bootstrapped via `/setup/bootstrap-admin` and bootstrap route confirmed locked (`BOOTSTRAP_ALREADY_COMPLETED`).
- [ ] All Judges and backup Admins provisioned via `/admin/staff` (zero manual Supabase Studio edits).
- [ ] `get_pre_event_readiness()` reports `admins >= 1` and expected active `judges` count.
- [ ] Participants onboarded via `/join` (**Create Team** as `CEO` or **Join Team** as `CTO`/`CFO`/`CMO`) and all active teams show `4/4 READY` in `/admin/teams`.
