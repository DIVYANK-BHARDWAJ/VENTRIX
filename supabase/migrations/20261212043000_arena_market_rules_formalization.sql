-- EWE-012R1: Live Arena Market Rules Formalization (OQ-025, OQ-026, OQ-027, OQ-028)
-- - Persisted deterministic Round 3 pitch sequence (r3_pitch_sequence)
-- - NEGOTIATE-only & current-startup-only gating on place/accept/withdraw/reject
-- - Atomic slot-end expiry & EC refund on NEGOTIATE -> IDLE or NEXT_PITCH

-- 1. Persisted Deterministic Round 3 Pitch Sequence Table
CREATE TABLE public.r3_pitch_sequence (
  startup_id UUID PRIMARY KEY REFERENCES public.startups (id) ON DELETE RESTRICT,
  team_id UUID UNIQUE NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  sequence_position INTEGER UNIQUE NOT NULL CHECK (sequence_position >= 1),
  seed_reference TEXT NOT NULL,
  generated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.r3_pitch_sequence ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.r3_pitch_sequence FROM anon, authenticated;

CREATE POLICY r3_pitch_sequence_select_authenticated
  ON public.r3_pitch_sequence
  FOR SELECT
  TO authenticated
  USING (TRUE);

-- 2. Deterministic Admin-Only Pitch Sequence Initializer
CREATE OR REPLACE FUNCTION public.initialize_r3_pitch_sequence()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_fin public.r2_finalizations%ROWTYPE;
  v_seed TEXT;
  v_count INTEGER := 0;
  v_seq JSONB := '[]'::JSONB;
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

  IF NOT FOUND OR v_state.phase NOT IN ('R2_JUDGING', 'R3_ARENA_LIVE') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  -- Idempotent: if already initialized, return existing immutable sequence
  IF EXISTS (SELECT 1 FROM public.r3_pitch_sequence) THEN
    SELECT
      COUNT(*)::INTEGER,
      COALESCE(
        jsonb_agg(
          jsonb_build_object(
            'startup_id', seq.startup_id,
            'team_id', seq.team_id,
            'sequence_position', seq.sequence_position,
            'seed_reference', seq.seed_reference
          )
          ORDER BY seq.sequence_position ASC
        ),
        '[]'::JSONB
      )
    INTO v_count, v_seq
    FROM public.r3_pitch_sequence seq;

    RETURN jsonb_build_object(
      'already_initialized', TRUE,
      'finalist_count', v_count,
      'sequence', v_seq
    );
  END IF;

  SELECT * INTO v_fin FROM public.r2_finalizations LIMIT 1;
  IF FOUND THEN
    v_seed := v_fin.id::TEXT || ':' || EXTRACT(EPOCH FROM v_fin.finalized_at)::TEXT;
  ELSE
    v_seed := 'EVENT_STATE:1';
  END IF;

  WITH shuffled AS (
    SELECT
      s.id AS startup_id,
      t.id AS team_id,
      ROW_NUMBER() OVER (
        ORDER BY md5(v_seed || ':' || s.id::TEXT) ASC, s.id ASC
      )::INTEGER AS sequence_position
    FROM public.teams t
    INNER JOIN public.startups s ON s.team_id = t.id
    WHERE t.status = 'QUALIFIED_R3'
  ),
  inserted AS (
    INSERT INTO public.r3_pitch_sequence (
      startup_id,
      team_id,
      sequence_position,
      seed_reference
    )
    SELECT
      sh.startup_id,
      sh.team_id,
      sh.sequence_position,
      v_seed
    FROM shuffled sh
    RETURNING startup_id, team_id, sequence_position, seed_reference
  )
  SELECT
    COUNT(*)::INTEGER,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'startup_id', i.startup_id,
          'team_id', i.team_id,
          'sequence_position', i.sequence_position,
          'seed_reference', i.seed_reference
        )
        ORDER BY i.sequence_position ASC
      ),
      '[]'::JSONB
    )
  INTO v_count, v_seq
  FROM inserted i;

  RETURN jsonb_build_object(
    'already_initialized', FALSE,
    'finalist_count', v_count,
    'sequence', v_seq
  );
