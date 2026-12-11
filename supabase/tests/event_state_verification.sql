-- =============================================================================
-- VENTRIX — Global Event State Machine Verification (EWE-006)
-- Executes all 26 live database tests inside a rolled-back transaction.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_part UUID := gen_random_uuid();
  v_judge UUID := gen_random_uuid();
  v_admin UUID := gen_random_uuid();
  v_team_b UUID;
  v_startup_b UUID;
  v_snap JSONB;
  v_count INT;
  v_actor UUID;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    (v_part, 'es_part@example.test', '{"full_name":"ES Part"}'::jsonb),
    (v_judge, 'es_judge@example.test', '{"full_name":"ES Judge"}'::jsonb),
    (v_admin, 'es_admin@example.test', '{"full_name":"ES Admin"}'::jsonb);

  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge;
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('ESB01', 'ES Startup Team', 'FinTech')
  RETURNING id INTO v_team_b;

  INSERT INTO public.startups (
    team_id, name, concept_json, pre_money_val,
    max_equity_pct, remaining_equity_pct, min_investment_ec
  )
  VALUES (v_team_b, 'ES Startup', '{}'::jsonb, 10000.00, 20.00, 20.00, 50.00)
  RETURNING id INTO v_startup_b;

  -- 1. Anonymous cannot transition phase
  EXECUTE 'SET LOCAL ROLE anon';
  BEGIN
    PERFORM public.transition_event_phase('R1_ACTIVE');
    RAISE EXCEPTION 'T01 FAIL: anon transitioned phase';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- 2 & 14. Participant cannot transition phase or direct UPDATE event_state
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_part::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    PERFORM public.transition_event_phase('R1_ACTIVE');
    RAISE EXCEPTION 'T02 FAIL: participant transitioned phase';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  BEGIN
    UPDATE public.event_state SET phase = 'R1_ACTIVE' WHERE id = 1;
    RAISE EXCEPTION 'T14 FAIL: participant direct updated event_state';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- 16 & 17. Participant can read safe event snapshot including server_now
  v_snap := public.get_event_snapshot();
  IF (v_snap ->> 'phase') <> 'LOBBY' OR (v_snap ->> 'server_now') IS NULL THEN
    RAISE EXCEPTION 'T16/17 FAIL: invalid snapshot %', v_snap;
  END IF;
  EXECUTE 'RESET ROLE';

  -- 3 & 15. Judge cannot transition phase or direct UPDATE event_state
  PERFORM set_config('request.jwt.claim.sub', v_judge::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    PERFORM public.transition_event_phase('R1_ACTIVE');
    RAISE EXCEPTION 'T03 FAIL: judge transitioned phase';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  BEGIN
    UPDATE public.event_state SET phase = 'R1_ACTIVE' WHERE id = 1;
    RAISE EXCEPTION 'T15 FAIL: judge direct updated event_state';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- Switch to ADMIN
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- 18. R1 turn update outside R1_ACTIVE rejected
  BEGIN
    PERFORM public.set_r1_turn_state(1, NOW() + INTERVAL '90 seconds');
    RAISE EXCEPTION 'T18 FAIL: set_r1_turn_state allowed outside R1_ACTIVE';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TRANSITION%' THEN RAISE; END IF;
  END;

  -- 5. Invalid LOBBY -> R2_BUILD rejected
  BEGIN
    PERFORM public.transition_event_phase('R2_BUILD');
    RAISE EXCEPTION 'T05 FAIL: skipped phase from LOBBY to R2_BUILD';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TRANSITION%' THEN RAISE; END IF;
  END;

  -- 4, 9, 10. Admin can LOBBY -> R1_ACTIVE; audit row written with actor_user_id
  v_snap := public.transition_event_phase('R1_ACTIVE');
  IF (v_snap ->> 'phase') <> 'R1_ACTIVE' THEN
    RAISE EXCEPTION 'T04 FAIL: expected R1_ACTIVE, got %', v_snap;
  END IF;

  SELECT COUNT(*), MAX(actor_user_id::TEXT)::UUID INTO v_count, v_actor
  FROM public.event_state_transitions
  WHERE from_phase = 'LOBBY' AND to_phase = 'R1_ACTIVE';
  IF v_count <> 1 OR v_actor <> v_admin THEN
    RAISE EXCEPTION 'T09/10 FAIL: audit count=%, actor=%', v_count, v_actor;
  END IF;

  -- 8. Duplicate transition to same phase rejected
  BEGIN
    PERFORM public.transition_event_phase('R1_ACTIVE');
    RAISE EXCEPTION 'T08 FAIL: duplicate R1_ACTIVE transition succeeded';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TRANSITION%' THEN RAISE; END IF;
  END;

  -- 7. Backward transition rejected
  BEGIN
    PERFORM public.transition_event_phase('LOBBY');
    RAISE EXCEPTION 'T07 FAIL: backward transition R1_ACTIVE -> LOBBY succeeded';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TRANSITION%' THEN RAISE; END IF;
  END;

  -- 19, 20, 21. R1 turn state validation
  BEGIN
    PERFORM public.set_r1_turn_state(9, NOW() + INTERVAL '90 seconds');
    RAISE EXCEPTION 'T19 FAIL: turn 9 accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TURN%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.set_r1_turn_state(1, NOW() - INTERVAL '5 seconds');
    RAISE EXCEPTION 'T20 FAIL: past deadline accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_DEADLINE%' THEN RAISE; END IF;
  END;

  v_snap := public.set_r1_turn_state(1, NOW() + INTERVAL '90 seconds');
  IF (v_snap ->> 'r1_current_turn')::INT <> 1 THEN
    RAISE EXCEPTION 'T21 FAIL: expected turn 1, got %', v_snap;
  END IF;

  -- 22. Pitch state outside R3_ARENA_LIVE rejected
  BEGIN
    PERFORM public.set_pitch_state(v_startup_b, 'PITCH', NOW() + INTERVAL '4 minutes');
    RAISE EXCEPTION 'T22 FAIL: pitch state allowed in R1_ACTIVE';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TRANSITION%' THEN RAISE; END IF;
  END;

  -- 6. Forward sequence R1_ACTIVE -> R1_ELIMINATION_LOCKED -> R2_BUILD -> R2_JUDGING -> R3_ARENA_LIVE
  PERFORM public.transition_event_phase('R1_ELIMINATION_LOCKED');
  PERFORM public.transition_event_phase('R2_BUILD');
  PERFORM public.transition_event_phase('R2_JUDGING');
  v_snap := public.transition_event_phase('R3_ARENA_LIVE');
  IF (v_snap ->> 'phase') <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'T06 FAIL: expected R3_ARENA_LIVE';
  END IF;

  -- 23, 24, 25, 26. Pitch state validation in R3_ARENA_LIVE
  BEGIN
    PERFORM public.set_pitch_state(v_startup_b, 'INVALID_STAGE', NOW() + INTERVAL '4 minutes');
    RAISE EXCEPTION 'T23 FAIL: invalid pitch stage accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_PITCH_STAGE%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.set_pitch_state(gen_random_uuid(), 'PITCH', NOW() + INTERVAL '4 minutes');
    RAISE EXCEPTION 'T24 FAIL: unknown startup accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%STARTUP_NOT_FOUND%' THEN RAISE; END IF;
  END;

  v_snap := public.set_pitch_state(v_startup_b, 'PITCH', NOW() + INTERVAL '4 minutes');
  IF (v_snap ->> 'pitch_stage') <> 'PITCH' OR (v_snap ->> 'active_pitch_startup_id')::UUID <> v_startup_b THEN
    RAISE EXCEPTION 'T25 FAIL: valid pitch state failed %', v_snap;
  END IF;

  v_snap := public.set_pitch_state(NULL, 'IDLE', NULL);
  IF (v_snap ->> 'pitch_stage') <> 'IDLE' OR (v_snap ->> 'pitch_ends_at') IS NOT NULL THEN
    RAISE EXCEPTION 'T26 FAIL: IDLE did not clear timed pitch state %', v_snap;
  END IF;

  -- 12 & 13. R3_MARKET_FROZEN sets wallets_frozen = TRUE; RESULTS_PUBLISHED keeps it TRUE
  v_snap := public.transition_event_phase('R3_MARKET_FROZEN');
  IF (v_snap ->> 'wallets_frozen')::BOOLEAN IS NOT TRUE THEN
    RAISE EXCEPTION 'T12 FAIL: R3_MARKET_FROZEN did not freeze wallets';
  END IF;

  v_snap := public.transition_event_phase('RESULTS_PUBLISHED');
  IF (v_snap ->> 'wallets_frozen')::BOOLEAN IS NOT TRUE THEN
    RAISE EXCEPTION 'T13 FAIL: RESULTS_PUBLISHED did not keep wallets frozen';
  END IF;

  -- 11. event_state remains exactly 1 row
  EXECUTE 'RESET ROLE';
  SELECT COUNT(*) INTO v_count FROM public.event_state;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'T11 FAIL: event_state row count %', v_count;
  END IF;

  RAISE NOTICE 'ALL_26_EVENT_STATE_TESTS_PASSED';
END $$;

ROLLBACK;
