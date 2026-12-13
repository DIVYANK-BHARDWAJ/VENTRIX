-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261213090000_participant_self_service_team_creation.sql
-- Phase: EWE-020R3 (Participant Self-Service Team Creation)
--
-- Scope:
--   - Allow TEAM_CREATED_BY_PARTICIPANT in public.team_access_audit_logs
--   - Add hardened SECURITY DEFINER RPC: create_team_and_claim_ceo(p_team_name, p_display_name)
--   - Enforce LOBBY-only creation, single-team-per-participant lock, server-side
--     pgcrypto EQT-XXXXXX code generation with collision retry, and atomic CEO claim
-- =============================================================================

-- 1. Extend team_access_audit_logs action constraint
ALTER TABLE public.team_access_audit_logs
  DROP CONSTRAINT IF EXISTS team_access_audit_logs_action_check;

ALTER TABLE public.team_access_audit_logs
  ADD CONSTRAINT team_access_audit_logs_action_check CHECK (
    action IN (
      'TEAM_CREATED',
      'TEAM_CREATED_BY_PARTICIPANT',
      'ROLE_RELEASED',
      'ROLE_REASSIGNED'
    )
  );

-- 2. Participant self-service team creation + atomic CEO assignment
CREATE OR REPLACE FUNCTION public.create_team_and_claim_ceo(
  p_team_name TEXT,
  p_display_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_phase TEXT;
  v_clean_team_name TEXT := NULLIF(BTRIM(regexp_replace(COALESCE(p_team_name, ''), '[[:cntrl:]]', '', 'g')), '');
  v_clean_display_name TEXT := NULLIF(BTRIM(regexp_replace(COALESCE(p_display_name, ''), '[[:cntrl:]]', '', 'g')), '');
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

  -- Lock caller profile row first to serialize concurrent / double-click creates
  SELECT p.id, p.system_role, p.team_id, p.team_role, p.is_active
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

  SELECT phase INTO v_phase FROM public.event_state WHERE id = 1;
  IF v_phase IS DISTINCT FROM 'LOBBY' THEN
    RAISE EXCEPTION 'TEAM_CREATION_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_team_name IS NULL OR char_length(v_clean_team_name) < 2 OR char_length(v_clean_team_name) > 80 THEN
    RAISE EXCEPTION 'INVALID_TEAM_NAME' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_display_name IS NULL OR char_length(v_clean_display_name) < 2 OR char_length(v_clean_display_name) > 100 THEN
    RAISE EXCEPTION 'DISPLAY_NAME_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.teams t
    WHERE UPPER(BTRIM(t.name)) = UPPER(v_clean_team_name)
  ) THEN
    RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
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
      VALUES (v_clean_team_name, v_code, 'FinTech', 'ACTIVE_R1')
      RETURNING id INTO v_team_id;
      EXIT;
    EXCEPTION
      WHEN unique_violation THEN
        IF EXISTS (
          SELECT 1 FROM public.teams t
          WHERE UPPER(BTRIM(t.name)) = UPPER(v_clean_team_name)
        ) THEN
          RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
        END IF;
        IF v_attempt >= 10 THEN
          RAISE EXCEPTION 'TEAM_CODE_GENERATION_FAILED' USING ERRCODE = 'P0001';
        END IF;
    END;
  END LOOP;

  UPDATE public.profiles
  SET
    full_name = v_clean_display_name,
    team_id = v_team_id,
    team_role = 'CEO',
    system_role = 'PARTICIPANT'
  WHERE id = v_user_id;

  INSERT INTO public.team_access_audit_logs (
    actor_user_id,
    team_id,
    target_user_id,
    action,
    details
  )
  VALUES (
    v_user_id,
    v_team_id,
    v_user_id,
    'TEAM_CREATED_BY_PARTICIPANT',
    jsonb_build_object('team_name', v_clean_team_name)
  );

  RETURN jsonb_build_object(
    'teamId', v_team_id,
    'teamName', v_clean_team_name,
    'teamCode', v_code,
    'domain', 'FinTech',
    'teamRole', 'CEO',
    'displayName', v_clean_display_name
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_team_and_claim_ceo(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_team_and_claim_ceo(TEXT, TEXT) TO authenticated;