END;
$$;

REVOKE ALL ON FUNCTION public.initialize_r3_pitch_sequence() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.initialize_r3_pitch_sequence() TO authenticated;

-- 3. Internal Atomic Slot Closure Helper (expires & refunds PENDING offers for completed startup)
CREATE OR REPLACE FUNCTION public._close_active_pitch_slot(
  p_startup_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_expired_count INTEGER := 0;
  v_refunded_ec NUMERIC(14, 2) := 0.00;
BEGIN
  IF p_startup_id IS NULL THEN
    RETURN jsonb_build_object('expired_count', 0, 'refunded_ec', 0.00);
  END IF;

  -- Lock PENDING offers for this startup and affected investor teams deterministically
  PERFORM 1
  FROM public.offers o
  WHERE o.target_startup_id = p_startup_id
    AND o.status = 'PENDING'
  ORDER BY o.investor_team_id ASC, o.id ASC
  FOR UPDATE;

  PERFORM 1
  FROM public.teams t
  WHERE t.id IN (
    SELECT DISTINCT o.investor_team_id
    FROM public.offers o
    WHERE o.target_startup_id = p_startup_id
      AND o.status = 'PENDING'
  )
  ORDER BY t.id ASC
  FOR UPDATE;

  WITH expired_offers AS (
    UPDATE public.offers
    SET status = 'EXPIRED'
    WHERE target_startup_id = p_startup_id
      AND status = 'PENDING'
    RETURNING investor_team_id, amount_ec
  ),
  refunds_by_team AS (
    SELECT
      eo.investor_team_id,
      COUNT(*)::INTEGER AS cnt,
      SUM(eo.amount_ec)::NUMERIC(14, 2) AS total_refund
    FROM expired_offers eo
    GROUP BY eo.investor_team_id
  ),
  applied_refunds AS (
    UPDATE public.teams t
    SET
      available_ec = t.available_ec + r.total_refund,
      reserved_ec = t.reserved_ec - r.total_refund
    FROM refunds_by_team r
    WHERE t.id = r.investor_team_id
    RETURNING r.cnt, r.total_refund
  )
  SELECT
    COALESCE(SUM(ar.cnt), 0)::INTEGER,
    COALESCE(SUM(ar.total_refund), 0.00)::NUMERIC(14, 2)
  INTO v_expired_count, v_refunded_ec
  FROM applied_refunds ar;

  RETURN jsonb_build_object(
    'expired_count', v_expired_count,
    'refunded_ec', v_refunded_ec
  );
END;
$$;

REVOKE ALL ON FUNCTION public._close_active_pitch_slot(UUID) FROM PUBLIC, anon, authenticated;

-- 4. Update get_arena_snapshot() to reflect persisted r3_pitch_sequence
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
          'r2_rank', r.rank,
          'sequence_position', seq.sequence_position
        )
        ORDER BY seq.sequence_position ASC NULLS LAST, r.rank ASC NULLS LAST, t.name ASC, t.id ASC
      ),
      '[]'::JSONB
    )
  INTO v_total_finalists, v_queue
  FROM public.teams t
  INNER JOIN public.startups s ON s.team_id = t.id
  LEFT JOIN public.r3_pitch_sequence seq ON seq.startup_id = s.id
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

