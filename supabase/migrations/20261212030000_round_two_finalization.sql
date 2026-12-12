-- EWE-010R1: Round 2 Finalization & Qualification
-- Resolves OQ-005, OQ-022, OQ-023:
-- - Immutable r2_finalizations audit and r2_results standings tables
-- - Score lock after finalization + FOR SHARE serialization on submit_round_two_score
-- - Atomic, idempotent finalize_round_two() with strict J*Q per-team completeness
-- - R2_JUDGING -> R3_ARENA_LIVE transition guard
-- - Safe participant-facing get_round_two_results() excluding individual judge data

-- 1. Immutable Round 2 Finalization Audit Table
CREATE TABLE public.r2_finalizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE RESTRICT,
  active_judge_count INTEGER NOT NULL CHECK (active_judge_count >= 1),
  judgeable_team_count INTEGER NOT NULL CHECK (judgeable_team_count >= 0),
  incomplete_team_count INTEGER NOT NULL CHECK (incomplete_team_count >= 0),
  required_scorecard_count INTEGER NOT NULL CHECK (required_scorecard_count >= 0),
  completed_scorecard_count INTEGER NOT NULL CHECK (completed_scorecard_count >= 0),
  advance_limit INTEGER NOT NULL CHECK (advance_limit > 0),
  qualified_count INTEGER NOT NULL CHECK (qualified_count >= 0),
  eliminated_count INTEGER NOT NULL CHECK (eliminated_count >= 0),
  finalized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.r2_finalizations ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.r2_finalizations FROM anon, authenticated;

CREATE POLICY r2_finalizations_select_admin
  ON public.r2_finalizations
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

