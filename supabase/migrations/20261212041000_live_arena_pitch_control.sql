-- EWE-012: Live Investment Arena
-- Adds server-authoritative pitch timing/sequence columns on event_state,
-- get_arena_snapshot() for reconnect-safe state recovery, and
-- admin_control_arena_pitch() for deterministic pitch stage progression.

-- 1. Pitch timing & sequence tracking on event_state
ALTER TABLE public.event_state
ADD COLUMN IF NOT EXISTS pitch_started_at TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS pitch_sequence_position INTEGER NOT NULL DEFAULT 0 CHECK (pitch_sequence_position >= 0),
ADD COLUMN IF NOT EXISTS completed_pitch_startup_ids UUID[] NOT NULL DEFAULT '{}'::UUID[];

-- Reset Arena pitch fields cleanly when entering R3_ARENA_LIVE
CREATE OR REPLACE FUNCTION public.get_arena_snapshot()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_state public.event_state%ROWTYPE;
  v_total_finalists INTEGER := 0;
  v_current_startup JSONB := NULL;
  v_queue JSONB := '[]'::JSONB;
  v_s public.startups%ROWTYPE;
  v_t public.teams%ROWTYPE;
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

  SELECT
    COUNT(*)::INTEGER,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'startup_id', s.id,
          'team_id', t.id,
          'team_name', t.name,
          'name', s.name,
          'remaining_equity_pct', s.remaining_equity_pct,
          'is_completed', s.id = ANY(v_state.completed_pitch_startup_ids),
          'r2_rank', r.rank
        )
        ORDER BY r.rank ASC NULLS LAST, t.name ASC, t.id ASC
      ),
      '[]'::JSONB
    )
  INTO v_total_finalists, v_queue
  FROM public.teams t
  INNER JOIN public.startups s ON s.team_id = t.id
  LEFT JOIN public.r2_results r ON r.team_id = t.id
  WHERE t.status = 'QUALIFIED_R3';

  IF v_state.active_pitch_startup_id IS NOT NULL THEN
    SELECT * INTO v_s FROM public.startups s WHERE s.id = v_state.active_pitch_startup_id;
    IF FOUND THEN
      SELECT * INTO v_t FROM public.teams t WHERE t.id = v_s.team_id;
      v_current_startup := jsonb_build_object(
        'startup_id', v_s.id,
        'team_id', v_t.id,
        'team_name', v_t.name,
        'domain', v_t.domain,
        'name', v_s.name,
        'tagline', v_s.tagline,
        'description', COALESCE(v_s.concept_json->>'description', ''),
        'demo_url', v_s.demo_url,
        'deck_url', v_s.deck_url,
        'pre_money_val', v_s.pre_money_val,
        'max_equity_pct', v_s.max_equity_pct,
        'post_money_val', v_s.post_money_val,
        'target_investment', ROUND(v_s.post_money_val - v_s.pre_money_val, 2),
        'remaining_equity_pct', v_s.remaining_equity_pct,
        'min_investment_ec', v_s.min_investment_ec
      );
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'wallets_frozen', v_state.wallets_frozen,
    'pitch_stage', v_state.pitch_stage,
    'active_pitch_startup_id', v_state.active_pitch_startup_id,
    'pitch_started_at', v_state.pitch_started_at,
    'pitch_ends_at', v_state.pitch_ends_at,
    'pitch_sequence_position', v_state.pitch_sequence_position,
    'completed_pitch_startup_ids', to_jsonb(v_state.completed_pitch_startup_ids),
    'total_finalists', v_total_finalists,
    'current_startup', v_current_startup,
    'finalist_queue', v_queue,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_arena_snapshot() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_arena_snapshot() TO authenticated;