-- 5. Update admin_control_arena_pitch() to strictly follow r3_pitch_sequence & close slots atomically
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
  v_target_pos INTEGER;
  v_now TIMESTAMPTZ := NOW();
  v_completed UUID[];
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

  IF p_startup_id IS NOT NULL THEN
    RAISE EXCEPTION 'PITCH_ORDER_IMMUTABLE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  -- Ensure immutable deterministic sequence exists
  IF NOT EXISTS (SELECT 1 FROM public.r3_pitch_sequence) THEN
    PERFORM public.initialize_r3_pitch_sequence();
  END IF;

  v_completed := COALESCE(v_state.completed_pitch_startup_ids, '{}'::UUID[]);

  IF v_action = 'START_PITCH' THEN
    -- Double-click guard: if already pitching, return current snapshot without skipping
    IF v_state.pitch_stage <> 'IDLE' AND v_state.active_pitch_startup_id IS NOT NULL THEN
      RETURN public.get_arena_snapshot();
    END IF;

    SELECT seq.startup_id, seq.sequence_position
    INTO v_target_startup_id, v_target_pos
    FROM public.r3_pitch_sequence seq
    WHERE NOT (seq.startup_id = ANY(v_completed))
    ORDER BY seq.sequence_position ASC
    LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'NO_PENDING_PITCHES' USING ERRCODE = 'P0001';
    END IF;

    UPDATE public.event_state
    SET
      active_pitch_startup_id = v_target_startup_id,
      pitch_stage = 'PITCH',
      pitch_started_at = v_now,
      pitch_ends_at = v_now + INTERVAL '4 minutes',
      pitch_sequence_position = v_target_pos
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
      -- Atomic slot closure: expire & refund PENDING offers for active startup
      PERFORM public._close_active_pitch_slot(v_state.active_pitch_startup_id);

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
    IF v_state.active_pitch_startup_id IS NOT NULL THEN
      PERFORM public._close_active_pitch_slot(v_state.active_pitch_startup_id);
      IF NOT (v_state.active_pitch_startup_id = ANY(v_completed)) THEN
        v_completed := array_append(v_completed, v_state.active_pitch_startup_id);
      END IF;
    END IF;

    SELECT seq.startup_id, seq.sequence_position
    INTO v_target_startup_id, v_target_pos
    FROM public.r3_pitch_sequence seq
    WHERE NOT (seq.startup_id = ANY(v_completed))
    ORDER BY seq.sequence_position ASC
    LIMIT 1;

    IF v_target_startup_id IS NOT NULL THEN
      UPDATE public.event_state
      SET
        active_pitch_startup_id = v_target_startup_id,
        pitch_stage = 'PITCH',
        pitch_started_at = v_now,
        pitch_ends_at = v_now + INTERVAL '4 minutes',
        pitch_sequence_position = v_target_pos,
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

