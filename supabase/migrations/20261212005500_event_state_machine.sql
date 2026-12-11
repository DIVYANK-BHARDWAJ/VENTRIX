-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261212005500_event_state_machine.sql
-- Phase: EWE-006 (Global Event State Machine)
--
-- Scope:
--   - Append-only event_state_transitions audit table + Admin-only SELECT RLS
--   - Hardened SECURITY DEFINER RPCs:
--       get_event_snapshot()
--       transition_event_phase(p_target_phase)
--       set_r1_turn_state(p_turn_number, p_turn_ends_at)
--       set_pitch_state(p_startup_id, p_stage, p_ends_at)
-- =============================================================================

-- 1. Append-Only Event Transition Audit Log
CREATE TABLE public.event_state_transitions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  from_phase TEXT NOT NULL CHECK (
    from_phase IN (
      'LOBBY',
      'R1_ACTIVE',
      'R1_ELIMINATION_LOCKED',
      'R2_BUILD',
      'R2_JUDGING',
      'R3_ARENA_LIVE',
      'R3_MARKET_FROZEN',
      'RESULTS_PUBLISHED'
    )
  ),
  to_phase TEXT NOT NULL CHECK (
    to_phase IN (
      'LOBBY',
      'R1_ACTIVE',
      'R1_ELIMINATION_LOCKED',
      'R2_BUILD',
      'R2_JUDGING',
      'R3_ARENA_LIVE',
      'R3_MARKET_FROZEN',
      'RESULTS_PUBLISHED'
    )
  ),
  actor_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE RESTRICT,
  metadata JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_event_state_transitions_created_at
  ON public.event_state_transitions (created_at DESC);

ALTER TABLE public.event_state_transitions ENABLE ROW LEVEL SECURITY;

REVOKE INSERT, UPDATE, DELETE ON public.event_state_transitions FROM anon, authenticated;

CREATE POLICY event_state_transitions_select_admin
  ON public.event_state_transitions
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

-- 2. Safe Event Snapshot RPC (Server-Time Authoritative)
CREATE OR REPLACE FUNCTION public.get_event_snapshot()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_state public.event_state%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'r1_current_turn', v_state.r1_current_turn,
    'turn_ends_at', v_state.turn_ends_at,
    'active_pitch_startup_id', v_state.active_pitch_startup_id,
    'pitch_stage', v_state.pitch_stage,
    'pitch_ends_at', v_state.pitch_ends_at,
    'wallets_frozen', v_state.wallets_frozen,
    'r1_advance_limit', v_state.r1_advance_limit,
    'r2_advance_limit', v_state.r2_advance_limit,
    'server_now', NOW(),
    'updated_at', v_state.updated_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_event_snapshot() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_event_snapshot() TO authenticated;