-- 2. Admin-Only Server-Authoritative Pitch Controller
CREATE OR REPLACE FUNCTION public.admin_control_arena_pitch(
  p_action TEXT,
  p_startup_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_action TEXT := UPPER(BTRIM(COALESCE(p_action, '')));
  v_state public.event_state%ROWTYPE;
  v_target_startup_id UUID;
  v_now TIMESTAMPTZ := NOW();
  v_completed UUID[];
  v_pos INTEGER;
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

  IF v_action NOT IN ('START_PITCH', 'ADVANCE_STAGE', 'NEXT_PITCH') THEN
    RAISE EXCEPTION 'INVALID_PITCH_ACTION' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  v_completed := COALESCE(v_state.completed_pitch_startup_ids, '{}'::UUID[]);
  v_pos := v_state.pitch_sequence_position;

  IF v_action = 'START_PITCH' THEN
    IF p_startup_id IS NOT NULL THEN
      SELECT s.id
      INTO v_target_startup_id
      FROM public.startups s
      INNER JOIN public.teams t ON t.id = s.team_id
      WHERE s.id = p_startup_id AND t.status = 'QUALIFIED_R3';

      IF NOT FOUND THEN
        RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
      END IF;
    ELSE
      SELECT s.id
      INTO v_target_startup_id
      FROM public.teams t
      INNER JOIN public.startups s ON s.team_id = t.id
      LEFT JOIN public.r2_results r ON r.team_id = t.id
      WHERE t.status = 'QUALIFIED_R3'
        AND NOT (s.id = ANY(v_completed))
      ORDER BY r.rank ASC NULLS LAST, t.name ASC, t.id ASC
      LIMIT 1;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'NO_PENDING_PITCHES' USING ERRCODE = 'P0001';
      END IF;
    END IF;

    UPDATE public.event_state
    SET
      active_pitch_startup_id = v_target_startup_id,
      pitch_stage = 'PITCH',
      pitch_started_at = v_now,
      pitch_ends_at = v_now + INTERVAL '4 minutes',
      pitch_sequence_position = CASE
        WHEN active_pitch_startup_id IS DISTINCT FROM v_target_startup_id THEN v_pos + 1
        ELSE GREATEST(1, v_pos)
      END
    WHERE id = 1;

  ELSIF v_action = 'ADVANCE_STAGE' THEN
    IF v_state.active_pitch_startup_id IS NULL OR v_state.pitch_stage = 'IDLE' THEN
      RAISE EXCEPTION 'NO_ACTIVE_PITCH' USING ERRCODE = 'P0001';
    END IF;

    IF v_state.pitch_stage = 'PITCH' THEN
      UPDATE public.event_state
      SET
        pitch_stage = 'QA',
        pitch_started_at = v_now,
        pitch_ends_at = v_now + INTERVAL '2 minutes'
      WHERE id = 1;
    ELSIF v_state.pitch_stage = 'QA' THEN
      UPDATE public.event_state
      SET
        pitch_stage = 'NEGOTIATE',
        pitch_started_at = v_now,
        pitch_ends_at = v_now + INTERVAL '1 minute'
      WHERE id = 1;
    ELSIF v_state.pitch_stage = 'NEGOTIATE' THEN
      IF NOT (v_state.active_pitch_startup_id = ANY(v_completed)) THEN
        v_completed := array_append(v_completed, v_state.active_pitch_startup_id);
      END IF;
      UPDATE public.event_state
      SET
        active_pitch_startup_id = NULL,
        pitch_stage = 'IDLE',
        pitch_started_at = NULL,
        pitch_ends_at = NULL,
        completed_pitch_startup_ids = v_completed
      WHERE id = 1;
    END IF;

  ELSIF v_action = 'NEXT_PITCH' THEN
    IF v_state.active_pitch_startup_id IS NOT NULL
       AND NOT (v_state.active_pitch_startup_id = ANY(v_completed)) THEN
      v_completed := array_append(v_completed, v_state.active_pitch_startup_id);
    END IF;

    SELECT s.id
    INTO v_target_startup_id
    FROM public.teams t
    INNER JOIN public.startups s ON s.team_id = t.id
    LEFT JOIN public.r2_results r ON r.team_id = t.id
    WHERE t.status = 'QUALIFIED_R3'
      AND NOT (s.id = ANY(v_completed))
    ORDER BY r.rank ASC NULLS LAST, t.name ASC, t.id ASC
    LIMIT 1;

    IF v_target_startup_id IS NOT NULL THEN
      UPDATE public.event_state
      SET
        active_pitch_startup_id = v_target_startup_id,
        pitch_stage = 'PITCH',
        pitch_started_at = v_now,
        pitch_ends_at = v_now + INTERVAL '4 minutes',
        pitch_sequence_position = v_pos + 1,
        completed_pitch_startup_ids = v_completed
      WHERE id = 1;
    ELSE
      UPDATE public.event_state
      SET
        active_pitch_startup_id = NULL,
        pitch_stage = 'IDLE',
        pitch_started_at = NULL,
        pitch_ends_at = NULL,
        completed_pitch_startup_ids = v_completed
      WHERE id = 1;
    END IF;
  END IF;

  RETURN public.get_arena_snapshot();
END;
$$;

REVOKE ALL ON FUNCTION public.admin_control_arena_pitch(TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_control_arena_pitch(TEXT, UUID) TO authenticated;
