-- EWE-014: Leaderboard, Portfolio Valuation, Final Scoring & Awards
-- - Immutable competition_finalizations, final_results, and award_results tables
-- - Round 3 judge scoring bounds & RPCs (R3_PITCH, R3_PERFORMANCE, R3_INVESTMENT_DOSSIER)
-- - Authoritative Admin assessment band / multiplier assignment (2.0x, 1.5x, 1.0x, 0.75x)
-- - Atomic, idempotent finalize_competition_results()
-- - RESULTS_PUBLISHED transition guard (COMPETITION_RESULTS_NOT_FINALIZED)
-- - Privacy-preserving get_final_leaderboard()

-- 1. Enforce Round 3 section bounds on public.judge_scores
ALTER TABLE public.judge_scores
  DROP CONSTRAINT IF EXISTS judge_scores_r3_pitch_max_check,
  ADD CONSTRAINT judge_scores_r3_pitch_max_check
    CHECK (round_section <> 'R3_PITCH' OR total_score <= 20.00);

ALTER TABLE public.judge_scores
  DROP CONSTRAINT IF EXISTS judge_scores_r3_dossier_max_check,
  ADD CONSTRAINT judge_scores_r3_dossier_max_check
    CHECK (round_section <> 'R3_INVESTMENT_DOSSIER' OR total_score <= 12.00);

ALTER TABLE public.judge_scores
  DROP CONSTRAINT IF EXISTS judge_scores_r3_performance_max_check,
  ADD CONSTRAINT judge_scores_r3_performance_max_check
    CHECK (round_section <> 'R3_PERFORMANCE' OR total_score <= 10.00);

-- 2. Immutable Finalization & Result Tables
CREATE TABLE public.competition_finalizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE RESTRICT,
  finalist_count INTEGER NOT NULL CHECK (finalist_count >= 1),
  active_judge_count INTEGER NOT NULL CHECK (active_judge_count >= 1),
  p_min NUMERIC(14, 2) NOT NULL CHECK (p_min >= 0),
  p_max NUMERIC(14, 2) NOT NULL CHECK (p_max >= 0),
  finalized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.competition_finalizations ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.competition_finalizations FROM anon, authenticated;

CREATE POLICY competition_finalizations_select_admin
  ON public.competition_finalizations
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