-- 3. Admin-Only Atomic Phase Transition RPC
CREATE OR REPLACE FUNCTION public.transition_event_phase(p_target_phase TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_target TEXT := UPPER(BTRIM(COALESCE(p_target_phase, '')));
  v_state public.event_state%ROWTYPE;
  v_updated public.event_state%ROWTYPE;
  v_expected_next TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  IF v_target NOT IN (
    'LOBBY',
    'R1_ACTIVE',
    'R1_ELIMINATION_LOCKED',
    'R2_BUILD',
    'R2_JUDGING',
    'R3_ARENA_LIVE',
    'R3_MARKET_FROZEN',
    'RESULTS_PUBLISHED'
  ) THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  v_expected_next := CASE v_state.phase
    WHEN 'LOBBY' THEN 'R1_ACTIVE'
    WHEN 'R1_ACTIVE' THEN 'R1_ELIMINATION_LOCKED'
    WHEN 'R1_ELIMINATION_LOCKED' THEN 'R2_BUILD'
    WHEN 'R2_BUILD' THEN 'R2_JUDGING'
    WHEN 'R2_JUDGING' THEN 'R3_ARENA_LIVE'
    WHEN 'R3_ARENA_LIVE' THEN 'R3_MARKET_FROZEN'
    WHEN 'R3_MARKET_FROZEN' THEN 'RESULTS_PUBLISHED'
    ELSE NULL
  END;

  IF v_expected_next IS NULL OR v_target <> v_expected_next THEN
    RAISE EXCEPTION 'INVALID_TRANSITION' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.event_state
  SET
    phase = v_target,
    r1_current_turn = CASE
      WHEN v_target = 'R1_ACTIVE' THEN 0
      ELSE r1_current_turn
    END,
    turn_ends_at = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R1_ELIMINATION_LOCKED', 'R2_BUILD', 'R2_JUDGING', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN NULL
      ELSE turn_ends_at
    END,
    active_pitch_startup_id = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE', 'RESULTS_PUBLISHED') THEN NULL
      ELSE active_pitch_startup_id
    END,
    pitch_stage = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN 'IDLE'
      ELSE pitch_stage
    END,
    pitch_ends_at = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN NULL
      ELSE pitch_ends_at
    END,
    wallets_frozen = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R3_ARENA_LIVE') THEN FALSE
      WHEN v_target IN ('R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN TRUE
      ELSE wallets_frozen
    END
  WHERE id = 1
  RETURNING * INTO v_updated;

  INSERT INTO public.event_state_transitions (
    from_phase,
    to_phase,
    actor_user_id
  )
  VALUES (
    v_state.phase,
    v_target,
    v_user_id
  );

  RETURN jsonb_build_object(
    'phase', v_updated.phase,
    'r1_current_turn', v_updated.r1_current_turn,
    'turn_ends_at', v_updated.turn_ends_at,
    'active_pitch_startup_id', v_updated.active_pitch_startup_id,
    'pitch_stage', v_updated.pitch_stage,
    'pitch_ends_at', v_updated.pitch_ends_at,
    'wallets_frozen', v_updated.wallets_frozen,
    'r1_advance_limit', v_updated.r1_advance_limit,
    'r2_advance_limit', v_updated.r2_advance_limit,
    'server_now', NOW(),
    'updated_at', v_updated.updated_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.transition_event_phase(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.transition_event_phase(TEXT) TO authenticated;

-- 4. Admin-Only Round 1 Turn State Foundation RPC
CREATE OR REPLACE FUNCTION public.set_r1_turn_state(
  p_turn_number INTEGER,
  p_turn_ends_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_updated public.event_state%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.phase <> 'R1_ACTIVE' THEN
    RAISE EXCEPTION 'INVALID_TRANSITION' USING ERRCODE = 'P0001';
  END IF;

  IF p_turn_number IS NULL
     OR p_turn_number < 1
     OR p_turn_number > 8
     OR p_turn_number < v_state.r1_current_turn THEN
    RAISE EXCEPTION 'INVALID_TURN' USING ERRCODE = 'P0001';
  END IF;

  IF p_turn_ends_at IS NULL OR p_turn_ends_at <= NOW() THEN
    RAISE EXCEPTION 'INVALID_DEADLINE' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.event_state
  SET
    r1_current_turn = p_turn_number,
    turn_ends_at = p_turn_ends_at
  WHERE id = 1
  RETURNING * INTO v_updated;

  RETURN jsonb_build_object(
    'phase', v_updated.phase,
    'r1_current_turn', v_updated.r1_current_turn,
    'turn_ends_at', v_updated.turn_ends_at,
    'active_pitch_startup_id', v_updated.active_pitch_startup_id,
    'pitch_stage', v_updated.pitch_stage,
    'pitch_ends_at', v_updated.pitch_ends_at,
    'wallets_frozen', v_updated.wallets_frozen,
    'r1_advance_limit', v_updated.r1_advance_limit,
    'r2_advance_limit', v_updated.r2_advance_limit,
    'server_now', NOW(),
    'updated_at', v_updated.updated_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_r1_turn_state(INTEGER, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_r1_turn_state(INTEGER, TIMESTAMPTZ) TO authenticated;

-- 5. Admin-Only Round 3 Pitch State Foundation RPC
CREATE OR REPLACE FUNCTION public.set_pitch_state(
  p_startup_id UUID,
  p_stage TEXT,
  p_ends_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_stage TEXT := UPPER(BTRIM(COALESCE(p_stage, '')));
  v_state public.event_state%ROWTYPE;
  v_updated public.event_state%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_TRANSITION' USING ERRCODE = 'P0001';
  END IF;

  IF v_stage NOT IN ('PITCH', 'QA', 'NEGOTIATE', 'IDLE') THEN
    RAISE EXCEPTION 'INVALID_PITCH_STAGE' USING ERRCODE = 'P0001';
  END IF;

  IF v_stage = 'IDLE' THEN
    UPDATE public.event_state
    SET
      active_pitch_startup_id = NULL,
      pitch_stage = 'IDLE',
      pitch_ends_at = NULL
    WHERE id = 1
    RETURNING * INTO v_updated;
  ELSE
    IF p_startup_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.startups s WHERE s.id = p_startup_id
    ) THEN
      RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
    END IF;

    IF p_ends_at IS NULL OR p_ends_at <= NOW() THEN
      RAISE EXCEPTION 'INVALID_DEADLINE' USING ERRCODE = 'P0001';
    END IF;

    BEGIN
      UPDATE public.event_state
      SET
        active_pitch_startup_id = p_startup_id,
        pitch_stage = v_stage,
        pitch_ends_at = p_ends_at
      WHERE id = 1
      RETURNING * INTO v_updated;
    EXCEPTION
      WHEN foreign_key_violation THEN
        RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
    END;
  END IF;

  RETURN jsonb_build_object(
    'phase', v_updated.phase,
    'r1_current_turn', v_updated.r1_current_turn,
    'turn_ends_at', v_updated.turn_ends_at,
    'active_pitch_startup_id', v_updated.active_pitch_startup_id,
    'pitch_stage', v_updated.pitch_stage,
    'pitch_ends_at', v_updated.pitch_ends_at,
    'wallets_frozen', v_updated.wallets_frozen,
    'r1_advance_limit', v_updated.r1_advance_limit,
    'r2_advance_limit', v_updated.r2_advance_limit,
    'server_now', NOW(),
    'updated_at', v_updated.updated_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_pitch_state(UUID, TEXT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_pitch_state(UUID, TEXT, TIMESTAMPTZ) TO authenticated;
