-- EWE-013: Admin Control Tower Authoritative Snapshot RPC
-- Single-call, N+1-free server aggregation of competition phase, team counts,
-- Round 1/2/3 readiness & finalization, judging progress, market health, and audit timeline.

CREATE OR REPLACE FUNCTION public.get_admin_control_tower_snapshot()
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
  v_active_startup_name TEXT;
  v_r1_fin public.r1_finalizations%ROWTYPE;
  v_r1_finalized BOOLEAN := FALSE;
  v_r2_fin public.r2_finalizations%ROWTYPE;
  v_r2_finalized BOOLEAN := FALSE;
  v_r3_wal public.r3_wallet_initializations%ROWTYPE;
  v_wallets_init BOOLEAN := FALSE;
  v_pitch_seq_count INTEGER := 0;
  v_pitch_seq_at TIMESTAMPTZ;

  v_total_teams INTEGER := 0;
  v_active_r1 INTEGER := 0;
  v_qualified_r2 INTEGER := 0;
  v_eliminated_r1 INTEGER := 0;
  v_qualified_r3 INTEGER := 0;
  v_eliminated_r2 INTEGER := 0;
  v_total_available_ec NUMERIC(14, 2) := 0.00;
  v_total_reserved_ec NUMERIC(14, 2) := 0.00;

  v_r2_qualified_live INTEGER := 0;
  v_r2_startups_created INTEGER := 0;
  v_r2_ready_live INTEGER := 0;
  v_r2_incomplete_live INTEGER := 0;

  v_active_judges INTEGER := 0;
  v_completed_scorecards INTEGER := 0;
  v_required_scorecards INTEGER := 0;

  v_pending_offers INTEGER := 0;
  v_accepted_offers INTEGER := 0;
  v_expired_offers INTEGER := 0;

  v_audit_json JSONB := '[]'::JSONB;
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

  IF v_state.active_pitch_startup_id IS NOT NULL THEN
    SELECT s.name
    INTO v_active_startup_name
    FROM public.startups s
    WHERE s.id = v_state.active_pitch_startup_id;
  END IF;

  -- Aggregate team counts and EC wallet totals in one scan
  SELECT
    COUNT(*)::INTEGER,
    COUNT(*) FILTER (WHERE t.status = 'ACTIVE_R1')::INTEGER,
    COUNT(*) FILTER (WHERE t.status = 'QUALIFIED_R2')::INTEGER,
    COUNT(*) FILTER (WHERE t.status = 'ELIMINATED_R1')::INTEGER,
    COUNT(*) FILTER (WHERE t.status = 'QUALIFIED_R3')::INTEGER,
    COUNT(*) FILTER (WHERE t.status = 'ELIMINATED_R2')::INTEGER,
    COALESCE(SUM(t.available_ec) FILTER (WHERE t.status = 'QUALIFIED_R3'), 0.00)::NUMERIC(14, 2),
    COALESCE(SUM(t.reserved_ec) FILTER (WHERE t.status = 'QUALIFIED_R3'), 0.00)::NUMERIC(14, 2)
  INTO
    v_total_teams,
    v_active_r1,
    v_qualified_r2,
    v_eliminated_r1,
    v_qualified_r3,
    v_eliminated_r2,
    v_total_available_ec,
    v_total_reserved_ec
  FROM public.teams t;

  -- Round 1 finalization snapshot
  SELECT *
  INTO v_r1_fin
  FROM public.r1_finalizations
  ORDER BY finalized_at DESC
  LIMIT 1;
  v_r1_finalized := FOUND;

  -- Round 2 finalization snapshot
  SELECT *
  INTO v_r2_fin
  FROM public.r2_finalizations
  ORDER BY finalized_at DESC
  LIMIT 1;
  v_r2_finalized := FOUND;

  -- Active judge count
  SELECT COUNT(*)::INTEGER
  INTO v_active_judges
  FROM public.profiles p
  WHERE p.system_role = 'JUDGE';

  -- Round 2 readiness & judging counts (pre-finalization live vs post-finalization)
  IF v_r2_finalized THEN
    v_r2_qualified_live := v_r2_fin.judgeable_team_count + v_r2_fin.incomplete_team_count;
    SELECT COUNT(s.id)::INTEGER
    INTO v_r2_startups_created
    FROM public.teams t
    JOIN public.startups s ON s.team_id = t.id
    WHERE t.status IN ('QUALIFIED_R2', 'QUALIFIED_R3', 'ELIMINATED_R2');
    v_r2_ready_live := v_r2_fin.judgeable_team_count;
    v_r2_incomplete_live := v_r2_fin.incomplete_team_count;
    v_required_scorecards := v_r2_fin.required_scorecard_count;
    v_completed_scorecards := v_r2_fin.completed_scorecard_count;
  ELSE
    WITH r2_teams AS (
      SELECT
        t.id AS team_id,
        s.id AS startup_id,
        CASE
          WHEN s.id IS NOT NULL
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
          THEN TRUE
          ELSE FALSE
        END AS is_ready
      FROM public.teams t
      LEFT JOIN public.startups s ON s.team_id = t.id
      WHERE t.status = 'QUALIFIED_R2'
    )
    SELECT
      COUNT(*)::INTEGER,
      COUNT(rt.startup_id)::INTEGER,
      COUNT(*) FILTER (WHERE rt.is_ready)::INTEGER,
      COUNT(*) FILTER (WHERE NOT rt.is_ready)::INTEGER,
      (
        SELECT COUNT(*)::INTEGER
        FROM public.judge_scores js
        JOIN public.profiles jp ON jp.id = js.judge_id AND jp.system_role = 'JUDGE'
        JOIN r2_teams rj ON rj.team_id = js.team_id AND rj.is_ready
      )
    INTO
      v_r2_qualified_live,
      v_r2_startups_created,
      v_r2_ready_live,
      v_r2_incomplete_live,
      v_completed_scorecards
    FROM r2_teams rt;

    v_required_scorecards := v_active_judges * v_r2_ready_live;
  END IF;

  -- Round 3 initialization & pitch order
  SELECT *
  INTO v_r3_wal
  FROM public.r3_wallet_initializations
  ORDER BY initialized_at DESC
  LIMIT 1;
  v_wallets_init := FOUND;

  SELECT COUNT(*)::INTEGER, MIN(seq.generated_at)
  INTO v_pitch_seq_count, v_pitch_seq_at
  FROM public.r3_pitch_sequence seq;

  -- Round 3 offer counts
  SELECT
    COUNT(*) FILTER (WHERE o.status = 'PENDING')::INTEGER,
    COUNT(*) FILTER (WHERE o.status = 'ACCEPTED')::INTEGER,
    COUNT(*) FILTER (WHERE o.status = 'EXPIRED')::INTEGER
  INTO
    v_pending_offers,
    v_accepted_offers,
    v_expired_offers
  FROM public.offers o;

  -- Unified safe audit timeline (most recent 30 events)
  WITH events AS (
    SELECT
      est.id::TEXT AS id,
      'PHASE_TRANSITION'::TEXT AS event_type,
      ('Phase ' || est.from_phase || ' -> ' || est.to_phase)::TEXT AS summary,
      est.actor_user_id,
      COALESCE(NULLIF(TRIM(p.full_name), ''), p.system_role, 'Admin')::TEXT AS actor_label,
      est.created_at AS occurred_at
    FROM public.event_state_transitions est
    LEFT JOIN public.profiles p ON p.id = est.actor_user_id

    UNION ALL

    SELECT
      rf.id::TEXT AS id,
      'R1_FINALIZED'::TEXT AS event_type,
      (
        'Round 1 finalized: ' || rf.qualified_count || ' qualified, ' ||
        rf.bankrupt_count || ' bankrupt'
      )::TEXT AS summary,
      rf.actor_user_id,
      COALESCE(NULLIF(TRIM(p.full_name), ''), p.system_role, 'Admin')::TEXT AS actor_label,
      rf.finalized_at AS occurred_at
    FROM public.r1_finalizations rf
    LEFT JOIN public.profiles p ON p.id = rf.actor_user_id

    UNION ALL

    SELECT
      r2f.id::TEXT AS id,
      'R2_FINALIZED'::TEXT AS event_type,
      (
        'Round 2 finalized: ' || r2f.qualified_count || ' finalists, ' ||
        r2f.eliminated_count || ' eliminated'
      )::TEXT AS summary,
      r2f.actor_user_id,
      COALESCE(NULLIF(TRIM(p.full_name), ''), p.system_role, 'Admin')::TEXT AS actor_label,
      r2f.finalized_at AS occurred_at
    FROM public.r2_finalizations r2f
    LEFT JOIN public.profiles p ON p.id = r2f.actor_user_id

    UNION ALL

    SELECT
      rw.id::TEXT AS id,
      'R3_WALLETS_INITIALIZED'::TEXT AS event_type,
      (
        'Initialized ' || rw.finalist_count || ' finalist wallet(s) at ' ||
        rw.wallet_amount_ec || ' EC'
      )::TEXT AS summary,
      rw.actor_user_id,
      COALESCE(NULLIF(TRIM(p.full_name), ''), p.system_role, 'Admin')::TEXT AS actor_label,
      rw.initialized_at AS occurred_at
    FROM public.r3_wallet_initializations rw
    LEFT JOIN public.profiles p ON p.id = rw.actor_user_id

    UNION ALL

    SELECT
      ('pitch-seq:' || MIN(seq.generated_at)::TEXT)::TEXT AS id,
      'R3_PITCH_SEQUENCE_INITIALIZED'::TEXT AS event_type,
      ('Initialized deterministic pitch order for ' || COUNT(*) || ' finalist(s)')::TEXT AS summary,
      NULL::UUID AS actor_user_id,
      'Admin / Deterministic Seed'::TEXT AS actor_label,
      MIN(seq.generated_at) AS occurred_at
    FROM public.r3_pitch_sequence seq
    HAVING COUNT(*) > 0
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', e.id,
        'event_type', e.event_type,
        'summary', e.summary,
        'actor_user_id', e.actor_user_id,
        'actor_label', e.actor_label,
        'occurred_at', e.occurred_at
      )
      ORDER BY e.occurred_at DESC
    ),
    '[]'::JSONB
  )
  INTO v_audit_json
  FROM (
    SELECT *
    FROM events
    ORDER BY occurred_at DESC
    LIMIT 30
  ) e;

  RETURN jsonb_build_object(
    'phase_status', jsonb_build_object(
      'phase', v_state.phase,
      'wallets_frozen', v_state.wallets_frozen,
      'server_now', NOW(),
      'updated_at', v_state.updated_at,
      'r1_advance_limit', v_state.r1_advance_limit,
      'r2_advance_limit', v_state.r2_advance_limit
    ),
    'team_counts', jsonb_build_object(
      'total_teams', v_total_teams,
      'active_r1', v_active_r1,
      'qualified_r2', v_qualified_r2,
      'eliminated_r1', v_eliminated_r1,
      'qualified_r3', v_qualified_r3,
      'eliminated_r2', v_eliminated_r2
    ),
    'round_one', jsonb_build_object(
      'current_turn', v_state.r1_current_turn,
      'turn_ends_at', v_state.turn_ends_at,
      'finalized', v_r1_finalized,
      'finalized_at', CASE WHEN v_r1_finalized THEN v_r1_fin.finalized_at ELSE NULL END,
      'entrants', CASE WHEN v_r1_finalized THEN v_r1_fin.entrant_count ELSE v_total_teams END,
      'survivors', CASE WHEN v_r1_finalized THEN v_r1_fin.survivor_count ELSE 0 END,
      'bankrupt', CASE WHEN v_r1_finalized THEN v_r1_fin.bankrupt_count ELSE 0 END,
      'qualified', CASE WHEN v_r1_finalized THEN v_r1_fin.qualified_count ELSE 0 END,
      'eliminated_by_rank', CASE WHEN v_r1_finalized THEN v_r1_fin.eliminated_by_rank_count ELSE 0 END,
      'advance_limit', v_state.r1_advance_limit
    ),
    'round_two', jsonb_build_object(
      'deadline', v_state.r2_submission_ends_at,
      'qualified_teams', v_r2_qualified_live,
      'startups_created', v_r2_startups_created,
      'ready_submissions', v_r2_ready_live,
      'incomplete_submissions', v_r2_incomplete_live,
      'finalized', v_r2_finalized,
      'finalized_at', CASE WHEN v_r2_finalized THEN v_r2_fin.finalized_at ELSE NULL END,
      'qualified_r3', CASE WHEN v_r2_finalized THEN v_r2_fin.qualified_count ELSE v_qualified_r3 END
    ),
    'judging', jsonb_build_object(
      'active_judges', CASE WHEN v_r2_finalized THEN v_r2_fin.active_judge_count ELSE v_active_judges END,
      'judgeable_startups', v_r2_ready_live,
      'required_scorecards', v_required_scorecards,
      'completed_scorecards', v_completed_scorecards
    ),
    'round_three', jsonb_build_object(
      'qualified_r3', v_qualified_r3,
      'wallets_initialized', v_wallets_init,
      'wallets_initialized_at', CASE WHEN v_wallets_init THEN v_r3_wal.initialized_at ELSE NULL END,
      'wallet_amount_ec', CASE WHEN v_wallets_init THEN v_r3_wal.wallet_amount_ec ELSE 0.00 END,
      'wallet_total_funding_ec', CASE WHEN v_wallets_init THEN (v_r3_wal.wallet_amount_ec * v_r3_wal.finalist_count) ELSE 0.00 END,
      'pitch_sequence_initialized', (v_pitch_seq_count > 0),
      'pitch_sequence_initialized_at', v_pitch_seq_at,
      'pitch_sequence_count', v_pitch_seq_count,
      'pitch_position', v_state.pitch_sequence_position,
      'active_startup_id', v_state.active_pitch_startup_id,
      'active_startup_name', v_active_startup_name,
      'pitch_stage', v_state.pitch_stage,
      'pitch_started_at', v_state.pitch_started_at,
      'pitch_ends_at', v_state.pitch_ends_at,
      'completed_pitches', COALESCE(array_length(v_state.completed_pitch_startup_ids, 1), 0),
      'market', jsonb_build_object(
        'pending_offers', v_pending_offers,
        'accepted_offers', v_accepted_offers,
        'expired_offers', v_expired_offers,
        'total_available_ec', v_total_available_ec,
        'total_reserved_ec', v_total_reserved_ec,
        'market_frozen', v_state.wallets_frozen
      )
    ),
    'audit_timeline', v_audit_json
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_admin_control_tower_snapshot() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_admin_control_tower_snapshot() TO authenticated;
