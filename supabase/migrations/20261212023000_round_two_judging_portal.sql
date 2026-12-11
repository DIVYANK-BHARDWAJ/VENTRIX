-- EWE-010: Judge Portal & Round 2 Evaluation
-- Enforces 30-point Round 2 rubric on judge_scores, judge-only scoring RPC,
-- strict judge independence workspace RPC, and dynamic admin judging matrix RPC.

-- 1. Enforce Round 2 max total_score <= 30.00 at table level
ALTER TABLE public.judge_scores
DROP CONSTRAINT IF EXISTS judge_scores_r2_build_max_check;

ALTER TABLE public.judge_scores
ADD CONSTRAINT judge_scores_r2_build_max_check
CHECK (round_section <> 'R2_BUILD' OR total_score <= 30.00);

-- 2. Judge-Only Round 2 Score Submission RPC
CREATE OR REPLACE FUNCTION public.submit_round_two_score(
  p_team_id UUID,
  p_prototype NUMERIC,
  p_execution NUMERIC,
  p_business NUMERIC,
  p_finance NUMERIC,
  p_pitch NUMERIC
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
  v_team public.teams%ROWTYPE;
  v_startup public.startups%ROWTYPE;
  v_proto NUMERIC(5, 2);
  v_exec NUMERIC(5, 2);
  v_biz NUMERIC(5, 2);
  v_fin NUMERIC(5, 2);
  v_pitch NUMERIC(5, 2);
  v_total NUMERIC(5, 2);
  v_row public.judge_scores%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'JUDGE' THEN
    RAISE EXCEPTION 'NOT_JUDGE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1;

  IF NOT FOUND OR v_state.phase <> 'R2_JUDGING' THEN
    RAISE EXCEPTION 'ROUND_TWO_JUDGING_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  IF p_team_id IS NULL THEN
    RAISE EXCEPTION 'STARTUP_NOT_JUDGEABLE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_team
  FROM public.teams t
  WHERE t.id = p_team_id;

  IF NOT FOUND OR v_team.status <> 'QUALIFIED_R2' THEN
    RAISE EXCEPTION 'STARTUP_NOT_JUDGEABLE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_startup
  FROM public.startups s
  WHERE s.team_id = p_team_id;

  IF NOT FOUND OR public.compute_startup_readiness(
    v_startup.name,
    v_startup.tagline,
    v_startup.concept_json,
    v_startup.demo_url,
    v_startup.deck_url,
    v_startup.pre_money_val,
    v_startup.max_equity_pct,
    v_startup.min_investment_ec
  ) <> 'READY' THEN
    RAISE EXCEPTION 'STARTUP_NOT_JUDGEABLE' USING ERRCODE = 'P0001';
  END IF;

  IF p_prototype IS NULL OR p_prototype < 0 OR p_prototype > 10 THEN
    RAISE EXCEPTION 'INVALID_PROTOTYPE_SCORE' USING ERRCODE = 'P0001';
  END IF;
  IF p_execution IS NULL OR p_execution < 0 OR p_execution > 5 THEN
    RAISE EXCEPTION 'INVALID_EXECUTION_SCORE' USING ERRCODE = 'P0001';
  END IF;
  IF p_business IS NULL OR p_business < 0 OR p_business > 5 THEN
    RAISE EXCEPTION 'INVALID_BUSINESS_SCORE' USING ERRCODE = 'P0001';
  END IF;
  IF p_finance IS NULL OR p_finance < 0 OR p_finance > 5 THEN
    RAISE EXCEPTION 'INVALID_FINANCE_SCORE' USING ERRCODE = 'P0001';
  END IF;
  IF p_pitch IS NULL OR p_pitch < 0 OR p_pitch > 5 THEN
    RAISE EXCEPTION 'INVALID_PITCH_SCORE' USING ERRCODE = 'P0001';
  END IF;

  v_proto := ROUND(p_prototype, 2);
  v_exec := ROUND(p_execution, 2);
  v_biz := ROUND(p_business, 2);
  v_fin := ROUND(p_finance, 2);
  v_pitch := ROUND(p_pitch, 2);
  v_total := v_proto + v_exec + v_biz + v_fin + v_pitch;

  INSERT INTO public.judge_scores (
    judge_id,
    team_id,
    round_section,
    criteria_json,
    total_score
  )
  VALUES (
    v_user_id,
    p_team_id,
    'R2_BUILD',
    jsonb_build_object(
      'prototype', v_proto,
      'execution', v_exec,
      'business', v_biz,
      'finance', v_fin,
      'pitch', v_pitch
    ),
    v_total
  )
  ON CONFLICT (judge_id, team_id, round_section) DO UPDATE
  SET
    criteria_json = EXCLUDED.criteria_json,
    total_score = EXCLUDED.total_score
  RETURNING * INTO v_row;

  RETURN jsonb_build_object(
    'id', v_row.id,
    'judge_id', v_row.judge_id,
    'team_id', v_row.team_id,
    'round_section', v_row.round_section,
    'prototype', (v_row.criteria_json->>'prototype')::NUMERIC,
    'execution', (v_row.criteria_json->>'execution')::NUMERIC,
    'business', (v_row.criteria_json->>'business')::NUMERIC,
    'finance', (v_row.criteria_json->>'finance')::NUMERIC,
    'pitch', (v_row.criteria_json->>'pitch')::NUMERIC,
    'total_score', v_row.total_score,
    'updated_at', v_row.updated_at,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_round_two_score(UUID, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_round_two_score(UUID, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC) TO authenticated;

-- 3. Judge-Only Independent Round 2 Workspace RPC (caller's own scores only)
CREATE OR REPLACE FUNCTION public.get_judge_round_two_workspace()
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
  v_is_active BOOLEAN;
  v_total_judgeable INTEGER := 0;
  v_scored_count INTEGER := 0;
  v_startups JSONB := '[]'::JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'JUDGE' THEN
    RAISE EXCEPTION 'NOT_JUDGE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  v_is_active := v_state.phase = 'R2_JUDGING';

  IF v_state.phase IN ('R2_JUDGING', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN
    SELECT
      COUNT(*)::INTEGER,
      COUNT(js.id)::INTEGER,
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
            'min_investment_ec', s.min_investment_ec,
            'my_score', CASE
              WHEN js.id IS NULL THEN NULL
              ELSE jsonb_build_object(
                'prototype', (js.criteria_json->>'prototype')::NUMERIC,
                'execution', (js.criteria_json->>'execution')::NUMERIC,
                'business', (js.criteria_json->>'business')::NUMERIC,
                'finance', (js.criteria_json->>'finance')::NUMERIC,
                'pitch', (js.criteria_json->>'pitch')::NUMERIC,
                'total_score', js.total_score,
                'updated_at', js.updated_at
              )
            END
          )
          ORDER BY s.name ASC, t.id ASC
        ),
        '[]'::JSONB
      )
    INTO v_total_judgeable, v_scored_count, v_startups
    FROM public.teams t
    INNER JOIN public.startups s ON s.team_id = t.id
    LEFT JOIN public.judge_scores js
      ON js.team_id = t.id
      AND js.judge_id = v_user_id
      AND js.round_section = 'R2_BUILD'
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
  END IF;

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'server_now', NOW(),
    'is_scoring_active', v_is_active,
    'total_judgeable', v_total_judgeable,
    'scored_count', v_scored_count,
    'startups', v_startups
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_judge_round_two_workspace() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_judge_round_two_workspace() TO authenticated;

-- 4. Admin-Only Dynamic Judging Matrix RPC
CREATE OR REPLACE FUNCTION public.get_admin_judging_matrix()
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
  v_active_judges INTEGER := 0;
  v_judgeable_startups INTEGER := 0;
  v_expected_scorecards INTEGER := 0;
  v_completed_scorecards INTEGER := 0;
  v_missing_scorecards INTEGER := 0;
  v_startups JSONB := '[]'::JSONB;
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
  WHERE id = 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER
  INTO v_active_judges
  FROM public.profiles p
  WHERE p.system_role = 'JUDGE';

  WITH ready_startups AS (
    SELECT
      t.id AS team_id,
      t.name AS team_name,
      s.name AS startup_name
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
      ) = 'READY'
  ),
  per_startup AS (
    SELECT
      rs.team_id,
      rs.team_name,
      rs.startup_name,
      COUNT(js.id)::INTEGER AS scores_submitted,
      GREATEST(0, v_active_judges - COUNT(js.id)::INTEGER) AS missing_judges,
      ROUND(AVG(js.total_score), 2) AS avg_score
    FROM ready_startups rs
    LEFT JOIN public.judge_scores js
      ON js.team_id = rs.team_id
      AND js.round_section = 'R2_BUILD'
      AND EXISTS (
        SELECT 1 FROM public.profiles jp
        WHERE jp.id = js.judge_id AND jp.system_role = 'JUDGE'
      )
    GROUP BY rs.team_id, rs.team_name, rs.startup_name
  )
  SELECT
    COUNT(*)::INTEGER,
    COALESCE(SUM(ps.scores_submitted), 0)::INTEGER,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'team_id', ps.team_id,
          'team_name', ps.team_name,
          'startup_name', ps.startup_name,
          'scores_submitted', ps.scores_submitted,
          'missing_judges', ps.missing_judges,
          'avg_score', ps.avg_score
        )
        ORDER BY ps.startup_name ASC, ps.team_id ASC
      ),
      '[]'::JSONB
    )
  INTO v_judgeable_startups, v_completed_scorecards, v_startups
  FROM per_startup ps;

  v_expected_scorecards := v_active_judges * v_judgeable_startups;
  v_missing_scorecards := GREATEST(0, v_expected_scorecards - v_completed_scorecards);

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'server_now', NOW(),
    'active_judges', v_active_judges,
    'judgeable_startups', v_judgeable_startups,
    'expected_scorecards', v_expected_scorecards,
    'completed_scorecards', v_completed_scorecards,
    'missing_scorecards', v_missing_scorecards,
    'startups', v_startups
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_admin_judging_matrix() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_admin_judging_matrix() TO authenticated;
