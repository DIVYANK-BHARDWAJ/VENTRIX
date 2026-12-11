-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261212004000_team_onboarding_rpcs.sql
-- Phase: EWE-005 (Application Shell & Team Onboarding)
--
-- Scope:
--   - Hardened SECURITY DEFINER RPC: get_team_role_availability(p_team_code)
--   - Hardened SECURITY DEFINER RPC: join_team_and_claim_role(p_team_code, p_team_role)
--   - Strict execute grants (authenticated only; revoked from PUBLIC/anon)
-- =============================================================================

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
  v_team RECORD;
  v_taken_roles TEXT[];
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_system_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_system_role IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  IF v_system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  SELECT t.id, t.name, t.domain
  INTO v_team
  FROM public.teams t
  WHERE t.team_code = BTRIM(COALESCE(p_team_code, ''));

  IF v_team.id IS NULL THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT COALESCE(ARRAY_AGG(p.team_role), ARRAY[]::TEXT[])
  INTO v_taken_roles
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
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_team_role_availability(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_team_role_availability(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.join_team_and_claim_role(
  p_team_code TEXT,
  p_team_role TEXT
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
  v_role TEXT := UPPER(BTRIM(COALESCE(p_team_role, '')));
  v_taken_count INTEGER;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  -- Lock caller profile row first to prevent concurrent double-onboarding by same user
  SELECT p.id, p.system_role, p.team_id, p.team_role
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id
  FOR UPDATE;

  IF v_profile.id IS NULL THEN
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

  -- Lock target team row to serialize concurrent role claims within the team
  SELECT t.id, t.name, t.domain
  INTO v_team
  FROM public.teams t
  WHERE t.team_code = BTRIM(COALESCE(p_team_code, ''))
  FOR UPDATE;

  IF v_team.id IS NULL THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)
  INTO v_taken_count
  FROM public.profiles p
  WHERE p.team_id = v_team.id
    AND p.team_role IS NOT NULL;

  IF v_taken_count >= 4 THEN
    RAISE EXCEPTION 'TEAM_FULL' USING ERRCODE = 'P0001';
  END IF;

  BEGIN
    UPDATE public.profiles
    SET
      team_id = v_team.id,
      team_role = v_role
    WHERE id = v_user_id;
  EXCEPTION
    WHEN unique_violation THEN
      RAISE EXCEPTION 'ROLE_ALREADY_CLAIMED' USING ERRCODE = 'P0001';
  END;

  RETURN jsonb_build_object(
    'team_id', v_team.id,
    'team_name', v_team.name,
    'domain', v_team.domain,
    'team_role', v_role
  );
END;
$$;

REVOKE ALL ON FUNCTION public.join_team_and_claim_role(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_team_and_claim_role(TEXT, TEXT) TO authenticated;
