-- EWE-009R1: Round 2 Submission Semantics Formalization
-- Resolves OQ-019 (min_investment_ec <= target_investment),
-- OQ-020 (deadline-based finality, no separate Final Submit lock),
-- OQ-021 (deadline-gated R2_BUILD -> R2_JUDGING; missing/incomplete do not block),
-- and adds get_round_two_judgeable_startups() for EWE-010.

-- 1. Enforce min_investment_ec <= target_investment at table level
ALTER TABLE public.startups
DROP CONSTRAINT IF EXISTS startups_min_investment_le_target_check;

ALTER TABLE public.startups
ADD CONSTRAINT startups_min_investment_le_target_check
CHECK (
  min_investment_ec <= (
    ROUND(pre_money_val / (1.0 - (max_equity_pct / 100.0)), 2) - pre_money_val
  )
);

-- 2. Update compute_startup_readiness() to include min_investment_ec <= target_investment
CREATE OR REPLACE FUNCTION public.compute_startup_readiness(
  p_name TEXT,
  p_tagline TEXT,
  p_concept_json JSONB,
  p_demo_url TEXT,
  p_deck_url TEXT,
  p_pre_money_val NUMERIC,
  p_max_equity_pct NUMERIC,
  p_min_investment_ec NUMERIC
)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_desc TEXT := BTRIM(COALESCE(p_concept_json->>'description', ''));
  v_post_money NUMERIC;
  v_target_investment NUMERIC;
BEGIN
  IF p_pre_money_val IS NULL
     OR p_pre_money_val <= 0
     OR p_max_equity_pct IS NULL
     OR p_max_equity_pct < 1
     OR p_max_equity_pct > 49
     OR p_min_investment_ec IS NULL
     OR p_min_investment_ec < 50
  THEN
    RETURN 'INCOMPLETE';
  END IF;

  v_post_money := ROUND(p_pre_money_val / (1.0 - (p_max_equity_pct / 100.0)), 2);
  v_target_investment := ROUND(v_post_money - p_pre_money_val, 2);

  IF p_min_investment_ec > v_target_investment THEN
    RETURN 'INCOMPLETE';
  END IF;

  IF char_length(BTRIM(COALESCE(p_name, ''))) >= 2
     AND char_length(BTRIM(COALESCE(p_tagline, ''))) >= 3
     AND char_length(v_desc) >= 10
     AND NULLIF(BTRIM(COALESCE(p_demo_url, '')), '') IS NOT NULL
     AND NULLIF(BTRIM(COALESCE(p_deck_url, '')), '') IS NOT NULL
  THEN
    RETURN 'READY';
  END IF;

  RETURN 'INCOMPLETE';
END;
$$;

