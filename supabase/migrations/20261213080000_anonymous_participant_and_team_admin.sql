-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261213080000_anonymous_participant_and_team_admin.sql
-- Phase: EWE-020 (Participant Identity Amendment + Admin Team Management)
--
-- Scope:
--   - Update get_team_role_availability() & join_team_and_claim_role() for
--     case-normalized team codes and participant display names (no email)
--   - Add public.team_access_audit_logs (immutable, ADMIN-only read RLS)
--   - Add admin_create_team(), admin_list_teams_and_rosters(),
--     admin_release_participant_role(), and admin_reassign_participant_role()
--   - Extend get_pre_event_readiness() with participant onboarding coverage
-- =============================================================================

-- 1. Team & Participant Access Audit Trail
CREATE TABLE IF NOT EXISTS public.team_access_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  team_id UUID NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
  target_user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  action TEXT NOT NULL CHECK (
    action IN ('TEAM_CREATED', 'ROLE_RELEASED', 'ROLE_REASSIGNED')
  ),
  details JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_team_access_audit_logs_created_at
  ON public.team_access_audit_logs (created_at DESC);

ALTER TABLE public.team_access_audit_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.team_access_audit_logs FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.team_access_audit_logs TO authenticated;

DROP POLICY IF EXISTS team_access_audit_logs_select_admin ON public.team_access_audit_logs;
CREATE POLICY team_access_audit_logs_select_admin
  ON public.team_access_audit_logs
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

