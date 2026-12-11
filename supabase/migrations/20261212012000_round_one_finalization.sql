-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261212012000_round_one_finalization.sql
-- Phase: EWE-008 (Round 1 Elimination, Survival Score & Qualification)
--
-- Scope:
--   - Explicit Round 1 rank column: teams.r1_rank
--   - Immutable finalization audit table: public.r1_finalizations
--   - Hardened SECURITY DEFINER RPC: finalize_round_one()
--   - Hardened SECURITY DEFINER RPC: get_r1_results()
--   - R2_BUILD transition guard in transition_event_phase()
-- =============================================================================

-- 1. Add r1_rank to teams
ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS r1_rank INTEGER CHECK (r1_rank IS NULL OR r1_rank > 0);

-- 2. Immutable Round 1 Finalization Audit Table
CREATE TABLE public.r1_finalizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE RESTRICT,
  entrant_count INTEGER NOT NULL CHECK (entrant_count >= 0),
  survivor_count INTEGER NOT NULL CHECK (survivor_count >= 0),
  bankrupt_count INTEGER NOT NULL CHECK (bankrupt_count >= 0),
  advance_limit INTEGER NOT NULL CHECK (advance_limit > 0),
  qualified_count INTEGER NOT NULL CHECK (qualified_count >= 0),
  eliminated_by_rank_count INTEGER NOT NULL CHECK (eliminated_by_rank_count >= 0),
  finalized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.r1_finalizations ENABLE ROW LEVEL SECURITY;

REVOKE INSERT, UPDATE, DELETE ON public.r1_finalizations FROM anon, authenticated;

CREATE POLICY r1_finalizations_select_admin
  ON public.r1_finalizations
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

-- 3. Protect R1_ELIMINATION_LOCKED -> R2_BUILD until Round 1 is finalized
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