REVOKE ALL ON FUNCTION public.compute_startup_readiness(TEXT, TEXT, JSONB, TEXT, TEXT, NUMERIC, NUMERIC, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.compute_startup_readiness(TEXT, TEXT, JSONB, TEXT, TEXT, NUMERIC, NUMERIC, NUMERIC) TO authenticated;

-- 3. Update upsert_round_two_startup() to enforce min_investment_ec <= target_investment
CREATE OR REPLACE FUNCTION public.upsert_round_two_startup(
  p_name TEXT,
  p_tagline TEXT,
  p_description TEXT,
  p_demo_url TEXT,
  p_deck_url TEXT,
  p_pre_money_val NUMERIC,
  p_max_equity_pct NUMERIC,
  p_min_investment_ec NUMERIC
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_team public.teams%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_name TEXT;
  v_tagline TEXT;
  v_description TEXT;
  v_demo_url TEXT;
  v_deck_url TEXT;
  v_pre_money NUMERIC(14, 2);
  v_max_equity NUMERIC(5, 2);
  v_min_invest NUMERIC(12, 2);
  v_post_money NUMERIC(14, 2);
  v_target_investment NUMERIC(14, 2);
  v_startup public.startups%ROWTYPE;
  v_readiness TEXT;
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
    RAISE EXCEPTION 'TEAM_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  -- Lock team row to serialize concurrent submissions by teammates
  SELECT *
  INTO v_team
  FROM public.teams t
  WHERE t.id = v_profile.team_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TEAM_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  IF v_team.status <> 'QUALIFIED_R2' THEN
    RAISE EXCEPTION 'TEAM_NOT_QUALIFIED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1;

  IF NOT FOUND OR v_state.phase <> 'R2_BUILD' THEN
    RAISE EXCEPTION 'ROUND_TWO_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.r2_submission_ends_at IS NOT NULL AND NOW() > v_state.r2_submission_ends_at THEN
    RAISE EXCEPTION 'SUBMISSION_DEADLINE_PASSED' USING ERRCODE = 'P0001';
  END IF;

  v_name := NULLIF(BTRIM(COALESCE(p_name, '')), '');
  IF v_name IS NULL OR char_length(v_name) < 2 OR char_length(v_name) > 120 THEN
    RAISE EXCEPTION 'INVALID_STARTUP_NAME' USING ERRCODE = 'P0001';
  END IF;

  v_tagline := NULLIF(BTRIM(COALESCE(p_tagline, '')), '');
  IF v_tagline IS NOT NULL AND char_length(v_tagline) > 180 THEN
    RAISE EXCEPTION 'INVALID_TAGLINE' USING ERRCODE = 'P0001';
  END IF;

  v_description := BTRIM(COALESCE(p_description, ''));
  IF char_length(v_description) > 2000 THEN
    RAISE EXCEPTION 'INVALID_DESCRIPTION' USING ERRCODE = 'P0001';
  END IF;

  v_demo_url := NULLIF(BTRIM(COALESCE(p_demo_url, '')), '');
  IF v_demo_url IS NOT NULL AND NOT public.is_safe_http_url(v_demo_url) THEN
    RAISE EXCEPTION 'INVALID_DEMO_URL' USING ERRCODE = 'P0001';
  END IF;

  v_deck_url := NULLIF(BTRIM(COALESCE(p_deck_url, '')), '');
  IF v_deck_url IS NOT NULL AND NOT public.is_safe_http_url(v_deck_url) THEN
    RAISE EXCEPTION 'INVALID_DECK_URL' USING ERRCODE = 'P0001';
  END IF;

  IF p_pre_money_val IS NULL OR p_pre_money_val <= 0 THEN
    RAISE EXCEPTION 'INVALID_PRE_MONEY_VAL' USING ERRCODE = 'P0001';
  END IF;

  IF p_max_equity_pct IS NULL OR p_max_equity_pct < 1 OR p_max_equity_pct > 49 THEN
    RAISE EXCEPTION 'INVALID_EQUITY_PCT' USING ERRCODE = 'P0001';
  END IF;

  IF p_min_investment_ec IS NULL OR p_min_investment_ec < 50 THEN
    RAISE EXCEPTION 'INVALID_MIN_INVESTMENT' USING ERRCODE = 'P0001';
  END IF;

  v_pre_money := ROUND(p_pre_money_val, 2);
  v_max_equity := ROUND(p_max_equity_pct, 2);
  v_min_invest := ROUND(p_min_investment_ec, 2);
  v_post_money := ROUND(v_pre_money / (1.0 - (v_max_equity / 100.0)), 2);
  v_target_investment := ROUND(v_post_money - v_pre_money, 2);

  IF v_min_invest > v_target_investment THEN
    RAISE EXCEPTION 'MIN_INVESTMENT_EXCEEDS_TARGET' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.startups (
    team_id,
    name,
    tagline,
    concept_json,
    demo_url,
    deck_url,
    pre_money_val,
    max_equity_pct,
    remaining_equity_pct,
    min_investment_ec
  )
  VALUES (
    v_profile.team_id,
    v_name,
    v_tagline,
    jsonb_build_object('description', v_description),
    v_demo_url,
    v_deck_url,
    v_pre_money,
    v_max_equity,
    v_max_equity,
    v_min_invest
  )
  ON CONFLICT (team_id) DO UPDATE
  SET
    name = EXCLUDED.name,
    tagline = EXCLUDED.tagline,
    concept_json = EXCLUDED.concept_json,
    demo_url = EXCLUDED.demo_url,
    deck_url = EXCLUDED.deck_url,
    pre_money_val = EXCLUDED.pre_money_val,
    max_equity_pct = EXCLUDED.max_equity_pct,
    remaining_equity_pct = EXCLUDED.remaining_equity_pct,
    min_investment_ec = EXCLUDED.min_investment_ec
  RETURNING * INTO v_startup;

  v_readiness := public.compute_startup_readiness(
    v_startup.name,
    v_startup.tagline,
    v_startup.concept_json,
    v_startup.demo_url,
    v_startup.deck_url,
    v_startup.pre_money_val,
    v_startup.max_equity_pct,
    v_startup.min_investment_ec
  );

  RETURN jsonb_build_object(
    'id', v_startup.id,
    'team_id', v_startup.team_id,
    'name', v_startup.name,
    'tagline', v_startup.tagline,
    'description', COALESCE(v_startup.concept_json->>'description', ''),
    'demo_url', v_startup.demo_url,
    'deck_url', v_startup.deck_url,
    'pre_money_val', v_startup.pre_money_val,
    'max_equity_pct', v_startup.max_equity_pct,
    'remaining_equity_pct', v_startup.remaining_equity_pct,
    'post_money_val', v_startup.post_money_val,
    'target_investment', ROUND(v_startup.post_money_val - v_startup.pre_money_val, 2),
    'founder_equity_pct', ROUND(100.00 - v_startup.max_equity_pct, 2),
    'min_investment_ec', v_startup.min_investment_ec,
    'readiness_status', v_readiness,
    'created_at', v_startup.created_at,
    'updated_at', v_startup.updated_at,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_round_two_startup(TEXT, TEXT, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_round_two_startup(TEXT, TEXT, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, NUMERIC) TO authenticated;

-- 4. Update transition_event_phase() so R2_BUILD -> R2_JUDGING requires deadline to exist and have elapsed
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

  IF v_state.phase = 'R1_ELIMINATION_LOCKED' AND v_target = 'R2_BUILD' THEN
    IF NOT EXISTS (SELECT 1 FROM public.r1_finalizations) THEN
      RAISE EXCEPTION 'ROUND_ONE_NOT_FINALIZED' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R2_BUILD' AND v_target = 'R2_JUDGING' THEN
    IF v_state.r2_submission_ends_at IS NULL THEN
      RAISE EXCEPTION 'R2_DEADLINE_NOT_SET' USING ERRCODE = 'P0001';
    END IF;
    IF NOW() < v_state.r2_submission_ends_at THEN
      RAISE EXCEPTION 'R2_SUBMISSION_WINDOW_OPEN' USING ERRCODE = 'P0001';
    END IF;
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
    r2_submission_ends_at = CASE
      WHEN v_target = 'R2_BUILD' THEN NULL
      ELSE r2_submission_ends_at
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
    'r2_submission_ends_at', v_updated.r2_submission_ends_at,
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

-- 5. Judge/Admin-Only Judgeable Startup Set RPC (EWE-010 foundation)
CREATE OR REPLACE FUNCTION public.get_round_two_judgeable_startups()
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
  v_startups JSONB;
  v_count INTEGER;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role NOT IN ('JUDGE', 'ADMIN') THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.phase NOT IN ('R2_JUDGING', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN
    RAISE EXCEPTION 'ROUND_TWO_JUDGING_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  SELECT
    COUNT(*)::INTEGER,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'startup_id', s.id,
          'team_id', t.id,
          'team_name', t.name,
          'domain', t.domain,
          'name', s.name,
          'tagline', s.tagline,
          'description', COALESCE(s.concept_json->>'description', ''),
          'demo_url', s.demo_url,
          'deck_url', s.deck_url,
          'pre_money_val', s.pre_money_val,
          'max_equity_pct', s.max_equity_pct,
          'post_money_val', s.post_money_val,
          'target_investment', ROUND(s.post_money_val - s.pre_money_val, 2),
          'founder_equity_pct', ROUND(100.00 - s.max_equity_pct, 2),
          'min_investment_ec', s.min_investment_ec,
          'updated_at', s.updated_at
        )
        ORDER BY s.name ASC, t.id ASC
      ),
      '[]'::JSONB
    )
  INTO v_count, v_startups
  FROM public.teams t
  INNER JOIN public.startups s ON s.team_id = t.id
  WHERE t.status = 'QUALIFIED_R2'
    AND public.compute_startup_readiness(
      s.name,
      s.tagline,
      s.concept_json,
      s.demo_url,
      s.deck_url,
      s.pre_money_val,
      s.max_equity_pct,
      s.min_investment_ec
    ) = 'READY';

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'server_now', NOW(),
    'count', v_count,
    'startups', v_startups
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_round_two_judgeable_startups() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_round_two_judgeable_startups() TO authenticated;