CREATE TABLE public.final_results (
  team_id UUID PRIMARY KEY REFERENCES public.teams (id) ON DELETE RESTRICT,
  startup_id UUID NOT NULL REFERENCES public.startups (id) ON DELETE RESTRICT,
  team_name TEXT NOT NULL,
  startup_name TEXT NOT NULL,
  domain TEXT NOT NULL,
  final_rank INTEGER NOT NULL CHECK (final_rank >= 1),
  round1_score NUMERIC(5, 2) NOT NULL,
  round2_score NUMERIC(5, 2) NOT NULL,
  r2_proto_avg NUMERIC(5, 2) NOT NULL,
  r2_exec_avg NUMERIC(5, 2) NOT NULL,
  round3_pitch_score NUMERIC(5, 2) NOT NULL CHECK (round3_pitch_score >= 0 AND round3_pitch_score <= 20),
  judge_dossier_score NUMERIC(5, 2) NOT NULL CHECK (judge_dossier_score >= 0 AND judge_dossier_score <= 12),
  available_ec NUMERIC(12, 2) NOT NULL CHECK (available_ec >= 0),
  invested_ec NUMERIC(14, 2) NOT NULL CHECK (invested_ec >= 0),
  portfolio_value NUMERIC(14, 2) NOT NULL CHECK (portfolio_value >= 0),
  portfolio_bonus NUMERIC(4, 2) NOT NULL CHECK (portfolio_bonus >= 0 AND portfolio_bonus <= 8),
  investment_strategy_score NUMERIC(5, 2) NOT NULL CHECK (investment_strategy_score >= 0 AND investment_strategy_score <= 20),
  performance_score NUMERIC(5, 2) NOT NULL CHECK (performance_score >= 0 AND performance_score <= 10),
  assessment_band TEXT NOT NULL CHECK (assessment_band IN ('EXCEPTIONAL', 'STRONG', 'MEETS', 'WEAK')),
  performance_multiplier NUMERIC(3, 2) NOT NULL CHECK (performance_multiplier IN (2.00, 1.50, 1.00, 0.75)),
  grand_total NUMERIC(6, 2) NOT NULL CHECK (grand_total >= 0 AND grand_total <= 100),
  finalized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.final_results ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.final_results FROM anon, authenticated;

CREATE POLICY final_results_select_published_or_admin
  ON public.final_results
  FOR SELECT
  TO authenticated
  USING (
    public.current_system_role() = 'ADMIN'
    OR EXISTS (
      SELECT 1 FROM public.event_state es
      WHERE es.id = 1 AND es.phase = 'RESULTS_PUBLISHED'
    )
  );

CREATE TABLE public.award_results (
  award_key TEXT PRIMARY KEY CHECK (
    award_key IN ('CHAMPION', 'BEST_STARTUP', 'MASTER_INVESTOR', 'MOST_INNOVATIVE', 'BEST_PITCH')
  ),
  award_title TEXT NOT NULL,
  team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  startup_id UUID NOT NULL REFERENCES public.startups (id) ON DELETE RESTRICT,
  team_name TEXT NOT NULL,
  startup_name TEXT NOT NULL,
  metric_value NUMERIC(14, 2) NOT NULL,
  finalized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.award_results ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.award_results FROM anon, authenticated;

CREATE POLICY award_results_select_published_or_admin
  ON public.award_results
  FOR SELECT
  TO authenticated
  USING (
    public.current_system_role() = 'ADMIN'
    OR EXISTS (
      SELECT 1 FROM public.event_state es
      WHERE es.id = 1 AND es.phase = 'RESULTS_PUBLISHED'
    )
  );

-- 3. Round 3 Judge Workspace RPC (SEC-005: hides live target bid counts / total EC raised)
CREATE OR REPLACE FUNCTION public.get_judge_round_three_workspace()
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
  v_finalized BOOLEAN := FALSE;
  v_finalists JSONB := '[]'::JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role NOT IN ('JUDGE', 'ADMIN') THEN
    RAISE EXCEPTION 'FORBIDDEN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  v_finalized := EXISTS (SELECT 1 FROM public.competition_finalizations);

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'team_id', t.id,
        'team_name', t.name,
        'domain', t.domain,
        'startup_id', s.id,
        'startup_name', s.name,
        'tagline', s.tagline,
        'demo_url', s.demo_url,
        'deck_url', s.deck_url,
        'assessment_band', s.assessment_band,
        'multiplier', s.multiplier,
        'dossier_deal_count', COALESCE(dos.deal_count, 0),
        'dossier_unique_sectors', COALESCE(dos.unique_sectors, 0),
        'dossier_rationales', COALESCE(dos.rationales, '[]'::JSONB),
        'my_pitch_score', p_sc.total_score,
        'my_performance_score', pf_sc.total_score,
        'my_dossier_score', ds_sc.total_score
      )
      ORDER BY t.name ASC
    ),
    '[]'::JSONB
  )
  INTO v_finalists
  FROM public.teams t
  JOIN public.startups s ON s.team_id = t.id
  LEFT JOIN LATERAL (
    SELECT
      COUNT(*)::INTEGER AS deal_count,
      COUNT(DISTINCT ts.domain)::INTEGER AS unique_sectors,
      COALESCE(
        jsonb_agg(
          jsonb_build_object(
            'target_domain', ts.domain,
            'rationale', o.rationale_text
          )
          ORDER BY o.created_at ASC
        ),
        '[]'::JSONB
      ) AS rationales
    FROM public.offers o
    JOIN public.teams ts ON ts.id = o.target_team_id
    WHERE o.investor_team_id = t.id
      AND o.status = 'ACCEPTED'
  ) dos ON TRUE
  LEFT JOIN public.judge_scores p_sc
    ON p_sc.judge_id = v_user_id AND p_sc.team_id = t.id AND p_sc.round_section = 'R3_PITCH'
  LEFT JOIN public.judge_scores pf_sc
    ON pf_sc.judge_id = v_user_id AND pf_sc.team_id = t.id AND pf_sc.round_section = 'R3_PERFORMANCE'
  LEFT JOIN public.judge_scores ds_sc
    ON ds_sc.judge_id = v_user_id AND ds_sc.team_id = t.id AND ds_sc.round_section = 'R3_INVESTMENT_DOSSIER'
  WHERE t.status = 'QUALIFIED_R3';

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'finalized', v_finalized,
    'finalists', v_finalists
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_judge_round_three_workspace() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_judge_round_three_workspace() TO authenticated;

