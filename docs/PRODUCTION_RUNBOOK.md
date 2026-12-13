# VENTRIX Production Runbook

**Platform**: VENTRIX | **Competition**: Equity Wars | **Target Stack**: Next.js 16 (Vercel) + Supabase (PostgreSQL 16 + Auth + Realtime Broadcast)

---

## 1. Environment Variables

| Variable | Classification | Required | Purpose |
| --- | --- | --- | --- |
| `NEXT_PUBLIC_APP_NAME` | `PUBLIC` | Yes (default `VENTRIX`) | Application display name |
| `NEXT_PUBLIC_APP_URL` | `PUBLIC` | Yes | Canonical production origin (`https://<domain>`) |
| `NEXT_PUBLIC_SUPABASE_URL` | `PUBLIC` | Yes | Supabase project URL |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | `PUBLIC` | Yes | Supabase publishable/anon key |
| `SUPABASE_SERVICE_ROLE_KEY` | `SECRET` / `SERVER_ONLY` | Yes | Privileged server-only key (never in client bundles) |
| `DATABASE_URL` | `SECRET` / `SERVER_ONLY` | Optional (Recommended) | Supavisor transaction pooler URL (port `6543`) |
| `VERCEL_GIT_COMMIT_SHA` | `SERVER_ONLY` | Auto (Vercel) | Safe commit identifier surfaced by `/api/health` |

## 2. Supabase Production Configuration

1. **Migrations**: Apply `supabase/migrations/*.sql` in chronological order against a clean PostgreSQL 16 database (`supabase db push` or CI migration step). No manual SQL edits are required.
2. **Seed Policy**: Production environments must **never** load dev/test fixtures (no fake teams, test judges, test admins, or sample transactions).
3. **Auth & Redirect URLs**:
   - Set **Site URL** to `https://<production-domain>` (never `localhost`).
   - Add `https://<production-domain>/**` and preview URLs to **Redirect URLs**.
   - Ensure HTTPS is enforced so Supabase Auth cookies remain `Secure` and `HttpOnly`.
4. **Connection Pooling**: Route server DB connections through **Supavisor Transaction Pooler (port `6543`)** to prevent serverless connection exhaustion during turn-end and trading bursts.
5. **Realtime**: Ensure Broadcast is enabled; clients subscribe to `ventrix:arena` as a hint-only channel and reconcile via PostgreSQL RPCs.

## 3. Event Bootstrap & Provisioning

1. **First Admin**: Create the operator account in Supabase Auth, then assign `system_role = 'ADMIN'` in `public.profiles` via SQL Editor / service-role script. Never expose self-promotion.
2. **Judges**: Create judge accounts in Supabase Auth and set `system_role = 'JUDGE'` in `public.profiles`. Verify judge count before event start.
3. **Teams**: Provision competing teams via `ADMIN`-only `public.admin_provision_teams(p_teams JSONB)` during `LOBBY`. Distribute `team_code` privately to each team; participants join via `/team/onboarding`.
4. **Configure Limits**: Verify `event_state.r1_advance_limit` and `event_state.r2_advance_limit` match organizer rules.
5. **Readiness Gate**: Run `public.get_pre_event_readiness()` as `ADMIN` and confirm `status = 'READY'` (`0` `FAIL` checks).

## 4. Database Backup & Restore Plan

Take logical/snapshot backups before each irreversible milestone:
1. Before event start (`LOBBY`, post-bootstrap)
2. Before `finalize_round_one()`
3. Before `finalize_round_two()`
4. Before `R3_ARENA_LIVE`
5. Before `finalize_competition_results()` and `RESULTS_PUBLISHED`

*Note*: Automated backups are not configured by the repository itself; configure Supabase daily/PITR backups or run `pg_dump` before each milestone. Restore replaces DB state to the snapshot point and does not recover transactions committed after the snapshot.

## 5. Incident Priority Model

- **SEV-1 (Critical)**: Financial invariant violation, database unavailable, or competition blocked from advancing.
- **SEV-2 (High)**: Single workflow/role impaired, or Realtime Broadcast degraded (mitigated by `useResilientReconcile()` snapshot fallback).
- **SEV-3 (Low)**: Non-blocking UI/display issue.

