-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261213070000_staff_provisioning_and_access.sql
-- Phase: EWE-020 (Staff Provisioning & Access Management)
--
-- Scope:
--   - Add is_active flag to public.profiles (non-destructive deactivation)
--   - Create immutable public.staff_audit_logs table with ADMIN-only read RLS
--   - Add concurrency-safe bootstrap_claim_first_admin() (service_role only)
--   - Add hardened set_staff_system_role(), set_staff_active_status(), and
--     record_staff_audit_event() SECURITY DEFINER RPCs
--   - Update get_pre_event_readiness() to count active ADMIN and JUDGE accounts
-- =============================================================================

-- 1. Non-destructive account status on public.profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

CREATE INDEX IF NOT EXISTS idx_profiles_staff_role_active
  ON public.profiles (system_role, is_active)
  WHERE system_role IN ('ADMIN', 'JUDGE');

-- 2. Immutable staff access audit trail
CREATE TABLE IF NOT EXISTS public.staff_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  target_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  action TEXT NOT NULL CHECK (
    action IN (
      'BOOTSTRAP_ADMIN_CREATED',
      'STAFF_CREATED',
      'STAFF_ROLE_CHANGED',
      'STAFF_DEACTIVATED',
      'STAFF_REACTIVATED',
      'STAFF_PASSWORD_RESET'
    )
  ),
  old_role TEXT CHECK (old_role IS NULL OR old_role IN ('PARTICIPANT', 'JUDGE', 'ADMIN')),
  new_role TEXT CHECK (new_role IS NULL OR new_role IN ('PARTICIPANT', 'JUDGE', 'ADMIN')),
  details JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_staff_audit_logs_created_at
  ON public.staff_audit_logs (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_staff_audit_logs_target_user
  ON public.staff_audit_logs (target_user_id, created_at DESC);

ALTER TABLE public.staff_audit_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.staff_audit_logs FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.staff_audit_logs TO authenticated;

DROP POLICY IF EXISTS staff_audit_logs_select_admin ON public.staff_audit_logs;
CREATE POLICY staff_audit_logs_select_admin
  ON public.staff_audit_logs
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

-- 3. Concurrency-safe first-Admin bootstrap RPC (service_role only)
CREATE OR REPLACE FUNCTION public.bootstrap_claim_first_admin(
  p_user_id UUID,
  p_full_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_admin_count INTEGER := 0;
  v_clean_name TEXT;
  v_profile public.profiles%ROWTYPE;
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'INVALID_USER_ID' USING ERRCODE = 'P0001';
  END IF;

  -- Serialize concurrent bootstrap attempts across transactions
  PERFORM pg_advisory_xact_lock(hashtext('ventrix_bootstrap_first_admin'));

  SELECT COUNT(*)::INTEGER
  INTO v_admin_count
  FROM public.profiles
  WHERE system_role = 'ADMIN' AND is_active = TRUE;

  IF v_admin_count > 0 THEN
    RAISE EXCEPTION 'BOOTSTRAP_ALREADY_COMPLETED' USING ERRCODE = 'P0001';
  END IF;

  v_clean_name := NULLIF(BTRIM(p_full_name), '');

  UPDATE public.profiles
  SET
    system_role = 'ADMIN',
    full_name = COALESCE(v_clean_name, full_name),
    team_id = NULL,
    team_role = NULL,
    is_active = TRUE
  WHERE id = p_user_id
  RETURNING * INTO v_profile;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'PROFILE_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.staff_audit_logs (
    actor_user_id,
    target_user_id,
    action,
    old_role,
    new_role,
    details
  )
  VALUES (
    p_user_id,
    p_user_id,
    'BOOTSTRAP_ADMIN_CREATED',
    'PARTICIPANT',
    'ADMIN',
    jsonb_build_object('source', 'bootstrap_setup')
  );

  RETURN jsonb_build_object(
    'user_id', v_profile.id,
    'full_name', v_profile.full_name,
    'system_role', v_profile.system_role,
    'is_active', v_profile.is_active
  );
END;
$$;

REVOKE ALL ON FUNCTION public.bootstrap_claim_first_admin(UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.bootstrap_claim_first_admin(UUID, TEXT) TO service_role;

-- 4. Hardened staff role assignment RPC (ADMIN or service_role)
CREATE OR REPLACE FUNCTION public.set_staff_system_role(
  p_user_id UUID,
  p_role TEXT,
  p_actor_user_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(
    NULLIF(current_setting('request.jwt.claim.role', TRUE), ''),
    NULLIF(current_setting('request.jwt.claims', TRUE), '')::jsonb ->> 'role',
    ''
  );
  v_caller_uid UUID := auth.uid();
  v_actor_id UUID;
  v_caller_role TEXT;
  v_target public.profiles%ROWTYPE;
  v_active_admins INTEGER := 0;
  v_audit_action TEXT;
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'INVALID_USER_ID' USING ERRCODE = 'P0001';
  END IF;

  IF p_role NOT IN ('ADMIN', 'JUDGE') THEN
    RAISE EXCEPTION 'INVALID_STAFF_ROLE' USING ERRCODE = 'P0001';
  END IF;

  IF v_caller_uid IS NOT NULL THEN
    SELECT p.system_role INTO v_caller_role
    FROM public.profiles p
    WHERE p.id = v_caller_uid AND p.is_active = TRUE;

    IF v_caller_role IS DISTINCT FROM 'ADMIN' THEN
      RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
    END IF;
    v_actor_id := v_caller_uid;
  ELSIF v_jwt_role = 'service_role' THEN
    IF p_actor_user_id IS NULL THEN
      RAISE EXCEPTION 'ACTOR_REQUIRED' USING ERRCODE = 'P0001';
    END IF;
    SELECT p.system_role INTO v_caller_role
    FROM public.profiles p
    WHERE p.id = p_actor_user_id AND p.is_active = TRUE;

    IF v_caller_role IS DISTINCT FROM 'ADMIN' THEN
      RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
    END IF;
    v_actor_id := p_actor_user_id;
  ELSE
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('ventrix_staff_access_lock'));

  SELECT * INTO v_target
  FROM public.profiles
  WHERE id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TARGET_USER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_target.system_role = 'PARTICIPANT' AND v_target.team_id IS NOT NULL THEN
    RAISE EXCEPTION 'PARTICIPANT_HAS_TEAM' USING ERRCODE = 'P0001';
  END IF;

  IF v_actor_id = p_user_id AND p_role <> 'ADMIN' THEN
    RAISE EXCEPTION 'SELF_ROLE_CHANGE_FORBIDDEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_target.system_role = 'ADMIN' AND p_role <> 'ADMIN' AND v_target.is_active THEN
    SELECT COUNT(*)::INTEGER
    INTO v_active_admins
    FROM public.profiles
    WHERE system_role = 'ADMIN' AND is_active = TRUE;

    IF v_active_admins <= 1 THEN
      RAISE EXCEPTION 'LAST_ADMIN_PROTECTION' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_target.system_role = p_role AND v_target.team_id IS NULL AND v_target.team_role IS NULL THEN
    RETURN jsonb_build_object(
      'user_id', v_target.id,
      'old_role', v_target.system_role,
      'new_role', v_target.system_role,
      'changed', FALSE
    );
  END IF;

  UPDATE public.profiles
  SET
    system_role = p_role,
    team_id = NULL,
    team_role = NULL
  WHERE id = p_user_id;

  v_audit_action := CASE
    WHEN v_target.system_role = 'PARTICIPANT' THEN 'STAFF_CREATED'
    ELSE 'STAFF_ROLE_CHANGED'
  END;

  INSERT INTO public.staff_audit_logs (
    actor_user_id,
    target_user_id,
    action,
    old_role,
    new_role,
    details
  )
  VALUES (
    v_actor_id,
    p_user_id,
    v_audit_action,
    v_target.system_role,
    p_role,
    jsonb_build_object('is_active', v_target.is_active)
  );

  RETURN jsonb_build_object(
    'user_id', p_user_id,
    'old_role', v_target.system_role,
    'new_role', p_role,
    'changed', TRUE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_staff_system_role(UUID, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_staff_system_role(UUID, TEXT, UUID) TO authenticated, service_role;

-- 5. Hardened staff active-status toggle RPC (ADMIN or service_role)
CREATE OR REPLACE FUNCTION public.set_staff_active_status(
  p_user_id UUID,
  p_is_active BOOLEAN,
  p_actor_user_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(
    NULLIF(current_setting('request.jwt.claim.role', TRUE), ''),
    NULLIF(current_setting('request.jwt.claims', TRUE), '')::jsonb ->> 'role',
    ''
  );
  v_caller_uid UUID := auth.uid();
  v_actor_id UUID;
  v_caller_role TEXT;
  v_target public.profiles%ROWTYPE;
  v_active_admins INTEGER := 0;
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'INVALID_USER_ID' USING ERRCODE = 'P0001';
  END IF;

  IF v_caller_uid IS NOT NULL THEN
    SELECT p.system_role INTO v_caller_role
    FROM public.profiles p
    WHERE p.id = v_caller_uid AND p.is_active = TRUE;

    IF v_caller_role IS DISTINCT FROM 'ADMIN' THEN
      RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
    END IF;
    v_actor_id := v_caller_uid;
  ELSIF v_jwt_role = 'service_role' THEN
    IF p_actor_user_id IS NULL THEN
      RAISE EXCEPTION 'ACTOR_REQUIRED' USING ERRCODE = 'P0001';
    END IF;
    SELECT p.system_role INTO v_caller_role
    FROM public.profiles p
    WHERE p.id = p_actor_user_id AND p.is_active = TRUE;

    IF v_caller_role IS DISTINCT FROM 'ADMIN' THEN
      RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
    END IF;
    v_actor_id := p_actor_user_id;
  ELSE
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('ventrix_staff_access_lock'));

  SELECT * INTO v_target
  FROM public.profiles
  WHERE id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TARGET_USER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_target.system_role NOT IN ('ADMIN', 'JUDGE') THEN
    RAISE EXCEPTION 'NOT_STAFF_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  IF NOT p_is_active THEN
    IF v_actor_id = p_user_id THEN
      RAISE EXCEPTION 'SELF_DEACTIVATION_FORBIDDEN' USING ERRCODE = 'P0001';
    END IF;

    IF v_target.system_role = 'ADMIN' AND v_target.is_active THEN
      SELECT COUNT(*)::INTEGER
      INTO v_active_admins
      FROM public.profiles
      WHERE system_role = 'ADMIN' AND is_active = TRUE;

      IF v_active_admins <= 1 THEN
        RAISE EXCEPTION 'LAST_ADMIN_PROTECTION' USING ERRCODE = 'P0001';
      END IF;
    END IF;
  END IF;

  IF v_target.is_active = p_is_active THEN
    RETURN jsonb_build_object(
      'user_id', p_user_id,
      'is_active', p_is_active,
      'changed', FALSE
    );
  END IF;

  UPDATE public.profiles
  SET is_active = p_is_active
  WHERE id = p_user_id;

  INSERT INTO public.staff_audit_logs (
    actor_user_id,
    target_user_id,
    action,
    old_role,
    new_role,
    details
  )
  VALUES (
    v_actor_id,
    p_user_id,
    CASE WHEN p_is_active THEN 'STAFF_REACTIVATED' ELSE 'STAFF_DEACTIVATED' END,
    v_target.system_role,
    v_target.system_role,
    jsonb_build_object('is_active', p_is_active)
  );

  RETURN jsonb_build_object(
    'user_id', p_user_id,
    'is_active', p_is_active,
    'changed', TRUE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_staff_active_status(UUID, BOOLEAN, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_staff_active_status(UUID, BOOLEAN, UUID) TO authenticated, service_role;

-- 6. Service-only audit helper for password resets (never stores secrets)
CREATE OR REPLACE FUNCTION public.record_staff_audit_event(
  p_actor_user_id UUID,
  p_target_user_id UUID,
  p_action TEXT,
  p_old_role TEXT DEFAULT NULL,
  p_new_role TEXT DEFAULT NULL,
  p_details JSONB DEFAULT '{}'::jsonb
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_id UUID;
BEGIN
  INSERT INTO public.staff_audit_logs (
    actor_user_id,
    target_user_id,
    action,
    old_role,
    new_role,
    details
  )
  VALUES (
    p_actor_user_id,
    p_target_user_id,
    p_action,
    p_old_role,
    p_new_role,
    COALESCE(p_details, '{}'::jsonb)
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_staff_audit_event(UUID, UUID, TEXT, TEXT, TEXT, JSONB) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_staff_audit_event(UUID, UUID, TEXT, TEXT, TEXT, JSONB) TO service_role;

-- 7. Update get_pre_event_readiness() to count active ADMIN and JUDGE accounts
CREATE OR REPLACE FUNCTION public.get_pre_event_readiness()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_team_count INTEGER := 0;
  v_active_r1_count INTEGER := 0;
  v_r1_dyn_complete INTEGER := 0;
  v_invalid_codes INTEGER := 0;
  v_admin_count INTEGER := 0;
  v_judge_count INTEGER := 0;
  v_dup_roles INTEGER := 0;
  v_r1_fin INTEGER := 0;
  v_r2_fin INTEGER := 0;
  v_r3_wal INTEGER := 0;
  v_r3_seq INTEGER := 0;
  v_offers_cnt INTEGER := 0;
  v_ledger_cnt INTEGER := 0;
  v_final_cnt INTEGER := 0;
  v_ready BOOLEAN := TRUE;
  v_checks JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id AND p.is_active = TRUE;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  SELECT COUNT(*)::INTEGER INTO v_team_count FROM public.teams;
  SELECT COUNT(*)::INTEGER INTO v_active_r1_count FROM public.teams WHERE status = 'ACTIVE_R1';
  SELECT COUNT(*)::INTEGER INTO v_r1_dyn_complete
  FROM (
    SELECT t.id
    FROM public.teams t
    JOIN public.r1_team_scenarios ts ON ts.team_id = t.id
    WHERE t.status = 'ACTIVE_R1'
    GROUP BY t.id
    HAVING COUNT(*) = 8
  ) dyn;

  SELECT COUNT(*)::INTEGER INTO v_invalid_codes FROM public.teams WHERE team_code IS NULL OR BTRIM(team_code) = '';
  SELECT COUNT(*)::INTEGER INTO v_admin_count FROM public.profiles WHERE system_role = 'ADMIN' AND is_active = TRUE;
  SELECT COUNT(*)::INTEGER INTO v_judge_count FROM public.profiles WHERE system_role = 'JUDGE' AND is_active = TRUE;
  SELECT COUNT(*)::INTEGER INTO v_dup_roles FROM (
    SELECT team_id, team_role FROM public.profiles WHERE team_id IS NOT NULL AND team_role IS NOT NULL GROUP BY team_id, team_role HAVING COUNT(*) > 1
  ) d;
  SELECT COUNT(*)::INTEGER INTO v_r1_fin FROM public.r1_finalizations;
  SELECT COUNT(*)::INTEGER INTO v_r2_fin FROM public.r2_finalizations;
  SELECT COUNT(*)::INTEGER INTO v_r3_wal FROM public.r3_wallet_initializations;
  SELECT COUNT(*)::INTEGER INTO v_r3_seq FROM public.r3_pitch_sequence;
  SELECT COUNT(*)::INTEGER INTO v_offers_cnt FROM public.offers;
  SELECT COUNT(*)::INTEGER INTO v_ledger_cnt FROM public.transactions_ledger;
  SELECT COUNT(*)::INTEGER INTO v_final_cnt FROM public.final_results;

  v_ready := (
    v_state.phase = 'LOBBY'
    AND v_team_count > 0
    AND v_r1_dyn_complete = v_active_r1_count
    AND v_invalid_codes = 0
    AND v_admin_count >= 1
    AND v_dup_roles = 0
    AND v_r1_fin = 0
    AND v_r2_fin = 0
    AND v_r3_wal = 0
    AND v_r3_seq = 0
    AND v_offers_cnt = 0
    AND v_ledger_cnt = 0
    AND v_final_cnt = 0
    AND NOT v_state.wallets_frozen
  );

  v_checks := jsonb_build_array(
    jsonb_build_object('check', 'event_state_lobby', 'status', CASE WHEN v_state.phase = 'LOBBY' THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'team_count_nonzero', 'status', CASE WHEN v_team_count > 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'r1_dynamic_scenarios_complete', 'status', CASE WHEN v_active_r1_count > 0 AND v_r1_dyn_complete = v_active_r1_count THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'admin_count_min_1', 'status', CASE WHEN v_admin_count >= 1 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'judge_count_min_1', 'status', CASE WHEN v_judge_count >= 1 THEN 'PASS' ELSE 'WARN' END),
    jsonb_build_object('check', 'valid_team_codes', 'status', CASE WHEN v_invalid_codes = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_duplicate_roles', 'status', CASE WHEN v_dup_roles = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_stale_r1_finalization', 'status', CASE WHEN v_r1_fin = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_stale_r2_finalization', 'status', CASE WHEN v_r2_fin = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_r3_wallets_initialized', 'status', CASE WHEN v_r3_wal = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_pitch_sequence_initialized', 'status', CASE WHEN v_r3_seq = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_offers_or_ledger_residue', 'status', CASE WHEN v_offers_cnt = 0 AND v_ledger_cnt = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_final_results', 'status', CASE WHEN v_final_cnt = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'wallets_not_frozen', 'status', CASE WHEN NOT v_state.wallets_frozen THEN 'PASS' ELSE 'FAIL' END)
  );

  RETURN jsonb_build_object(
    'status', CASE WHEN v_ready THEN 'READY' ELSE 'NOT_READY' END,
    'counts', jsonb_build_object(
      'teams', v_team_count,
      'r1_dynamic_teams', v_r1_dyn_complete,
      'admins', v_admin_count,
      'judges', v_judge_count
    ),
    'checks', v_checks
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_pre_event_readiness() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_pre_event_readiness() TO authenticated;