-- 2. Update get_team_role_availability() with case-normalized team code & claimed names
CREATE OR REPLACE FUNCTION public.get_team_role_availability(p_team_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_system_role TEXT;
  v_is_active BOOLEAN;
  v_code TEXT := UPPER(BTRIM(COALESCE(p_team_code, '')));
  v_team RECORD;
  v_taken_roles TEXT[];
  v_claimed_names JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role, p.is_active
  INTO v_system_role, v_is_active
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_system_role IS NULL OR v_is_active IS FALSE THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  IF v_system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_code = '' THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT t.id, t.name, t.domain, t.status
  INTO v_team
  FROM public.teams t
  WHERE UPPER(BTRIM(t.team_code)) = v_code;

  IF v_team.id IS NULL THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT
    COALESCE(ARRAY_AGG(p.team_role), ARRAY[]::TEXT[]),
    COALESCE(
      jsonb_object_agg(p.team_role, COALESCE(NULLIF(BTRIM(p.full_name), ''), 'Claimed')),
      '{}'::jsonb
    )
  INTO v_taken_roles, v_claimed_names
  FROM public.profiles p
  WHERE p.team_id = v_team.id
    AND p.team_role IS NOT NULL;

  RETURN jsonb_build_object(
    'teamName', v_team.name,
    'domain', v_team.domain,
    'roles', jsonb_build_object(
      'CEO', CASE WHEN 'CEO' = ANY(v_taken_roles) THEN 'TAKEN' ELSE 'AVAILABLE' END,
      'CTO', CASE WHEN 'CTO' = ANY(v_taken_roles) THEN 'TAKEN' ELSE 'AVAILABLE' END,
      'CFO', CASE WHEN 'CFO' = ANY(v_taken_roles) THEN 'TAKEN' ELSE 'AVAILABLE' END,
      'CMO', CASE WHEN 'CMO' = ANY(v_taken_roles) THEN 'TAKEN' ELSE 'AVAILABLE' END
    ),
    'claimedNames', v_claimed_names
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_team_role_availability(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_team_role_availability(TEXT) TO authenticated;

-- 3. Update join_team_and_claim_role() to accept display name & normalize team code
DROP FUNCTION IF EXISTS public.join_team_and_claim_role(TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.join_team_and_claim_role(
  p_team_code TEXT,
  p_team_role TEXT,
  p_display_name TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_team RECORD;
  v_code TEXT := UPPER(BTRIM(COALESCE(p_team_code, '')));
  v_role TEXT := UPPER(BTRIM(COALESCE(p_team_role, '')));
  v_clean_name TEXT := NULLIF(BTRIM(COALESCE(p_display_name, '')), '');
  v_taken_count INTEGER;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id, p.team_role, p.full_name, p.is_active
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id
  FOR UPDATE;

  IF v_profile.id IS NULL OR v_profile.is_active IS FALSE THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NOT NULL OR v_profile.team_role IS NOT NULL THEN
    RAISE EXCEPTION 'ALREADY_ONBOARDED' USING ERRCODE = 'P0001';
  END IF;

  IF v_role NOT IN ('CEO', 'CTO', 'CFO', 'CMO') THEN
    RAISE EXCEPTION 'INVALID_TEAM_ROLE' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_name IS NULL AND NULLIF(BTRIM(COALESCE(v_profile.full_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'DISPLAY_NAME_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  IF v_code = '' THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT t.id, t.name, t.domain, t.status
  INTO v_team
  FROM public.teams t
  WHERE UPPER(BTRIM(t.team_code)) = v_code
  FOR UPDATE;

  IF v_team.id IS NULL THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_team.status IN ('BANKRUPT', 'ELIMINATED') THEN
    RAISE EXCEPTION 'TEAM_NOT_ELIGIBLE' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER
  INTO v_taken_count
  FROM public.profiles p
  WHERE p.team_id = v_team.id
    AND p.team_role = v_role;

  IF v_taken_count > 0 THEN
    RAISE EXCEPTION 'ROLE_ALREADY_CLAIMED' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.profiles
  SET
    full_name = COALESCE(v_clean_name, full_name),
    team_id = v_team.id,
    team_role = v_role,
    system_role = 'PARTICIPANT'
  WHERE id = v_user_id;

  RETURN jsonb_build_object(
    'teamId', v_team.id,
    'teamName', v_team.name,
    'domain', v_team.domain,
    'teamRole', v_role,
    'displayName', COALESCE(v_clean_name, v_profile.full_name)
  );
EXCEPTION
  WHEN unique_violation THEN
    RAISE EXCEPTION 'ROLE_ALREADY_CLAIMED' USING ERRCODE = 'P0001';
END;
$$;

REVOKE ALL ON FUNCTION public.join_team_and_claim_role(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_team_and_claim_role(TEXT, TEXT, TEXT) TO authenticated;

-- 4. Server-side unpredictable team creation RPC (ADMIN only)
CREATE OR REPLACE FUNCTION public.admin_create_team(
  p_name TEXT,
  p_domain TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_clean_name TEXT := NULLIF(BTRIM(COALESCE(p_name, '')), '');
  v_clean_domain TEXT := NULLIF(BTRIM(COALESCE(p_domain, '')), '');
  v_alphabet CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes BYTEA;
  v_suffix TEXT := '';
  v_code TEXT;
  v_team_id UUID;
  v_attempt INTEGER := 0;
  i INTEGER;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id AND p.is_active = TRUE;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_name IS NULL OR char_length(v_clean_name) < 2 OR char_length(v_clean_name) > 80 THEN
    RAISE EXCEPTION 'INVALID_TEAM_NAME' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_domain IS NULL OR char_length(v_clean_domain) < 2 OR char_length(v_clean_domain) > 60 THEN
    RAISE EXCEPTION 'INVALID_TEAM_DOMAIN' USING ERRCODE = 'P0001';
  END IF;

  LOOP
    v_attempt := v_attempt + 1;
    v_bytes := extensions.gen_random_bytes(6);
    v_suffix := '';
    FOR i IN 0..5 LOOP
      v_suffix := v_suffix || substr(v_alphabet, (get_byte(v_bytes, i) % length(v_alphabet)) + 1, 1);
    END LOOP;
    v_code := 'EQT-' || v_suffix;

    BEGIN
      INSERT INTO public.teams (name, team_code, domain, status)
      VALUES (v_clean_name, v_code, v_clean_domain, 'ACTIVE_R1')
      RETURNING id INTO v_team_id;
      EXIT;
    EXCEPTION
      WHEN unique_violation THEN
        IF EXISTS (SELECT 1 FROM public.teams WHERE UPPER(BTRIM(name)) = UPPER(v_clean_name)) THEN
          RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
        END IF;
        IF v_attempt >= 10 THEN
          RAISE EXCEPTION 'TEAM_CODE_GENERATION_FAILED' USING ERRCODE = 'P0001';
        END IF;
    END;
  END LOOP;

  INSERT INTO public.team_access_audit_logs (actor_user_id, team_id, action, details)
  VALUES (
    v_user_id,
    v_team_id,
    'TEAM_CREATED',
    jsonb_build_object('team_name', v_clean_name, 'domain', v_clean_domain)
  );

  RETURN jsonb_build_object(
    'teamId', v_team_id,
    'name', v_clean_name,
    'teamCode', v_code,
    'domain', v_clean_domain,
    'status', 'ACTIVE_R1'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_create_team(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_create_team(TEXT, TEXT) TO authenticated;

-- 5. Admin Team Roster & Onboarding Inspection RPC
CREATE OR REPLACE FUNCTION public.admin_list_teams_and_rosters()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_teams JSONB;
  v_audit JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id AND p.is_active = TRUE;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'teamId', t.id,
        'name', t.name,
        'teamCode', t.team_code,
        'domain', t.domain,
        'status', t.status,
        'createdAt', t.created_at,
        'claimedCount', (
          SELECT COUNT(*)::INTEGER
          FROM public.profiles p
          WHERE p.team_id = t.id AND p.team_role IN ('CEO', 'CTO', 'CFO', 'CMO')
        ),
        'roles', jsonb_build_object(
          'CEO', (SELECT jsonb_build_object('userId', p.id, 'fullName', COALESCE(p.full_name, 'Unnamed')) FROM public.profiles p WHERE p.team_id = t.id AND p.team_role = 'CEO' LIMIT 1),
          'CTO', (SELECT jsonb_build_object('userId', p.id, 'fullName', COALESCE(p.full_name, 'Unnamed')) FROM public.profiles p WHERE p.team_id = t.id AND p.team_role = 'CTO' LIMIT 1),
          'CFO', (SELECT jsonb_build_object('userId', p.id, 'fullName', COALESCE(p.full_name, 'Unnamed')) FROM public.profiles p WHERE p.team_id = t.id AND p.team_role = 'CFO' LIMIT 1),
          'CMO', (SELECT jsonb_build_object('userId', p.id, 'fullName', COALESCE(p.full_name, 'Unnamed')) FROM public.profiles p WHERE p.team_id = t.id AND p.team_role = 'CMO' LIMIT 1)
        )
      )
      ORDER BY t.created_at ASC, t.name ASC
    ),
    '[]'::jsonb
  )
  INTO v_teams
  FROM public.teams t;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', l.id,
        'action', l.action,
        'teamId', l.team_id,
        'teamName', COALESCE(t.name, 'Unknown Team'),
        'actorLabel', COALESCE(NULLIF(BTRIM(ap.full_name), ''), 'Admin'),
        'details', l.details,
        'createdAt', l.created_at
      )
      ORDER BY l.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_audit
  FROM (
    SELECT * FROM public.team_access_audit_logs ORDER BY created_at DESC LIMIT 40
  ) l
  LEFT JOIN public.teams t ON t.id = l.team_id
  LEFT JOIN public.profiles ap ON ap.id = l.actor_user_id;

  RETURN jsonb_build_object(
    'teams', v_teams,
    'auditLogs', v_audit
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_teams_and_rosters() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_teams_and_rosters() TO authenticated;

-- 6. Controlled Participant Role Recovery RPCs (ADMIN only, preserves R1 history)
CREATE OR REPLACE FUNCTION public.admin_release_participant_role(
  p_team_id UUID,
  p_team_role TEXT,
  p_confirm_active_event BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_phase TEXT;
  v_clean_role TEXT := UPPER(BTRIM(COALESCE(p_team_role, '')));
  v_target RECORD;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id AND p.is_active = TRUE;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_role NOT IN ('CEO', 'CTO', 'CFO', 'CMO') THEN
    RAISE EXCEPTION 'INVALID_TEAM_ROLE' USING ERRCODE = 'P0001';
  END IF;

  SELECT phase INTO v_phase FROM public.event_state WHERE id = 1;
  IF v_phase NOT IN ('LOBBY', 'R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE') THEN
    RAISE EXCEPTION 'RECOVERY_NOT_ALLOWED_IN_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_phase <> 'LOBBY' AND NOT COALESCE(p_confirm_active_event, FALSE) THEN
    RAISE EXCEPTION 'ACTIVE_EVENT_CONFIRMATION_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.full_name
  INTO v_target
  FROM public.profiles p
  WHERE p.team_id = p_team_id AND p.team_role = v_clean_role
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'ROLE_NOT_CLAIMED' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.profiles
  SET team_id = NULL, team_role = NULL
  WHERE id = v_target.id;

  INSERT INTO public.team_access_audit_logs (
    actor_user_id,
    team_id,
    target_user_id,
    action,
    details
  )
  VALUES (
    v_user_id,
    p_team_id,
    v_target.id,
    'ROLE_RELEASED',
    jsonb_build_object(
      'role', v_clean_role,
      'previous_name', COALESCE(v_target.full_name, 'Unnamed'),
      'phase', v_phase
    )
  );

  RETURN jsonb_build_object(
    'teamId', p_team_id,
    'releasedRole', v_clean_role,
    'releasedUserId', v_target.id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_release_participant_role(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_release_participant_role(UUID, TEXT, BOOLEAN) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_reassign_participant_role(
  p_team_id UUID,
  p_from_role TEXT,
  p_to_role TEXT,
  p_confirm_active_event BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_phase TEXT;
  v_from TEXT := UPPER(BTRIM(COALESCE(p_from_role, '')));
  v_to TEXT := UPPER(BTRIM(COALESCE(p_to_role, '')));
  v_target RECORD;
  v_dest_count INTEGER := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id AND p.is_active = TRUE;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  IF v_from NOT IN ('CEO', 'CTO', 'CFO', 'CMO') OR v_to NOT IN ('CEO', 'CTO', 'CFO', 'CMO') OR v_from = v_to THEN
    RAISE EXCEPTION 'INVALID_TEAM_ROLE' USING ERRCODE = 'P0001';
  END IF;

  SELECT phase INTO v_phase FROM public.event_state WHERE id = 1;
  IF v_phase <> 'LOBBY' AND NOT COALESCE(p_confirm_active_event, FALSE) THEN
    RAISE EXCEPTION 'ACTIVE_EVENT_CONFIRMATION_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.full_name
  INTO v_target
  FROM public.profiles p
  WHERE p.team_id = p_team_id AND p.team_role = v_from
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'ROLE_NOT_CLAIMED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_dest_count
  FROM public.profiles p
  WHERE p.team_id = p_team_id AND p.team_role = v_to;

  IF v_dest_count > 0 THEN
    RAISE EXCEPTION 'ROLE_ALREADY_CLAIMED' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.profiles
  SET team_role = v_to
  WHERE id = v_target.id;

  INSERT INTO public.team_access_audit_logs (
    actor_user_id,
    team_id,
    target_user_id,
    action,
    details
  )
  VALUES (
    v_user_id,
    p_team_id,
    v_target.id,
    'ROLE_REASSIGNED',
    jsonb_build_object(
      'from_role', v_from,
      'to_role', v_to,
      'participant_name', COALESCE(v_target.full_name, 'Unnamed'),
      'phase', v_phase
    )
  );

  RETURN jsonb_build_object(
    'teamId', p_team_id,
    'userId', v_target.id,
    'fromRole', v_from,
    'toRole', v_to
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_reassign_participant_role(UUID, TEXT, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reassign_participant_role(UUID, TEXT, TEXT, BOOLEAN) TO authenticated;

-- 7. Extend get_pre_event_readiness() with participant onboarding coverage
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
  v_teams_fully_staffed INTEGER := 0;
  v_teams_incomplete INTEGER := 0;
  v_missing_ceo INTEGER := 0;
  v_missing_cto INTEGER := 0;
  v_missing_cfo INTEGER := 0;
  v_missing_cmo INTEGER := 0;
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

  SELECT
    COUNT(*) FILTER (WHERE ceo_cnt = 1 AND cto_cnt = 1 AND cfo_cnt = 1 AND cmo_cnt = 1)::INTEGER,
    COUNT(*) FILTER (WHERE ceo_cnt = 0 OR cto_cnt = 0 OR cfo_cnt = 0 OR cmo_cnt = 0)::INTEGER,
    COUNT(*) FILTER (WHERE ceo_cnt = 0)::INTEGER,
    COUNT(*) FILTER (WHERE cto_cnt = 0)::INTEGER,
    COUNT(*) FILTER (WHERE cfo_cnt = 0)::INTEGER,
    COUNT(*) FILTER (WHERE cmo_cnt = 0)::INTEGER
  INTO
    v_teams_fully_staffed,
    v_teams_incomplete,
    v_missing_ceo,
    v_missing_cto,
    v_missing_cfo,
    v_missing_cmo
  FROM (
    SELECT
      t.id,
      COUNT(p.id) FILTER (WHERE p.team_role = 'CEO') AS ceo_cnt,
      COUNT(p.id) FILTER (WHERE p.team_role = 'CTO') AS cto_cnt,
      COUNT(p.id) FILTER (WHERE p.team_role = 'CFO') AS cfo_cnt,
      COUNT(p.id) FILTER (WHERE p.team_role = 'CMO') AS cmo_cnt
    FROM public.teams t
    LEFT JOIN public.profiles p ON p.team_id = t.id
    GROUP BY t.id
  ) cov;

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
    AND v_teams_incomplete = 0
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
    jsonb_build_object('check', 'all_teams_fully_staffed', 'status', CASE WHEN v_team_count > 0 AND v_teams_incomplete = 0 THEN 'PASS' ELSE 'FAIL' END),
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
      'teams_total', v_team_count,
      'teams_fully_staffed', v_teams_fully_staffed,
      'teams_incomplete', v_teams_incomplete,
      'missing_ceo', v_missing_ceo,
      'missing_cto', v_missing_cto,
      'missing_cfo', v_missing_cfo,
      'missing_cmo', v_missing_cmo,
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