## 6. Failure Recovery Runbook

| Issue | Operator Procedure |
| --- | --- |
| Participant cannot log in | Verify Supabase Auth user exists, email confirmed, and `NEXT_PUBLIC_SUPABASE_URL` / redirect URLs match production domain. |
| Team role conflict | `UNIQUE (team_id, team_role)` is authoritative; verify who claimed the role in `profiles` before any admin reassignment. |
| Judge cannot score | Confirm `profiles.system_role = 'JUDGE'`, target startup is `READY` (R2) or `QUALIFIED_R3` (R3), and phase is `R2_JUDGING` or `R3_ARENA_LIVE`/`R3_MARKET_FROZEN`. |
| Stale Admin UI | Click **Refresh Snapshot** in `/admin`; PostgreSQL guards reject stale transitions cleanly and reconcile UI. |
| Realtime outage | Do not panic; `useResilientReconcile()` automatically falls back to jittered 15s/30s polling + focus/visibility reconcile. |
| Stuck pending offer / Market freeze issue | Run `freeze_and_reconcile_market()` from Admin Control Tower (idempotent; expires all `PENDING` offers and refunds `reserved_ec`). |
| Finalization blocked | Check Control Tower Operational Warnings (e.g., missing judge scorecards `JUDGING_INCOMPLETE` or unassigned `assessment_band`). |

## 7. Clean Event Reset Policy

Do **not** expose a casual reset button in production. If a fresh event rerun is required, provision a new isolated database/project or execute a controlled pre-event migration reset outside live competition hours.

## 8. Deployment & Rollback Strategy

- **Health Endpoint**: Probe `GET /api/health` (`200 OK`, `{ status: "ok", dbReachable: true, commitSha }`).
- **Frontend-only rollback**: Roll back to the previous Vercel deployment only if compatible with the current PostgreSQL schema.
- **Migration-containing release**: Never blindly roll back forward-only SQL migrations in production; restore from the pre-migration backup snapshot if schema rollback is required.

## 9. Observability & Sanitization

- Inspect Vercel Deployment/Runtime logs, Supabase Postgres/Auth/Realtime logs, and `GET /api/health`.
- Never log `SUPABASE_SERVICE_ROLE_KEY`, JWTs, private investment rationales, or private judge scorecards.


## 10. Dynamic Round 1 Bootstrap Order (EWE-018)
1. Provision teams via `admin_provision_teams(p_teams)`.
2. Run `initialize_round_one_team_scenarios()` (`R1_DYNAMIC_V1`, `LOBBY` only).
3. Run `get_pre_event_readiness()` and verify `r1_dynamic_scenarios_complete = PASS` and `status = 'READY'`.
4. Start Round 1 (`LOBBY -> R1_ACTIVE`).


## First-Admin Production Bootstrap & Staff Provisioning (EWE-020)

1. Configure `VENTRIX_BOOTSTRAP_ADMIN_SECRET` in Vercel Server Environment Variables (never `NEXT_PUBLIC_`).
2. Deploy VENTRIX to production.
3. Visit `/setup/bootstrap-admin`, enter organizer details + bootstrap secret, and create the first `ADMIN`.
4. Verify `/setup/bootstrap-admin` now displays `BOOTSTRAP_ALREADY_COMPLETED` (locked). Optionally rotate or remove `VENTRIX_BOOTSTRAP_ADMIN_SECRET`.
5. Sign in at `/login` → `/admin` → **Staff & Access** (`/admin/staff`) to provision Judges and additional Admins without Supabase Studio.
6. Ensure **Anonymous Sign-Ins** is enabled in Supabase Auth Providers.
7. Open `/admin/teams` to provision competing teams (generating unpredictable `EQT-XXXXXX` codes) and direct participants to `/join` (Team Code + Display Name + Role, zero email/password).
8. Direct team founders to `/join` → **Create Team** to self-provision their team as `CEO` and share their generated `EQT-XXXXXX` code with their `CTO`, `CFO`, and `CMO` (Admin `/admin/teams` remains available for recovery and special operations).
