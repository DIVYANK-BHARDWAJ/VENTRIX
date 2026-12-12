-- EWE-014R1: Formalize exact award tie-break ORDER BY clauses (DEC-038 / OQ-030)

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
    team_id, startup_id, team_name, startup_name, domain, final_rank,
    round1_score, round2_score, r2_proto_avg, r2_exec_avg, round3_pitch_score,
    judge_dossier_score, available_ec, invested_ec, portfolio_value, portfolio_bonus,
    investment_strategy_score, performance_score, assessment_band, performance_multiplier, grand_total
  )
  SELECT
    team_id, startup_id, team_name, startup_name, domain, final_rank,
    round1_score, round2_score, r2_proto_avg, r2_exec_avg, round3_pitch_score,
    judge_dossier_score, available_ec, invested_ec, portfolio_value, portfolio_bonus,
    investment_strategy_score, performance_score, assessment_band, performance_multiplier, grand_total
  FROM ranked;

  UPDATE public.teams t
  SET final_portfolio_value = fr.portfolio_value
  FROM public.final_results fr
  WHERE t.id = fr.team_id;

  SELECT MIN(fr.portfolio_value), MAX(fr.portfolio_value)
  INTO v_p_min, v_p_max
  FROM public.final_results fr;

  -- Approved DEC-038 Award Tie-Break Hierarchies (1 winner per award)
  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'CHAMPION', 'Equity Wars Champion', fr.team_id, fr.startup_id, fr.team_name, fr.startup_name, fr.grand_total
  FROM public.final_results fr
  ORDER BY fr.grand_total DESC, fr.portfolio_value DESC, fr.round2_score DESC, fr.round1_score DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'BEST_STARTUP', 'Best Startup', fr.team_id, fr.startup_id, fr.team_name, fr.startup_name, ROUND(fr.round2_score + fr.performance_score, 2)
  FROM public.final_results fr
  ORDER BY (fr.round2_score + fr.performance_score) DESC, fr.performance_score DESC, fr.round2_score DESC, fr.grand_total DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'MASTER_INVESTOR', 'Master Investor', fr.team_id, fr.startup_id, fr.team_name, fr.startup_name, fr.investment_strategy_score
  FROM public.final_results fr
  ORDER BY fr.investment_strategy_score DESC, fr.portfolio_value DESC, fr.portfolio_bonus DESC, fr.grand_total DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'MOST_INNOVATIVE', 'Most Innovative Solution', fr.team_id, fr.startup_id, fr.team_name, fr.startup_name, ROUND(fr.r2_proto_avg + fr.r2_exec_avg + fr.performance_score, 2)
  FROM public.final_results fr
  ORDER BY (fr.r2_proto_avg + fr.r2_exec_avg + fr.performance_score) DESC, fr.r2_proto_avg DESC, fr.r2_exec_avg DESC, fr.performance_score DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.award_results (award_key, award_title, team_id, startup_id, team_name, startup_name, metric_value)
  SELECT
    'BEST_PITCH', 'Best Pitch', fr.team_id, fr.startup_id, fr.team_name, fr.startup_name, fr.round3_pitch_score
  FROM public.final_results fr
  ORDER BY fr.round3_pitch_score DESC, fr.grand_total DESC, fr.round2_score DESC, fr.team_id ASC
  LIMIT 1;

  INSERT INTO public.competition_finalizations (
    actor_user_id, finalist_count, active_judge_count, p_min, p_max
  )
  VALUES (
    v_user_id, v_finalist_count, v_active_judges, v_p_min, v_p_max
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