-- 2. Immutable Round 2 Standings Table
CREATE TABLE public.r2_results (
  team_id UUID PRIMARY KEY REFERENCES public.teams (id) ON DELETE RESTRICT,
  is_ready BOOLEAN NOT NULL,
  round1_normalized_score NUMERIC(5, 2) NOT NULL,
  round2_score NUMERIC(5, 2) NOT NULL DEFAULT 0.00 CHECK (round2_score BETWEEN 0 AND 30),
  cumulative_r2 NUMERIC(6, 2) NOT NULL,
  rank INTEGER CHECK (rank IS NULL OR rank >= 1),
  qualification_status TEXT NOT NULL CHECK (
    qualification_status IN ('QUALIFIED_R3', 'ELIMINATED_R2')
  ),
  finalized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.r2_results ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.r2_results FROM anon, authenticated;

CREATE POLICY r2_results_select_authenticated
  ON public.r2_results
  FOR SELECT
  TO authenticated
  USING (TRUE);

-- 3. Lock submit_round_two_score() after finalization & serialize against finalize_round_two()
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

  -- Serialize with finalize_round_two() which locks event_state FOR UPDATE
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R2_JUDGING' THEN
    RAISE EXCEPTION 'ROUND_TWO_JUDGING_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (SELECT 1 FROM public.r2_finalizations) THEN
    RAISE EXCEPTION 'ROUND_TWO_FINALIZED' USING ERRCODE = 'P0001';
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

-- 4. Update get_judge_round_two_workspace() so post-finalization is read-only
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
  v_is_finalized BOOLEAN;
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

  v_is_finalized := EXISTS (SELECT 1 FROM public.r2_finalizations);
  v_is_active := v_state.phase = 'R2_JUDGING' AND NOT v_is_finalized;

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
    WHERE (
        t.status IN ('QUALIFIED_R2', 'QUALIFIED_R3', 'ELIMINATED_R2')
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
      );
  END IF;

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'server_now', NOW(),
    'is_scoring_active', v_is_active,
    'is_finalized', v_is_finalized,
    'total_judgeable', v_total_judgeable,
    'scored_count', v_scored_count,
    'startups', v_startups
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_judge_round_two_workspace() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_judge_round_two_workspace() TO authenticated;

-- 5. Update get_admin_judging_matrix() with finalization & advance limit info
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
  v_fin public.r2_finalizations%ROWTYPE;
  v_is_finalized BOOLEAN := FALSE;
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

  SELECT * INTO v_fin FROM public.r2_finalizations LIMIT 1;
  v_is_finalized := FOUND;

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
    WHERE (
      (NOT v_is_finalized AND t.status = 'QUALIFIED_R2')
      OR (v_is_finalized AND EXISTS (
        SELECT 1 FROM public.r2_results r WHERE r.team_id = t.id AND r.is_ready = TRUE
      ))
    )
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
    'advance_limit', v_state.r2_advance_limit,
    'is_finalized', v_is_finalized,
    'qualified_count', CASE WHEN v_is_finalized THEN v_fin.qualified_count ELSE NULL END,
    'finalized_at', CASE WHEN v_is_finalized THEN v_fin.finalized_at ELSE NULL END,
    'startups', v_startups
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_admin_judging_matrix() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_admin_judging_matrix() TO authenticated;

-- 6. Atomic, Idempotent Round 2 Finalization & Dynamic Qualification RPC
CREATE OR REPLACE FUNCTION public.finalize_round_two()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_existing public.r2_finalizations%ROWTYPE;
  v_active_judge_ids UUID[];
  v_active_judge_count INTEGER;
  v_ready_count INTEGER := 0;
  v_incomplete_count INTEGER := 0;
  v_required_scorecards INTEGER := 0;
  v_completed_scorecards INTEGER := 0;
  v_incomplete_coverage_count INTEGER := 0;
  v_qualified_count INTEGER := 0;
  v_eliminated_count INTEGER := 0;
  v_fin public.r2_finalizations%ROWTYPE;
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

  -- Lock event_state FOR UPDATE to serialize finalization and block concurrent score writes
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND OR v_state.phase <> 'R2_JUDGING' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  -- Idempotency: return existing audit if already finalized
  SELECT * INTO v_existing FROM public.r2_finalizations LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'already_finalized', TRUE,
      'active_judge_count', v_existing.active_judge_count,
      'judgeable_team_count', v_existing.judgeable_team_count,
      'incomplete_team_count', v_existing.incomplete_team_count,
      'required_scorecard_count', v_existing.required_scorecard_count,
      'completed_scorecard_count', v_existing.completed_scorecard_count,
      'advance_limit', v_existing.advance_limit,
      'qualified_count', v_existing.qualified_count,
      'eliminated_count', v_existing.eliminated_count,
      'finalized_at', v_existing.finalized_at
    );
  END IF;

  SELECT array_agg(p.id ORDER BY p.id ASC)
  INTO v_active_judge_ids
  FROM public.profiles p
  WHERE p.system_role = 'JUDGE';

  v_active_judge_count := COALESCE(array_length(v_active_judge_ids, 1), 0);
  IF v_active_judge_count < 1 THEN
    RAISE EXCEPTION 'NO_ACTIVE_JUDGES' USING ERRCODE = 'P0001';
  END IF;

  -- Deterministic lock on all QUALIFIED_R2 teams
  PERFORM 1
  FROM public.teams t
  WHERE t.status = 'QUALIFIED_R2'
  ORDER BY t.id ASC
  FOR UPDATE;

  -- Classify READY vs INCOMPLETE/missing QUALIFIED_R2 teams
  WITH r2_teams AS (
    SELECT
      t.id AS team_id,
      t.r1_normalized_score,
      t.r1_avg_time_rem_ms,
      (
        s.id IS NOT NULL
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
      ) AS is_ready
    FROM public.teams t
    LEFT JOIN public.startups s ON s.team_id = t.id
    WHERE t.status = 'QUALIFIED_R2'
  ),
  per_ready_coverage AS (
    SELECT
      rt.team_id,
      COUNT(DISTINCT js.judge_id)::INTEGER AS judge_count
    FROM r2_teams rt
    LEFT JOIN public.judge_scores js
      ON js.team_id = rt.team_id
      AND js.round_section = 'R2_BUILD'
      AND js.judge_id = ANY(v_active_judge_ids)
    WHERE rt.is_ready = TRUE
    GROUP BY rt.team_id
  )
  SELECT
    (SELECT COUNT(*)::INTEGER FROM r2_teams WHERE is_ready = TRUE),
    (SELECT COUNT(*)::INTEGER FROM r2_teams WHERE is_ready = FALSE),
    COALESCE((SELECT SUM(judge_count)::INTEGER FROM per_ready_coverage), 0),
    (SELECT COUNT(*)::INTEGER FROM per_ready_coverage WHERE judge_count <> v_active_judge_count)
  INTO
    v_ready_count,
    v_incomplete_count,
    v_completed_scorecards,
    v_incomplete_coverage_count;

  v_required_scorecards := v_active_judge_count * v_ready_count;

  IF v_incomplete_coverage_count > 0 OR v_completed_scorecards <> v_required_scorecards THEN
    RAISE EXCEPTION 'JUDGING_INCOMPLETE' USING ERRCODE = 'P0001';
  END IF;

  v_qualified_count := LEAST(v_state.r2_advance_limit, v_ready_count);
  v_eliminated_count := (v_ready_count - v_qualified_count) + v_incomplete_count;

  -- Compute exact arithmetic mean, cumulative score, rank, and qualification status
  WITH r2_teams AS (
    SELECT
      t.id AS team_id,
      t.r1_normalized_score,
      t.r1_avg_time_rem_ms,
      (
        s.id IS NOT NULL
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
      ) AS is_ready
    FROM public.teams t
    LEFT JOIN public.startups s ON s.team_id = t.id
    WHERE t.status = 'QUALIFIED_R2'
  ),
  ready_scored AS (
    SELECT
      rt.team_id,
      rt.r1_normalized_score,
      rt.r1_avg_time_rem_ms,
      COALESCE(ROUND(AVG(js.total_score), 2), 0.00)::NUMERIC(5, 2) AS round2_score
    FROM r2_teams rt
    LEFT JOIN public.judge_scores js
      ON js.team_id = rt.team_id
      AND js.round_section = 'R2_BUILD'
      AND js.judge_id = ANY(v_active_judge_ids)
    WHERE rt.is_ready = TRUE
    GROUP BY rt.team_id, rt.r1_normalized_score, rt.r1_avg_time_rem_ms
  ),
  ready_ranked AS (
    SELECT
      rs.team_id,
      rs.r1_normalized_score,
      rs.round2_score,
      ROUND(rs.r1_normalized_score + rs.round2_score, 2)::NUMERIC(6, 2) AS cumulative_r2,
      ROW_NUMBER() OVER (
        ORDER BY
          ROUND(rs.r1_normalized_score + rs.round2_score, 2) DESC,
          rs.round2_score DESC,
          rs.r1_normalized_score DESC,
          rs.r1_avg_time_rem_ms DESC,
          rs.team_id ASC
      )::INTEGER AS rank
    FROM ready_scored rs
  ),
  all_results AS (
    SELECT
      rr.team_id,
      TRUE AS is_ready,
      rr.r1_normalized_score,
      rr.round2_score,
      rr.cumulative_r2,
      rr.rank,
      CASE
        WHEN rr.rank <= v_qualified_count THEN 'QUALIFIED_R3'
        ELSE 'ELIMINATED_R2'
      END AS qualification_status
    FROM ready_ranked rr
    UNION ALL
    SELECT
      rt.team_id,
      FALSE AS is_ready,
      rt.r1_normalized_score,
      0.00::NUMERIC(5, 2) AS round2_score,
      rt.r1_normalized_score::NUMERIC(6, 2) AS cumulative_r2,
      NULL::INTEGER AS rank,
      'ELIMINATED_R2' AS qualification_status
    FROM r2_teams rt
    WHERE rt.is_ready = FALSE
  ),
  inserted_results AS (
    INSERT INTO public.r2_results (
      team_id,
      is_ready,
      round1_normalized_score,
      round2_score,
      cumulative_r2,
      rank,
      qualification_status
    )
    SELECT
      ar.team_id,
      ar.is_ready,
      ar.r1_normalized_score,
      ar.round2_score,
      ar.cumulative_r2,
      ar.rank,
      ar.qualification_status
    FROM all_results ar
    RETURNING team_id, qualification_status
  )
  UPDATE public.teams t
  SET status = ir.qualification_status
  FROM inserted_results ir
  WHERE t.id = ir.team_id;

  INSERT INTO public.r2_finalizations (
    actor_user_id,
    active_judge_count,
    judgeable_team_count,
    incomplete_team_count,
    required_scorecard_count,
    completed_scorecard_count,
    advance_limit,
    qualified_count,
    eliminated_count
  )
  VALUES (
    v_user_id,
    v_active_judge_count,
    v_ready_count,
    v_incomplete_count,
    v_required_scorecards,
    v_completed_scorecards,
    v_state.r2_advance_limit,
    v_qualified_count,
    v_eliminated_count
  )
  RETURNING * INTO v_fin;

  RETURN jsonb_build_object(
    'already_finalized', FALSE,
    'active_judge_count', v_fin.active_judge_count,
    'judgeable_team_count', v_fin.judgeable_team_count,
    'incomplete_team_count', v_fin.incomplete_team_count,
    'required_scorecard_count', v_fin.required_scorecard_count,
    'completed_scorecard_count', v_fin.completed_scorecard_count,
    'advance_limit', v_fin.advance_limit,
    'qualified_count', v_fin.qualified_count,
    'eliminated_count', v_fin.eliminated_count,
    'finalized_at', v_fin.finalized_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_round_two() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_round_two() TO authenticated;

-- 7. Guard R2_JUDGING -> R3_ARENA_LIVE until Round 2 finalization exists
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

  IF v_state.phase = 'R2_JUDGING' AND v_target = 'R3_ARENA_LIVE' THEN
    IF NOT EXISTS (SELECT 1 FROM public.r2_finalizations) THEN
      RAISE EXCEPTION 'ROUND_TWO_NOT_FINALIZED' USING ERRCODE = 'P0001';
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

-- 8. Safe Participant-Facing Round 2 Results RPC (no individual judge IDs or scores)
CREATE OR REPLACE FUNCTION public.get_round_two_results()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_fin public.r2_finalizations%ROWTYPE;
  v_standings JSONB := '[]'::JSONB;
  v_my_team JSONB := NULL;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_profile FROM public.profiles p WHERE p.id = v_user_id;

  SELECT * INTO v_fin FROM public.r2_finalizations LIMIT 1;
  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'finalized', FALSE,
      'summary', NULL,
      'my_team', NULL,
      'standings', '[]'::JSONB
    );
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'team_id', r.team_id,
        'team_name', t.name,
        'startup_name', s.name,
        'is_ready', r.is_ready,
        'round1_normalized_score', r.round1_normalized_score,
        'round2_score', r.round2_score,
        'cumulative_r2', r.cumulative_r2,
        'rank', r.rank,
        'qualification_status', r.qualification_status
      )
      ORDER BY r.rank ASC NULLS LAST, r.cumulative_r2 DESC, r.team_id ASC
    ),
    '[]'::JSONB
  )
  INTO v_standings
  FROM public.r2_results r
  INNER JOIN public.teams t ON t.id = r.team_id
  LEFT JOIN public.startups s ON s.team_id = r.team_id;

  IF v_profile.team_id IS NOT NULL THEN
    SELECT jsonb_build_object(
      'team_id', r.team_id,
      'team_name', t.name,
      'startup_name', s.name,
      'is_ready', r.is_ready,
      'round1_normalized_score', r.round1_normalized_score,
      'round2_score', r.round2_score,
      'cumulative_r2', r.cumulative_r2,
      'rank', r.rank,
      'qualification_status', r.qualification_status
    )
    INTO v_my_team
    FROM public.r2_results r
    INNER JOIN public.teams t ON t.id = r.team_id
    LEFT JOIN public.startups s ON s.team_id = r.team_id
    WHERE r.team_id = v_profile.team_id;
  END IF;

  RETURN jsonb_build_object(
    'finalized', TRUE,
    'summary', jsonb_build_object(
      'active_judge_count', v_fin.active_judge_count,
      'judgeable_team_count', v_fin.judgeable_team_count,
      'incomplete_team_count', v_fin.incomplete_team_count,
      'advance_limit', v_fin.advance_limit,
      'qualified_count', v_fin.qualified_count,
      'eliminated_count', v_fin.eliminated_count,
      'finalized_at', v_fin.finalized_at
    ),
    'my_team', v_my_team,
    'standings', v_standings
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_round_two_results() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_round_two_results() TO authenticated;