-- 6. Stage-Gate & Current-Startup-Gate place_investment_offer()
CREATE OR REPLACE FUNCTION public.place_investment_offer(
  p_target_startup_id UUID,
  p_amount_ec NUMERIC,
  p_requested_equity_pct NUMERIC,
  p_rationale_text TEXT,
  p_idempotency_key UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_investor public.teams%ROWTYPE;
  v_startup public.startups%ROWTYPE;
  v_target_team public.teams%ROWTYPE;
  v_amount NUMERIC(12, 2);
  v_equity NUMERIC(5, 2);
  v_rationale TEXT := BTRIM(COALESCE(p_rationale_text, ''));
  v_offer public.offers%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  -- Serialize with admin_control_arena_pitch() and freeze_and_reconcile_market()
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.pitch_stage <> 'NEGOTIATE' OR v_state.active_pitch_startup_id IS NULL THEN
    RAISE EXCEPTION 'INVESTMENT_WINDOW_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  IF p_target_startup_id IS NULL THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF p_target_startup_id <> v_state.active_pitch_startup_id THEN
    RAISE EXCEPTION 'STARTUP_NOT_CURRENTLY_TRADING' USING ERRCODE = 'P0001';
  END IF;

  -- Lock investor team FOR UPDATE
  SELECT *
  INTO v_investor
  FROM public.teams t
  WHERE t.id = v_profile.team_id
  FOR UPDATE;

  IF NOT FOUND OR v_investor.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  IF p_idempotency_key IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.offers o
    WHERE o.investor_team_id = v_investor.id
      AND o.idempotency_key = p_idempotency_key
  ) THEN
    RAISE EXCEPTION 'DUPLICATE_REQUEST' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_startup
  FROM public.startups s
  WHERE s.id = p_target_startup_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_startup.team_id = v_investor.id THEN
    RAISE EXCEPTION 'SELF_INVESTMENT' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_target_team
  FROM public.teams t
  WHERE t.id = v_startup.team_id;

  IF NOT FOUND OR v_target_team.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF p_amount_ec IS NULL OR p_amount_ec <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = 'P0001';
  END IF;

  v_amount := ROUND(p_amount_ec, 2);

  IF v_amount < v_startup.min_investment_ec THEN
    RAISE EXCEPTION 'BELOW_MINIMUM_INVESTMENT' USING ERRCODE = 'P0001';
  END IF;

  IF v_investor.available_ec < v_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_AVAILABLE_EC' USING ERRCODE = 'P0001';
  END IF;

  IF p_requested_equity_pct IS NULL OR p_requested_equity_pct <= 0 OR p_requested_equity_pct > 49 THEN
    RAISE EXCEPTION 'INVALID_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  v_equity := ROUND(p_requested_equity_pct, 2);
  IF v_equity <= 0 THEN
    RAISE EXCEPTION 'INVALID_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  IF v_equity > v_startup.remaining_equity_pct THEN
    RAISE EXCEPTION 'INSUFFICIENT_REMAINING_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  IF char_length(v_rationale) < 15 THEN
    RAISE EXCEPTION 'TRADING_ERROR' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.teams
  SET
    available_ec = available_ec - v_amount,
    reserved_ec = reserved_ec + v_amount
  WHERE id = v_investor.id
  RETURNING * INTO v_investor;

  INSERT INTO public.offers (
    investor_team_id,
    target_startup_id,
    target_team_id,
    amount_ec,
    requested_equity_pct,
    rationale_text,
    status,
    idempotency_key
  )
  VALUES (
    v_investor.id,
    v_startup.id,
    v_target_team.id,
    v_amount,
    v_equity,
    v_rationale,
    'PENDING',
    p_idempotency_key
  )
  RETURNING * INTO v_offer;

  RETURN jsonb_build_object(
    'id', v_offer.id,
    'investor_team_id', v_offer.investor_team_id,
    'target_startup_id', v_offer.target_startup_id,
    'target_team_id', v_offer.target_team_id,
    'amount_ec', v_offer.amount_ec,
    'requested_equity_pct', v_offer.requested_equity_pct,
    'rationale_text', v_offer.rationale_text,
    'status', v_offer.status,
    'created_at', v_offer.created_at,
    'available_ec', v_investor.available_ec,
    'reserved_ec', v_investor.reserved_ec,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.place_investment_offer(UUID, NUMERIC, NUMERIC, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.place_investment_offer(UUID, NUMERIC, NUMERIC, TEXT, UUID) TO authenticated;

-- 7. Stage-Gate & Current-Startup-Gate accept_investment_offer()
CREATE OR REPLACE FUNCTION public.accept_investment_offer(
  p_offer_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_offer public.offers%ROWTYPE;
  v_startup public.startups%ROWTYPE;
  v_investor public.teams%ROWTYPE;
  v_target_team public.teams%ROWTYPE;
  v_ledger public.transactions_ledger%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_TARGET_FOUNDER' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.pitch_stage <> 'NEGOTIATE' OR v_state.active_pitch_startup_id IS NULL THEN
    RAISE EXCEPTION 'INVESTMENT_WINDOW_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  IF p_offer_id IS NULL THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_offer
  FROM public.offers o
  WHERE o.id = p_offer_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.target_startup_id <> v_state.active_pitch_startup_id THEN
    RAISE EXCEPTION 'STARTUP_NOT_CURRENTLY_TRADING' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.target_team_id <> v_profile.team_id THEN
    RAISE EXCEPTION 'NOT_TARGET_FOUNDER' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_role IS DISTINCT FROM 'CEO' THEN
    RAISE EXCEPTION 'CEO_AUTHORITY_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.status <> 'PENDING' THEN
    RAISE EXCEPTION 'OFFER_NOT_PENDING' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_startup
  FROM public.startups s
  WHERE s.id = v_offer.target_startup_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_target_team
  FROM public.teams t
  WHERE t.id = v_offer.target_team_id;

  IF NOT FOUND OR v_target_team.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_investor
  FROM public.teams t
  WHERE t.id = v_offer.investor_team_id
  FOR UPDATE;

  IF NOT FOUND OR v_investor.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  IF v_investor.reserved_ec < v_offer.amount_ec THEN
    RAISE EXCEPTION 'TRADING_ERROR' USING ERRCODE = 'P0001';
  END IF;

  IF v_startup.remaining_equity_pct < v_offer.requested_equity_pct THEN
    RAISE EXCEPTION 'INSUFFICIENT_REMAINING_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.offers
  SET status = 'ACCEPTED'
  WHERE id = v_offer.id
  RETURNING * INTO v_offer;

  UPDATE public.teams
  SET reserved_ec = reserved_ec - v_offer.amount_ec
  WHERE id = v_investor.id
  RETURNING * INTO v_investor;

  UPDATE public.startups
  SET remaining_equity_pct = remaining_equity_pct - v_offer.requested_equity_pct
  WHERE id = v_startup.id
  RETURNING * INTO v_startup;

  INSERT INTO public.transactions_ledger (
    offer_id,
    investor_team_id,
    target_startup_id,
    amount_ec,
    equity_pct,
    tx_type,
    approved_by,
    notes
  )
  VALUES (
    v_offer.id,
    v_investor.id,
    v_startup.id,
    v_offer.amount_ec,
    v_offer.requested_equity_pct,
    'INVESTMENT',
    v_user_id::TEXT,
    'Offer accepted by target founder CEO during NEGOTIATE window'
  )
  RETURNING * INTO v_ledger;

  RETURN jsonb_build_object(
    'offer_id', v_offer.id,
    'status', v_offer.status,
    'ledger_id', v_ledger.id,
    'amount_ec', v_ledger.amount_ec,
    'equity_pct', v_ledger.equity_pct,
    'remaining_equity_pct', v_startup.remaining_equity_pct,
    'investor_available_ec', v_investor.available_ec,
    'investor_reserved_ec', v_investor.reserved_ec,
    'created_at', v_ledger.created_at,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.accept_investment_offer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_investment_offer(UUID) TO authenticated;

-- 8. Stage-Gate & Current-Startup-Gate withdraw_or_reject_offer()
CREATE OR REPLACE FUNCTION public.withdraw_or_reject_offer(
  p_offer_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_offer public.offers%ROWTYPE;
  v_investor public.teams%ROWTYPE;
  v_next_status TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_OFFER_INVESTOR' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.pitch_stage <> 'NEGOTIATE' OR v_state.active_pitch_startup_id IS NULL THEN
    RAISE EXCEPTION 'INVESTMENT_WINDOW_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  IF p_offer_id IS NULL THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_offer
  FROM public.offers o
  WHERE o.id = p_offer_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.target_startup_id <> v_state.active_pitch_startup_id THEN
    RAISE EXCEPTION 'STARTUP_NOT_CURRENTLY_TRADING' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.investor_team_id = v_profile.team_id THEN
    v_next_status := 'WITHDRAWN';
  ELSIF v_offer.target_team_id = v_profile.team_id THEN
    IF v_profile.team_role IS DISTINCT FROM 'CEO' THEN
      RAISE EXCEPTION 'CEO_AUTHORITY_REQUIRED' USING ERRCODE = 'P0001';
    END IF;
    v_next_status := 'REJECTED';
  ELSE
    RAISE EXCEPTION 'NOT_OFFER_INVESTOR' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.status <> 'PENDING' THEN
    RAISE EXCEPTION 'OFFER_NOT_PENDING' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_investor
  FROM public.teams t
  WHERE t.id = v_offer.investor_team_id
  FOR UPDATE;

  IF v_investor.reserved_ec < v_offer.amount_ec THEN
    RAISE EXCEPTION 'TRADING_ERROR' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.offers
  SET status = v_next_status
  WHERE id = v_offer.id
  RETURNING * INTO v_offer;

  UPDATE public.teams
  SET
    reserved_ec = reserved_ec - v_offer.amount_ec,
    available_ec = available_ec + v_offer.amount_ec
  WHERE id = v_investor.id
  RETURNING * INTO v_investor;

  RETURN jsonb_build_object(
    'offer_id', v_offer.id,
    'status', v_offer.status,
    'amount_ec', v_offer.amount_ec,
    'available_ec', v_investor.available_ec,
    'reserved_ec', v_investor.reserved_ec,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.withdraw_or_reject_offer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.withdraw_or_reject_offer(UUID) TO authenticated;