-- 4. Round 3 Judge Score Submission RPC
CREATE OR REPLACE FUNCTION public.submit_round_three_score(
  p_team_id UUID,
  p_pitch_score NUMERIC,
  p_performance_score NUMERIC,
  p_dossier_score NUMERIC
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
  v_team_status TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'JUDGE' THEN
    RAISE EXCEPTION 'NOT_JUDGE' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  IF NOT FOUND OR v_state.phase NOT IN ('R3_ARENA_LIVE', 'R3_MARKET_FROZEN') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (SELECT 1 FROM public.competition_finalizations) THEN
    RAISE EXCEPTION 'COMPETITION_ALREADY_FINALIZED' USING ERRCODE = 'P0001';
  END IF;

  IF p_pitch_score IS NULL OR p_pitch_score < 0 OR p_pitch_score > 20 THEN
    RAISE EXCEPTION 'INVALID_R3_PITCH_SCORE' USING ERRCODE = 'P0001';
  END IF;

  IF p_performance_score IS NULL OR p_performance_score < 0 OR p_performance_score > 10 THEN
    RAISE EXCEPTION 'INVALID_R3_PERFORMANCE_SCORE' USING ERRCODE = 'P0001';
  END IF;

  IF p_dossier_score IS NULL OR p_dossier_score < 0 OR p_dossier_score > 12 THEN
    RAISE EXCEPTION 'INVALID_R3_DOSSIER_SCORE' USING ERRCODE = 'P0001';
  END IF;

  SELECT t.status INTO v_team_status FROM public.teams t WHERE t.id = p_team_id;
  IF v_team_status IS DISTINCT FROM 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'TEAM_NOT_FINALIST' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.judge_scores (judge_id, team_id, round_section, criteria_json, total_score)
  VALUES
    (v_user_id, p_team_id, 'R3_PITCH', jsonb_build_object('pitch', ROUND(p_pitch_score, 2)), ROUND(p_pitch_score, 2)),
    (v_user_id, p_team_id, 'R3_PERFORMANCE', jsonb_build_object('performance', ROUND(p_performance_score, 2)), ROUND(p_performance_score, 2)),
    (v_user_id, p_team_id, 'R3_INVESTMENT_DOSSIER', jsonb_build_object('dossier', ROUND(p_dossier_score, 2)), ROUND(p_dossier_score, 2))
  ON CONFLICT (judge_id, team_id, round_section)
  DO UPDATE SET
    criteria_json = EXCLUDED.criteria_json,
    total_score = EXCLUDED.total_score,
    updated_at = NOW();

  RETURN jsonb_build_object(
    'team_id', p_team_id,
    'pitch_score', ROUND(p_pitch_score, 2),
    'performance_score', ROUND(p_performance_score, 2),
    'dossier_score', ROUND(p_dossier_score, 2)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_round_three_score(UUID, NUMERIC, NUMERIC, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_round_three_score(UUID, NUMERIC, NUMERIC, NUMERIC) TO authenticated;

-- 5. Authoritative Startup Assessment Band / Multiplier Assignment (ADMIN only)
CREATE OR REPLACE FUNCTION public.set_startup_assessment_band(
  p_startup_id UUID,
  p_assessment_band TEXT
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
  v_multiplier NUMERIC(3, 2);
  v_team_status TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1 FOR UPDATE;
  IF NOT FOUND OR v_state.phase NOT IN ('R3_ARENA_LIVE', 'R3_MARKET_FROZEN') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (SELECT 1 FROM public.competition_finalizations) THEN
    RAISE EXCEPTION 'COMPETITION_ALREADY_FINALIZED' USING ERRCODE = 'P0001';
  END IF;

  v_multiplier := CASE p_assessment_band
    WHEN 'EXCEPTIONAL' THEN 2.00
    WHEN 'STRONG' THEN 1.50
    WHEN 'MEETS' THEN 1.00
    WHEN 'WEAK' THEN 0.75
    ELSE NULL
  END;

  IF v_multiplier IS NULL THEN
    RAISE EXCEPTION 'INVALID_ASSESSMENT_BAND' USING ERRCODE = 'P0001';
  END IF;

  SELECT t.status
  INTO v_team_status
  FROM public.startups s
  JOIN public.teams t ON t.id = s.team_id
  WHERE s.id = p_startup_id;

  IF v_team_status IS DISTINCT FROM 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'STARTUP_NOT_FINALIST' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.startups
  SET
    assessment_band = p_assessment_band,
    multiplier = v_multiplier
  WHERE id = p_startup_id;

  RETURN jsonb_build_object(
    'startup_id', p_startup_id,
    'assessment_band', p_assessment_band,
    'multiplier', v_multiplier
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_startup_assessment_band(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_startup_assessment_band(UUID, TEXT) TO authenticated;

-- 6. Atomic, Idempotent Final Competition Scoring & Award Assignment RPC
CREATE OR REPLACE FUNCTION public.finalize_competition_results()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_fin public.competition_finalizations%ROWTYPE;
  v_finalist_count INTEGER := 0;
  v_active_judges INTEGER := 0;
  v_pending_offers INTEGER := 0;
  v_nonzero_reserved INTEGER := 0;
  v_missing_bands INTEGER := 0;
  v_r3_score_count INTEGER := 0;
  v_p_min NUMERIC(14, 2) := 0.00;
  v_p_max NUMERIC(14, 2) := 0.00;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1 FOR UPDATE;
  IF NOT FOUND OR v_state.phase NOT IN ('R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  -- Idempotent replay check
  SELECT * INTO v_fin FROM public.competition_finalizations ORDER BY finalized_at DESC LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'already_finalized', TRUE,
      'finalization_id', v_fin.id,
      'finalist_count', v_fin.finalist_count,
      'active_judge_count', v_fin.active_judge_count,
      'p_min', v_fin.p_min,
      'p_max', v_fin.p_max,
      'finalized_at', v_fin.finalized_at
    );
  END IF;

  IF NOT v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_NOT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.r1_finalizations) THEN
    RAISE EXCEPTION 'ROUND_ONE_NOT_FINALIZED' USING ERRCODE = 'P0001';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.r2_finalizations) THEN
    RAISE EXCEPTION 'ROUND_TWO_NOT_FINALIZED' USING ERRCODE = 'P0001';
  END IF;

  -- Lock all QUALIFIED_R3 teams and startups deterministically
  PERFORM 1 FROM public.teams t WHERE t.status = 'QUALIFIED_R3' ORDER BY t.id ASC FOR UPDATE;
  PERFORM 1 FROM public.startups s JOIN public.teams t ON t.id = s.team_id WHERE t.status = 'QUALIFIED_R3' ORDER BY s.id ASC FOR UPDATE;

  SELECT COUNT(*)::INTEGER INTO v_finalist_count FROM public.teams t WHERE t.status = 'QUALIFIED_R3';
  IF v_finalist_count = 0 THEN
    RAISE EXCEPTION 'NO_QUALIFIED_FINALISTS' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_pending_offers FROM public.offers o WHERE o.status = 'PENDING';
  IF v_pending_offers > 0 THEN
    RAISE EXCEPTION 'PENDING_OFFERS_EXIST' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_nonzero_reserved
  FROM public.teams t
  WHERE t.status = 'QUALIFIED_R3' AND t.reserved_ec <> 0;
  IF v_nonzero_reserved > 0 THEN
    RAISE EXCEPTION 'RESERVED_BALANCE_NONZERO' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_missing_bands
  FROM public.teams t
  JOIN public.startups s ON s.team_id = t.id
  WHERE t.status = 'QUALIFIED_R3' AND s.assessment_band IS NULL;
  IF v_missing_bands > 0 THEN
    RAISE EXCEPTION 'MULTIPLIER_NOT_ASSIGNED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_active_judges FROM public.profiles p WHERE p.system_role = 'JUDGE';
  IF v_active_judges = 0 THEN
    RAISE EXCEPTION 'NO_ACTIVE_JUDGES' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_r3_score_count
  FROM public.judge_scores js
  JOIN public.profiles p ON p.id = js.judge_id AND p.system_role = 'JUDGE'
  JOIN public.teams t ON t.id = js.team_id AND t.status = 'QUALIFIED_R3'
  WHERE js.round_section IN ('R3_PITCH', 'R3_PERFORMANCE', 'R3_INVESTMENT_DOSSIER');

  IF v_r3_score_count < (v_active_judges * v_finalist_count * 3) THEN
    RAISE EXCEPTION 'R3_JUDGING_INCOMPLETE' USING ERRCODE = 'P0001';
  END IF;

  -- Compute deterministic portfolio values, bonuses, totals, and rankings
  WITH finalist_base AS (
    SELECT
      t.id AS team_id,
      s.id AS startup_id,
      t.name AS team_name,
      s.name AS startup_name,
      t.domain,
      COALESCE(r2.round1_normalized_score, t.r1_normalized_score)::NUMERIC(5, 2) AS round1_score,
      COALESCE(r2.round2_score, 0.00)::NUMERIC(5, 2) AS round2_score,
      s.assessment_band,
      s.multiplier AS performance_multiplier,
      t.available_ec,
      COALESCE(inv.invested_ec, 0.00)::NUMERIC(14, 2) AS invested_ec,
      ROUND(t.available_ec + COALESCE(inv.weighted_return, 0.00), 2)::NUMERIC(14, 2) AS portfolio_value,
      COALESCE(r2_sub.r2_proto_avg, 0.00)::NUMERIC(5, 2) AS r2_proto_avg,
      COALESCE(r2_sub.r2_exec_avg, 0.00)::NUMERIC(5, 2) AS r2_exec_avg,
      COALESCE(r3_sc.pitch_avg, 0.00)::NUMERIC(5, 2) AS round3_pitch_score,
      COALESCE(r3_sc.perf_avg, 0.00)::NUMERIC(5, 2) AS performance_score,
      COALESCE(r3_sc.dossier_avg, 0.00)::NUMERIC(5, 2) AS judge_dossier_score
    FROM public.teams t
    JOIN public.startups s ON s.team_id = t.id
    LEFT JOIN public.r2_results r2 ON r2.team_id = t.id
    LEFT JOIN LATERAL (
      SELECT
        COALESCE(SUM(tl.amount_ec), 0.00)::NUMERIC(14, 2) AS invested_ec,
        COALESCE(SUM(tl.amount_ec * ts.multiplier), 0.00)::NUMERIC(14, 2) AS weighted_return
      FROM public.transactions_ledger tl
      JOIN public.startups ts ON ts.id = tl.target_startup_id
      WHERE tl.investor_team_id = t.id
        AND tl.tx_type = 'INVESTMENT'
    ) inv ON TRUE
    LEFT JOIN LATERAL (
      SELECT
        ROUND(AVG(COALESCE((js.criteria_json->>'prototype')::NUMERIC, 0)), 2) AS r2_proto_avg,
        ROUND(AVG(COALESCE((js.criteria_json->>'execution')::NUMERIC, 0)), 2) AS r2_exec_avg
      FROM public.judge_scores js
      JOIN public.profiles jp ON jp.id = js.judge_id AND jp.system_role = 'JUDGE'
      WHERE js.team_id = t.id AND js.round_section = 'R2_BUILD'
    ) r2_sub ON TRUE
    LEFT JOIN LATERAL (
      SELECT
        ROUND(AVG(js.total_score) FILTER (WHERE js.round_section = 'R3_PITCH'), 2) AS pitch_avg,
        ROUND(AVG(js.total_score) FILTER (WHERE js.round_section = 'R3_PERFORMANCE'), 2) AS perf_avg,
        ROUND(AVG(js.total_score) FILTER (WHERE js.round_section = 'R3_INVESTMENT_DOSSIER'), 2) AS dossier_avg
      FROM public.judge_scores js
      JOIN public.profiles jp ON jp.id = js.judge_id AND jp.system_role = 'JUDGE'
      WHERE js.team_id = t.id
        AND js.round_section IN ('R3_PITCH', 'R3_PERFORMANCE', 'R3_INVESTMENT_DOSSIER')
    ) r3_sc ON TRUE
    WHERE t.status = 'QUALIFIED_R3'
  ),
  portfolio_bounds AS (
    SELECT
      MIN(portfolio_value)::NUMERIC(14, 2) AS p_min,
      MAX(portfolio_value)::NUMERIC(14, 2) AS p_max
    FROM finalist_base
  ),
  scored AS (
    SELECT
      fb.*,
      pb.p_min,
      pb.p_max,
      CASE
        WHEN pb.p_max = pb.p_min THEN 4.00::NUMERIC(4, 2)
        ELSE ROUND(8.0 * (fb.portfolio_value - pb.p_min) / (pb.p_max - pb.p_min), 2)::NUMERIC(4, 2)
      END AS portfolio_bonus
    FROM finalist_base fb
    CROSS JOIN portfolio_bounds pb
  ),
  totals AS (
    SELECT
      sc.*,
      ROUND(sc.judge_dossier_score + sc.portfolio_bonus, 2)::NUMERIC(5, 2) AS investment_strategy_score,
      ROUND(
        sc.round1_score + sc.round2_score + sc.round3_pitch_score +
        (sc.judge_dossier_score + sc.portfolio_bonus) + sc.performance_score,
        2
      )::NUMERIC(6, 2) AS grand_total
    FROM scored sc
  ),
  ranked AS (
    SELECT
      tot.*,
      ROW_NUMBER() OVER (
        ORDER BY
          tot.grand_total DESC,
          tot.portfolio_value DESC,
          tot.round2_score DESC,
          tot.round1_score DESC,
          tot.team_id ASC
      )::INTEGER AS final_rank
    FROM totals tot
  )
  INSERT INTO public.final_results (
    team_id,
    startup_id,
    team_name,
    startup_name,
    domain,
    final_rank,
    round1_score,
    round2_score,
    r2_proto_avg,
    r2_exec_avg,
    round3_pitch_score,
    judge_dossier_score,
    available_ec,
    invested_ec,
    portfolio_value,
    portfolio_bonus,
    investment_strategy_score,
    performance_score,
    assessment_band,
    performance_multiplier,
    grand_total
  )
  SELECT
    team_id,
    startup_id,
    team_name,
    startup_name,
    domain,
    final_rank,
    round1_score,
    round2_score,
    r2_proto_avg,
    r2_exec_avg,
    round3_pitch_score,
    judge_dossier_score,
    available_ec,
    invested_ec,
    portfolio_value,
    portfolio_bonus,
    investment_strategy_score,
    performance_score,
    assessment_band,
    performance_multiplier,
    grand_total
  FROM ranked;

  -- Persist authoritative final_portfolio_value on teams
  UPDATE public.teams t
  SET final_portfolio_value = fr.portfolio_value
  FROM public.final_results fr
  WHERE t.id = fr.team_id;

  SELECT MIN(fr.portfolio_value), MAX(fr.portfolio_value)
  INTO v_p_min, v_p_max
  FROM public.final_results fr;

  -- Assign all 5 PRD awards deterministically
  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'CHAMPION',
    'Equity Wars Champion',
    fr.team_id,
    fr.startup_id,
    fr.team_name,
    fr.startup_name,
    fr.grand_total
  FROM public.final_results fr
  ORDER BY fr.final_rank ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'BEST_STARTUP',
    'Best Startup',
    fr.team_id,
    fr.startup_id,
    fr.team_name,
    fr.startup_name,
    ROUND(fr.round2_score + fr.performance_score, 2)
  FROM public.final_results fr
  ORDER BY (fr.round2_score + fr.performance_score) DESC, fr.grand_total DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'MASTER_INVESTOR',
    'Master Investor',
    fr.team_id,
    fr.startup_id,
    fr.team_name,
    fr.startup_name,
    fr.investment_strategy_score
  FROM public.final_results fr
  ORDER BY fr.investment_strategy_score DESC, fr.portfolio_value DESC, fr.grand_total DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'MOST_INNOVATIVE',
    'Most Innovative Solution',
    fr.team_id,
    fr.startup_id,
    fr.team_name,
    fr.startup_name,
    ROUND(fr.r2_proto_avg + fr.r2_exec_avg + fr.performance_score, 2)
  FROM public.final_results fr
  ORDER BY (fr.r2_proto_avg + fr.r2_exec_avg + fr.performance_score) DESC, fr.grand_total DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'BEST_PITCH',
    'Best Pitch',
    fr.team_id,
    fr.startup_id,
    fr.team_name,
    fr.startup_name,
    fr.round3_pitch_score
  FROM public.final_results fr
  ORDER BY fr.round3_pitch_score DESC, fr.grand_total DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.competition_finalizations (
    actor_user_id,
    finalist_count,
    active_judge_count,
    p_min,
    p_max
  )
  VALUES (
    v_user_id,
    v_finalist_count,
    v_active_judges,
    v_p_min,
    v_p_max
  )
  RETURNING * INTO v_fin;

  RETURN jsonb_build_object(
    'already_finalized', FALSE,
    'finalization_id', v_fin.id,
    'finalist_count', v_fin.finalist_count,
    'active_judge_count', v_fin.active_judge_count,
    'p_min', v_fin.p_min,
    'p_max', v_fin.p_max,
    'finalized_at', v_fin.finalized_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_competition_results() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_competition_results() TO authenticated;

-- 7. Privacy-Preserving Final Leaderboard RPC
CREATE OR REPLACE FUNCTION public.get_final_leaderboard()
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
  v_published BOOLEAN := FALSE;
  v_finalized BOOLEAN := FALSE;
  v_standings JSONB := '[]'::JSONB;
  v_awards JSONB := '[]'::JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  v_published := (v_state.phase = 'RESULTS_PUBLISHED');
  v_finalized := EXISTS (SELECT 1 FROM public.competition_finalizations);

  IF NOT v_published AND v_role IS DISTINCT FROM 'ADMIN' THEN
    RETURN jsonb_build_object(
      'published', FALSE,
      'finalized', FALSE,
      'phase', v_state.phase,
      'standings', '[]'::JSONB,
      'awards', '[]'::JSONB
    );
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'team_id', fr.team_id,
        'startup_id', fr.startup_id,
        'team_name', fr.team_name,
        'startup_name', fr.startup_name,
        'domain', fr.domain,
        'final_rank', fr.final_rank,
        'round1_score', fr.round1_score,
        'round2_score', fr.round2_score,
        'round3_pitch_score', fr.round3_pitch_score,
        'judge_dossier_score', fr.judge_dossier_score,
        'portfolio_value', fr.portfolio_value,
        'portfolio_bonus', fr.portfolio_bonus,
        'investment_strategy_score', fr.investment_strategy_score,
        'performance_score', fr.performance_score,
        'assessment_band', fr.assessment_band,
        'performance_multiplier', fr.performance_multiplier,
        'grand_total', fr.grand_total
      )
      ORDER BY fr.final_rank ASC
    ),
    '[]'::JSONB
  )
  INTO v_standings
  FROM public.final_results fr;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'award_key', ar.award_key,
        'award_title', ar.award_title,
        'team_id', ar.team_id,
        'startup_id', ar.startup_id,
        'team_name', ar.team_name,
        'startup_name', ar.startup_name,
        'metric_value', ar.metric_value
      )
      ORDER BY CASE ar.award_key
        WHEN 'CHAMPION' THEN 1
        WHEN 'BEST_STARTUP' THEN 2
        WHEN 'MASTER_INVESTOR' THEN 3
        WHEN 'MOST_INNOVATIVE' THEN 4
        WHEN 'BEST_PITCH' THEN 5
        ELSE 6
      END
    ),
    '[]'::JSONB
  )
  INTO v_awards
  FROM public.award_results ar;

  RETURN jsonb_build_object(
    'published', v_published,
    'finalized', v_finalized,
    'phase', v_state.phase,
    'standings', v_standings,
    'awards', v_awards
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_final_leaderboard() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_final_leaderboard() TO authenticated;

-- 8. Guard R3_MARKET_FROZEN -> RESULTS_PUBLISHED on competition_finalizations
CREATE OR REPLACE FUNCTION public.transition_event_phase(
  p_target_phase TEXT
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
  v_allowed BOOLEAN := FALSE;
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

  v_allowed := (
    (v_state.phase = 'LOBBY' AND p_target_phase = 'R1_ACTIVE')
    OR (v_state.phase = 'R1_ACTIVE' AND p_target_phase = 'R1_ELIMINATION_LOCKED')
    OR (v_state.phase = 'R1_ELIMINATION_LOCKED' AND p_target_phase = 'R2_BUILD')
    OR (v_state.phase = 'R2_BUILD' AND p_target_phase = 'R2_JUDGING')
    OR (v_state.phase = 'R2_JUDGING' AND p_target_phase = 'R3_ARENA_LIVE')
    OR (v_state.phase = 'R3_ARENA_LIVE' AND p_target_phase = 'R3_MARKET_FROZEN')
    OR (v_state.phase = 'R3_MARKET_FROZEN' AND p_target_phase = 'RESULTS_PUBLISHED')
  );

  IF NOT v_allowed THEN
    RAISE EXCEPTION 'INVALID_TRANSITION' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.phase = 'R1_ELIMINATION_LOCKED' AND p_target_phase = 'R2_BUILD' THEN
    IF NOT EXISTS (SELECT 1 FROM public.r1_finalizations) THEN
      RAISE EXCEPTION 'ROUND_ONE_NOT_FINALIZED' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R2_BUILD' AND p_target_phase = 'R2_JUDGING' THEN
    IF v_state.r2_submission_ends_at IS NULL THEN
      RAISE EXCEPTION 'R2_DEADLINE_NOT_SET' USING ERRCODE = 'P0001';
    END IF;
    IF NOW() < v_state.r2_submission_ends_at THEN
      RAISE EXCEPTION 'R2_SUBMISSION_WINDOW_OPEN' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R2_JUDGING' AND p_target_phase = 'R3_ARENA_LIVE' THEN
    IF NOT EXISTS (SELECT 1 FROM public.r2_finalizations) THEN
      RAISE EXCEPTION 'ROUND_TWO_NOT_FINALIZED' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R3_MARKET_FROZEN' AND p_target_phase = 'RESULTS_PUBLISHED' THEN
    IF NOT EXISTS (SELECT 1 FROM public.competition_finalizations) THEN
      RAISE EXCEPTION 'COMPETITION_RESULTS_NOT_FINALIZED' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  UPDATE public.event_state
  SET
    phase = p_target_phase,
    wallets_frozen = CASE
      WHEN p_target_phase IN ('R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN TRUE
      ELSE wallets_frozen
    END
  WHERE id = 1
  RETURNING * INTO v_state;

  INSERT INTO public.event_state_transitions (
    from_phase,
    to_phase,
    actor_user_id
  )
  VALUES (
    CASE p_target_phase
      WHEN 'R1_ACTIVE' THEN 'LOBBY'
      WHEN 'R1_ELIMINATION_LOCKED' THEN 'R1_ACTIVE'
      WHEN 'R2_BUILD' THEN 'R1_ELIMINATION_LOCKED'
      WHEN 'R2_JUDGING' THEN 'R2_BUILD'
      WHEN 'R3_ARENA_LIVE' THEN 'R2_JUDGING'
      WHEN 'R3_MARKET_FROZEN' THEN 'R3_ARENA_LIVE'
      WHEN 'RESULTS_PUBLISHED' THEN 'R3_MARKET_FROZEN'
    END,
    p_target_phase,
    v_user_id
  );

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'r1_current_turn', v_state.r1_current_turn,
    'turn_ends_at', v_state.turn_ends_at,
    'r2_submission_ends_at', v_state.r2_submission_ends_at,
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
