# Staff Provisioning & Access Management (`EWE-020`)

## 1. Zero-CLI First-Admin Bootstrap (`/setup/bootstrap-admin`)
1. Configure server-only `VENTRIX_BOOTSTRAP_ADMIN_SECRET` in `.env.local` (local) or Vercel Environment Variables (production). Never use `NEXT_PUBLIC_`.
2. Deploy or start VENTRIX against a fresh database (`0` active `ADMIN` profiles).
3. Open `/setup/bootstrap-admin` and submit Full Name, Email, Password, and the Bootstrap Secret.
4. Server verifies `VENTRIX_BOOTSTRAP_ADMIN_SECRET` with `timingSafeSecretMatch`, creates the Auth user via `SUPABASE_SERVICE_ROLE_KEY`, and calls `bootstrap_claim_first_admin(p_user_id, p_full_name)` under `pg_advisory_xact_lock`.
5. If a concurrent request already created the first `ADMIN`, the second request receives `BOOTSTRAP_ALREADY_COMPLETED` and deletes its orphan Auth user.
6. Once `>= 1` active `ADMIN` exists, `/setup/bootstrap-admin` is permanently locked (`BOOTSTRAP_ALREADY_COMPLETED`). Optionally rotate or remove `VENTRIX_BOOTSTRAP_ADMIN_SECRET` after setup.

## 2. Normal Staff Operations (`/admin/staff`)
- Accessed from **Admin Control Tower (`/admin`) → Staff & Access**.
- Protected by `requireSystemRole("ADMIN")`; `PARTICIPANT` and `JUDGE` accounts are rejected.
- Supports:
  - **Add Admin / Add Judge**: Creates Auth user with temporary password (auto-generated 16-char cryptographic secret if omitted, shown once in UI, never stored in plaintext) and promotes via `set_staff_system_role` (`team_id = NULL`, `team_role = NULL`).
  - **Role Transitions**: `JUDGE ↔ ADMIN` via `set_staff_system_role` with explicit confirmation, `SELF_ROLE_CHANGE_FORBIDDEN`, and `LAST_ADMIN_PROTECTION`.
  - **Non-Destructive Deactivation & Reactivation**: Sets `profiles.is_active = FALSE` via `set_staff_active_status` and applies Supabase Auth `ban_duration: "876000h"` (`"none"` on reactivation). Historical `judge_scores` and `staff_audit_logs` remain completely intact.
  - **Temporary Password Reset**: Resets Auth password via server-side Admin API (`resetStaffPassword`) and records `STAFF_PASSWORD_RESET` in `staff_audit_logs` without logging password values.

## 3. Passwordless Anonymous Auth Participant Entry (`/join`)
- **Zero-Email Participant Flow**: Participants never enter an email or password. Opening `/join` (or `/team/onboarding`) establishes a Supabase Anonymous Auth session (`signInAnonymously`), creates a `PARTICIPANT` profile, validates the case-normalized Team Code via `get_team_role_availability()`, and atomically claims `CEO`, `CTO`, `CFO`, or `CMO` with their Display Name via `join_team_and_claim_role()`.
- **Team Provisioning & Role Recovery (`/admin/teams`)**: Admins create teams with server-generated `EQT-XXXXXX` codes (`admin_create_team()`), inspect 4/4 onboarding coverage (`admin_list_teams_and_rosters()`), and release or reassign participant seats (`admin_release_participant_role()`, `admin_reassign_participant_role()`) with explicit confirmation and `team_access_audit_logs` auditing while preserving Round 1 history.
- **Supabase Cloud Requirement**: Enable **Anonymous Sign-Ins** under Supabase Dashboard → Authentication → Providers (`enable_anonymous_sign_ins = true` is preconfigured in `supabase/config.toml` for local development).
