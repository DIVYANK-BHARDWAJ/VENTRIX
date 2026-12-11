-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261212002000_auth_and_rls.sql
-- Phase: EWE-004 (Authentication, Authorization & RLS Foundation)
--
-- Scope:
--   - Nullable full_name onboarding state for auth.users without metadata
--   - Hardened SECURITY DEFINER profile-provisioning trigger on auth.users
--   - Hardened SECURITY DEFINER RLS helper functions (preventing recursion)
--   - Row-Level Security enabled on all 10 public tables (deny-by-default)
--   - Strict r1_scenarios, transactions_ledger, and judge_scores isolation
-- =============================================================================

-- 1. Allow NULL full_name when signup metadata omits a usable name (CASE 1)
ALTER TABLE public.profiles
  ALTER COLUMN full_name DROP NOT NULL;

-- 2. Automatic Profile Provisioning on auth.users creation
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_full_name TEXT;
BEGIN
  v_full_name := NULLIF(BTRIM(NEW.raw_user_meta_data ->> 'full_name'), '');

  INSERT INTO public.profiles (id, full_name, system_role)
  VALUES (NEW.id, v_full_name, 'PARTICIPANT')
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.handle_new_user();

-- 3. Hardened RLS Helper Functions (avoid recursive policy lookups)
CREATE OR REPLACE FUNCTION public.current_system_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p.system_role
  FROM public.profiles p
  WHERE p.id = auth.uid();
$$;

REVOKE ALL ON FUNCTION public.current_system_role() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.current_system_role() TO authenticated;

CREATE OR REPLACE FUNCTION public.current_team_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p.team_id
  FROM public.profiles p
  WHERE p.id = auth.uid();
$$;

REVOKE ALL ON FUNCTION public.current_team_id() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.current_team_id() TO authenticated;

-- 4. Enable Row-Level Security on all 10 public tables (Default DENY)
ALTER TABLE public.teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.event_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.r1_scenarios ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.r1_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.startups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.offers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.judge_scores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_events ENABLE ROW LEVEL SECURITY;

-- 5. profiles RLS & column-level privilege hardening
-- Prevent authenticated users from updating system_role, team_id, or team_role
REVOKE INSERT, UPDATE, DELETE ON public.profiles FROM anon, authenticated;
GRANT SELECT ON public.profiles TO authenticated;
GRANT UPDATE (full_name) ON public.profiles TO authenticated;

CREATE POLICY profiles_select_own_or_admin
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (
    id = auth.uid()
    OR public.current_system_role() = 'ADMIN'
  );

CREATE POLICY profiles_update_own_full_name
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- 6. teams RLS
REVOKE INSERT, UPDATE, DELETE ON public.teams FROM anon, authenticated;

CREATE POLICY teams_select_own_or_staff
  ON public.teams
  FOR SELECT
  TO authenticated
  USING (
    id = public.current_team_id()
    OR public.current_system_role() IN ('JUDGE', 'ADMIN')
  );

-- 7. event_state RLS
REVOKE INSERT, UPDATE, DELETE ON public.event_state FROM anon, authenticated;

CREATE POLICY event_state_select_authenticated
  ON public.event_state
  FOR SELECT
  TO authenticated
  USING (auth.uid() IS NOT NULL);

-- 8. r1_scenarios RLS (Security-Critical: Direct SELECT revoked for all clients)
REVOKE ALL ON public.r1_scenarios FROM anon, authenticated;
-- Intentionally NO permissive policies for anon or authenticated.

-- 9. r1_submissions RLS (Mutations deferred to Phase 7 atomic RPCs)
REVOKE INSERT, UPDATE, DELETE ON public.r1_submissions FROM anon, authenticated;

CREATE POLICY r1_submissions_select_own_team_or_admin
  ON public.r1_submissions
  FOR SELECT
  TO authenticated
  USING (
    team_id = public.current_team_id()
    OR public.current_system_role() = 'ADMIN'
  );

-- 10. startups RLS (Cross-team mutations denied)
REVOKE INSERT, DELETE ON public.startups FROM anon, authenticated;

CREATE POLICY startups_select_own_team_or_staff
  ON public.startups
  FOR SELECT
  TO authenticated
  USING (
    team_id = public.current_team_id()
    OR public.current_system_role() IN ('JUDGE', 'ADMIN')
  );

CREATE POLICY startups_update_own_team
  ON public.startups
  FOR UPDATE
  TO authenticated
  USING (
    team_id = public.current_team_id()
    AND public.current_system_role() = 'PARTICIPANT'
  )
  WITH CHECK (
    team_id = public.current_team_id()
    AND public.current_system_role() = 'PARTICIPANT'
  );

-- 11. offers RLS (Judges excluded to preserve independence; mutations via Phase 11 RPCs)
REVOKE INSERT, UPDATE, DELETE ON public.offers FROM anon, authenticated;

CREATE POLICY offers_select_involved_teams_or_admin
  ON public.offers
  FOR SELECT
  TO authenticated
  USING (
    investor_team_id = public.current_team_id()
    OR target_team_id = public.current_team_id()
    OR public.current_system_role() = 'ADMIN'
  );

-- 12. transactions_ledger RLS (Immutable / append-only; no user INSERT/UPDATE/DELETE)
REVOKE INSERT, UPDATE, DELETE ON public.transactions_ledger FROM anon, authenticated;

CREATE POLICY transactions_ledger_select_own_team_or_admin
  ON public.transactions_ledger
  FOR SELECT
  TO authenticated
  USING (
    investor_team_id = public.current_team_id()
    OR public.current_system_role() = 'ADMIN'
  );

-- 13. judge_scores RLS (Participants excluded; judges see only own scores)
REVOKE INSERT, UPDATE, DELETE ON public.judge_scores FROM anon, authenticated;

CREATE POLICY judge_scores_select_own_judge_or_admin
  ON public.judge_scores
  FOR SELECT
  TO authenticated
  USING (
    (public.current_system_role() = 'JUDGE' AND judge_id = auth.uid())
    OR public.current_system_role() = 'ADMIN'
  );

-- 14. market_events RLS (Authenticated read; public spectator read deferred to Phase 14)
REVOKE INSERT, UPDATE, DELETE ON public.market_events FROM anon, authenticated;

CREATE POLICY market_events_select_authenticated
  ON public.market_events
  FOR SELECT
  TO authenticated
  USING (auth.uid() IS NOT NULL);