-- 4. Atomic, Set-Based, Idempotent Round 1 Finalization RPC
CREATE OR REPLACE FUNCTION public.finalize_round_one()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_existing public.r1_finalizations%ROWTYPE;
  v_unresolved_count INTEGER;
  v_entrants INTEGER;
  v_survivors INTEGER;
  v_bankrupt INTEGER;
  v_qualified INTEGER;
  v_elim_rank INTEGER;
  v_vmin NUMERIC(14, 2);
  v_vmax NUMERIC(14, 2);
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1 FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  -- Idempotency: return existing finalization summary if already finalized
  SELECT * INTO v_existing
  FROM public.r1_finalizations
  ORDER BY finalized_at ASC
  LIMIT 1;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'alreadyFinalized', TRUE,
      'entrants', v_existing.entrant_count,
      'survivors', v_existing.survivor_count,
      'bankrupt', v_existing.bankrupt_count,
      'advanceLimit', v_existing.advance_limit,
      'qualified', v_existing.qualified_count,
      'eliminatedByRank', v_existing.eliminated_by_rank_count,
      'finalizedAt', v_existing.finalized_at
    );
  END IF;

  IF v_state.phase NOT IN ('R1_ACTIVE', 'R1_ELIMINATION_LOCKED') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.r1_current_turn < 8 THEN
    RAISE EXCEPTION 'ROUND_ONE_INCOMPLETE' USING ERRCODE = 'P0001';
  END IF;

  -- Lock all Round 1 entrant teams in deterministic UUID order
  PERFORM 1 FROM public.teams WHERE status = 'ACTIVE_R1' ORDER BY id ASC FOR UPDATE;

  -- Verify Turn 8 has been resolved for every active Round 1 team
  SELECT COUNT(*)
  INTO v_unresolved_count
  FROM public.teams t
  LEFT JOIN public.r1_submissions s
    ON s.team_id = t.id AND s.turn_number = 8
  WHERE t.status = 'ACTIVE_R1'
    AND s.resolved_at IS NULL;

  IF v_unresolved_count > 0 THEN
    RAISE EXCEPTION 'ROUND_ONE_INCOMPLETE' USING ERRCODE = 'P0001';
  END IF;

  -- Set-based computation of VR1, avg_time_rem_ms, bankruptcy, and survivor rank
  WITH team_metrics AS (
    SELECT
      t.id AS team_id,
      (t.r1_runway <= 0 OR t.r1_stability <= 0) AS is_bankrupt,
      ROUND(
        (t.r1_runway + (t.r1_users::NUMERIC * (t.r1_stability::NUMERIC / 100.0)))
        * (t.r1_equity::NUMERIC / 100.0),
        2
      ) AS vr1,
      COALESCE(
        (
          SELECT ROUND(SUM(COALESCE(s.time_remaining_ms, 0))::NUMERIC / 8.0)::INTEGER
          FROM public.r1_submissions s
          WHERE s.team_id = t.id AND s.turn_number BETWEEN 1 AND 8
        ),
        0
      ) AS avg_time_rem_ms
    FROM public.teams t
    WHERE t.status = 'ACTIVE_R1'
  ),
  ranked_survivors AS (
    SELECT
      tm.team_id,
      tm.vr1,
      tm.avg_time_rem_ms,
      ROW_NUMBER() OVER (
        ORDER BY tm.vr1 DESC, tm.avg_time_rem_ms DESC, tm.team_id ASC
      )::INTEGER AS s_rank
    FROM team_metrics tm
    WHERE NOT tm.is_bankrupt
  )
  SELECT
    (SELECT COUNT(*) FROM team_metrics),
    (SELECT COUNT(*) FROM ranked_survivors),
    (SELECT COUNT(*) FROM team_metrics WHERE is_bankrupt),
    LEAST(v_state.r1_advance_limit, (SELECT COUNT(*)::INTEGER FROM ranked_survivors))
  INTO v_entrants, v_survivors, v_bankrupt, v_qualified;

  v_elim_rank := GREATEST(0, v_survivors - v_qualified);

  -- Compute Vmin and Vmax across qualifiers
  WITH team_metrics AS (
    SELECT
      t.id AS team_id,
      (t.r1_runway <= 0 OR t.r1_stability <= 0) AS is_bankrupt,
      ROUND(
        (t.r1_runway + (t.r1_users::NUMERIC * (t.r1_stability::NUMERIC / 100.0)))
        * (t.r1_equity::NUMERIC / 100.0),
        2
      ) AS vr1,
      COALESCE(
        (
          SELECT ROUND(SUM(COALESCE(s.time_remaining_ms, 0))::NUMERIC / 8.0)::INTEGER
          FROM public.r1_submissions s
          WHERE s.team_id = t.id AND s.turn_number BETWEEN 1 AND 8
        ),
        0
      ) AS avg_time_rem_ms
    FROM public.teams t
    WHERE t.status = 'ACTIVE_R1'
  ),
  ranked_survivors AS (
    SELECT
      tm.team_id,
      tm.vr1,
      ROW_NUMBER() OVER (
        ORDER BY tm.vr1 DESC, tm.avg_time_rem_ms DESC, tm.team_id ASC
      )::INTEGER AS s_rank
    FROM team_metrics tm
    WHERE NOT tm.is_bankrupt
  )
  SELECT MIN(rs.vr1), MAX(rs.vr1)
  INTO v_vmin, v_vmax
  FROM ranked_survivors rs
  WHERE rs.s_rank <= v_qualified;

  -- Persist all Round 1 finalization updates in one set-based statement
  WITH team_metrics AS (
    SELECT
      t.id AS team_id,
      (t.r1_runway <= 0 OR t.r1_stability <= 0) AS is_bankrupt,
      ROUND(
        (t.r1_runway + (t.r1_users::NUMERIC * (t.r1_stability::NUMERIC / 100.0)))
        * (t.r1_equity::NUMERIC / 100.0),
        2
      ) AS vr1,
      COALESCE(
        (
          SELECT ROUND(SUM(COALESCE(s.time_remaining_ms, 0))::NUMERIC / 8.0)::INTEGER
          FROM public.r1_submissions s
          WHERE s.team_id = t.id AND s.turn_number BETWEEN 1 AND 8
        ),
        0
      ) AS avg_time_rem_ms
    FROM public.teams t
    WHERE t.status = 'ACTIVE_R1'
  ),
  ranked_survivors AS (
    SELECT
      tm.team_id,
      ROW_NUMBER() OVER (
        ORDER BY tm.vr1 DESC, tm.avg_time_rem_ms DESC, tm.team_id ASC
      )::INTEGER AS s_rank
    FROM team_metrics tm
    WHERE NOT tm.is_bankrupt
  )
  UPDATE public.teams t
  SET
    r1_survival_score = CASE WHEN tm.is_bankrupt THEN 0.00 ELSE tm.vr1 END,
    r1_avg_time_rem_ms = tm.avg_time_rem_ms,
    r1_rank = rs.s_rank,
    status = CASE
      WHEN tm.is_bankrupt THEN 'ELIMINATED_R1'
      WHEN rs.s_rank <= v_qualified THEN 'QUALIFIED_R2'
      ELSE 'ELIMINATED_R1'
    END,
    r1_normalized_score = CASE
      WHEN tm.is_bankrupt OR rs.s_rank IS NULL OR rs.s_rank > v_qualified THEN 0.00
      WHEN v_vmax = v_vmin THEN 15.00
      ELSE ROUND(10.00 + (10.00 * ((tm.vr1 - v_vmin) / (v_vmax - v_vmin))), 2)
    END
  FROM team_metrics tm
  LEFT JOIN ranked_survivors rs ON rs.team_id = tm.team_id
  WHERE t.id = tm.team_id;

  INSERT INTO public.r1_finalizations (
    actor_user_id,
    entrant_count,
    survivor_count,
    bankrupt_count,
    advance_limit,
    qualified_count,
    eliminated_by_rank_count
  )
  VALUES (
    v_user_id,
    v_entrants,
    v_survivors,
    v_bankrupt,
    v_state.r1_advance_limit,
    v_qualified,
    v_elim_rank
  )
  RETURNING * INTO v_existing;

  RETURN jsonb_build_object(
    'alreadyFinalized', FALSE,
    'entrants', v_existing.entrant_count,
    'survivors', v_existing.survivor_count,
    'bankrupt', v_existing.bankrupt_count,
    'advanceLimit', v_existing.advance_limit,
    'qualified', v_existing.qualified_count,
    'eliminatedByRank', v_existing.eliminated_by_rank_count,
    'finalizedAt', v_existing.finalized_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_round_one() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_round_one() TO authenticated;

-- 5. Safe Round 1 Results & Leaderboard Read RPC
CREATE OR REPLACE FUNCTION public.get_r1_results()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_fin public.r1_finalizations%ROWTYPE;
  v_standings JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_fin
  FROM public.r1_finalizations
  ORDER BY finalized_at ASC
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'finalized', FALSE,
      'summary', NULL,
      'standings', '[]'::jsonb
    );
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'rank', t.r1_rank,
        'teamId', t.id,
        'teamName', t.name,
        'domain', t.domain,
        'status', t.status,
        'survivalScore', t.r1_survival_score,
        'normalizedScore', t.r1_normalized_score,
        'avgTimeRemMs', t.r1_avg_time_rem_ms
      )
      ORDER BY t.r1_rank ASC NULLS LAST, t.r1_survival_score DESC, t.name ASC
    ),
    '[]'::jsonb
  )
  INTO v_standings
  FROM public.teams t;

  RETURN jsonb_build_object(
    'finalized', TRUE,
    'summary', jsonb_build_object(
      'entrants', v_fin.entrant_count,
      'survivors', v_fin.survivor_count,
      'bankrupt', v_fin.bankrupt_count,
      'advanceLimit', v_fin.advance_limit,
      'qualified', v_fin.qualified_count,
      'eliminatedByRank', v_fin.eliminated_by_rank_count,
      'finalizedAt', v_fin.finalized_at
    ),
    'standings', v_standings
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_r1_results() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_r1_results() TO authenticated;
