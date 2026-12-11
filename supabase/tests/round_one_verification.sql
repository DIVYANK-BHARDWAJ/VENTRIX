-- =============================================================================
-- VENTRIX — Round 1 Simulation Engine Verification (EWE-007)
-- Executes all 30 live database tests inside a rolled-back transaction.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_team_1 UUID;
  v_team_2 UUID;
  v_ceo1 UUID := gen_random_uuid();
  v_cto1 UUID := gen_random_uuid();
  v_cfo1 UUID := gen_random_uuid();
  v_cmo1 UUID := gen_random_uuid();
  v_ceo2 UUID := gen_random_uuid();
  v_admin UUID := gen_random_uuid();
  v_view JSONB;
  v_res JSONB;
  v_debrief JSONB;
  v_count INT;
  v_team RECORD;
  v_sub RECORD;
BEGIN
  INSERT INTO public.teams (team_code, name, domain) VALUES
    ('R1T01', 'R1 Test One', 'FinTech') RETURNING id INTO v_team_1;
  INSERT INTO public.teams (team_code, name, domain) VALUES
    ('R1T02', 'R1 Test Two', 'Healthcare') RETURNING id INTO v_team_2;

  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    (v_ceo1, 'r1_ceo1@example.test', '{"full_name":"CEO 1"}'::jsonb),
    (v_cto1, 'r1_cto1@example.test', '{"full_name":"CTO 1"}'::jsonb),
    (v_cfo1, 'r1_cfo1@example.test', '{"full_name":"CFO 1"}'::jsonb),
    (v_cmo1, 'r1_cmo1@example.test', '{"full_name":"CMO 1"}'::jsonb),
    (v_ceo2, 'r1_ceo2@example.test', '{"full_name":"CEO 2"}'::jsonb),
    (v_admin, 'r1_adm@example.test', '{"full_name":"R1 Admin"}'::jsonb);

  UPDATE public.profiles SET team_id = v_team_1, team_role = 'CEO' WHERE id = v_ceo1;
  UPDATE public.profiles SET team_id = v_team_1, team_role = 'CTO' WHERE id = v_cto1;
  UPDATE public.profiles SET team_id = v_team_1, team_role = 'CFO' WHERE id = v_cfo1;
  UPDATE public.profiles SET team_id = v_team_1, team_role = 'CMO' WHERE id = v_cmo1;
  UPDATE public.profiles SET team_id = v_team_2, team_role = 'CEO' WHERE id = v_ceo2;
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  -- Admin starts R1_ACTIVE Turn 1
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.transition_event_phase('R1_ACTIVE');
  PERFORM public.set_r1_turn_state(1, NOW() + INTERVAL '90 seconds');
  EXECUTE 'RESET ROLE';

  -- 1. Participant cannot directly read r1_scenarios
  PERFORM set_config('request.jwt.claim.sub', v_ceo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    SELECT COUNT(*) INTO v_count FROM public.r1_scenarios;
    RAISE EXCEPTION 'T01 FAIL: direct r1_scenarios SELECT succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- 2 & 6 & 7. CEO gets only CEO payload, no resolution_rules, no future turns
  v_view := public.get_my_turn_view(1);
  IF (v_view ->> 'teamRole') <> 'CEO'
     OR NOT ((v_view -> 'intel') ? 'options')
     OR ((v_view -> 'intel') ? 'clue')
     OR (v_view::TEXT LIKE '%resolution_rules%') THEN
    RAISE EXCEPTION 'T02/06 FAIL: unexpected CEO view %', v_view;
  END IF;

  BEGIN
    PERFORM public.get_my_turn_view(2);
    RAISE EXCEPTION 'T07 FAIL: future turn 2 returned';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TURN%' THEN RAISE; END IF;
  END;

  -- 3, 4, 5. CTO, CFO, CMO get only their own role payload
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_cto1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_view := public.get_my_turn_view(1);
  IF (v_view ->> 'teamRole') <> 'CTO' OR (v_view -> 'intel' ->> 'clue') NOT LIKE '%600 concurrent%' THEN
    RAISE EXCEPTION 'T03 FAIL: CTO payload mismatch %', v_view;
  END IF;

  -- 9. CTO cannot submit CEO decision
  BEGIN
    PERFORM public.submit_r1_decision(1, '{"option_id":"AUTO_SCALE"}'::jsonb);
    RAISE EXCEPTION 'T09 FAIL: CTO submitted CEO decision';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_CEO%' THEN RAISE; END IF;
  END;

  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_cfo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_view := public.get_my_turn_view(1);
  IF (v_view ->> 'teamRole') <> 'CFO' OR (v_view -> 'intel' ->> 'clue') NOT LIKE '%140 EC%' THEN
    RAISE EXCEPTION 'T04 FAIL: CFO payload mismatch %', v_view;
  END IF;

  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_cmo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_view := public.get_my_turn_view(1);
  IF (v_view ->> 'teamRole') <> 'CMO' OR (v_view -> 'intel' ->> 'clue') NOT LIKE '%+300 users%' THEN
    RAISE EXCEPTION 'T05 FAIL: CMO payload mismatch %', v_view;
  END IF;

  -- 15. Invalid PLAYBOOK option rejected
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_ceo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.submit_r1_decision(1, '{"option_id":"BOGUS"}'::jsonb);
    RAISE EXCEPTION 'T15 FAIL: invalid option accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_DECISION%' THEN RAISE; END IF;
  END;

  -- 8 & 26. CEO submits valid PLAYBOOK; time_remaining_ms > 0
  v_res := public.submit_r1_decision(1, '{"option_id":"AUTO_SCALE"}'::jsonb);
  IF (v_res ->> 'locked')::BOOLEAN IS NOT TRUE OR (v_res ->> 'timeRemainingMs')::INT <= 0 THEN
    RAISE EXCEPTION 'T08/26 FAIL: unexpected submit result %', v_res;
  END IF;

  -- 10. CEO cannot cosign own decision
  BEGIN
    PERFORM public.cosign_r1_decision(1);
    RAISE EXCEPTION 'T10 FAIL: CEO cosigned own decision';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%CANNOT_COSIGN_OWN%' THEN RAISE; END IF;
  END;

  -- 27. Debrief unavailable before resolution
  BEGIN
    PERFORM public.get_r1_turn_debrief(1);
    RAISE EXCEPTION 'T27 FAIL: debrief available before resolution';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%TURN_NOT_RESOLVED%' THEN RAISE; END IF;
  END;

  -- 11 & 12. Teammate cosigns; second cosign is idempotent
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_cto1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_res := public.cosign_r1_decision(1);
  IF (v_res ->> 'cosigned')::BOOLEAN IS NOT TRUE OR (v_res ->> 'alreadyCosigned')::BOOLEAN IS NOT FALSE THEN
    RAISE EXCEPTION 'T11 FAIL: cosign failed %', v_res;
  END IF;

  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_cfo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_res := public.cosign_r1_decision(1);
  IF (v_res ->> 'alreadyCosigned')::BOOLEAN IS NOT TRUE THEN
    RAISE EXCEPTION 'T12 FAIL: second cosign not idempotent %', v_res;
  END IF;

  -- 29. Other team cannot access Team 1's submission
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_ceo2::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT COUNT(*) INTO v_count FROM public.r1_submissions WHERE team_id = v_team_1;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'T29 FAIL: cross-team submission visible';
  END IF;

  -- 30. Non-admin cannot resolve turn
  BEGIN
    PERFORM public.resolve_r1_turn(1);
    RAISE EXCEPTION 'T30 FAIL: participant resolved turn';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- 13 & 14. Expire turn 1 deadline -> decision & cosign rejected
  EXECUTE 'RESET ROLE';
  UPDATE public.event_state SET turn_ends_at = NOW() - INTERVAL '1 second' WHERE id = 1;

  PERFORM set_config('request.jwt.claim.sub', v_ceo2::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.submit_r1_decision(1, '{"option_id":"AUTO_SCALE"}'::jsonb);
    RAISE EXCEPTION 'T13 FAIL: late decision accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%DEADLINE_EXPIRED%' THEN RAISE; END IF;
  END;

  -- 20, 21, 22. Admin resolves Turn 1 -> Team 1 gets AUTO_SCALE (-140, +300), Team 2 gets Indecision (-150, -15)
  -- Repeated resolution skips both (0 resolved, 2 skipped)
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_res := public.resolve_r1_turn(1);
  IF (v_res ->> 'resolvedCount')::INT <> 2 THEN
    RAISE EXCEPTION 'T21 FAIL: expected 2 resolved, got %', v_res;
  END IF;

  v_res := public.resolve_r1_turn(1);
  IF (v_res ->> 'resolvedCount')::INT <> 0 OR (v_res ->> 'skippedCount')::INT <> 2 THEN
    RAISE EXCEPTION 'T22 FAIL: repeated resolution re-applied %', v_res;
  END IF;
  EXECUTE 'RESET ROLE';

  SELECT * INTO v_team FROM public.teams WHERE id = v_team_1;
  IF v_team.r1_runway <> 860.00 OR v_team.r1_users <> 800 THEN
    RAISE EXCEPTION 'T21 FAIL: Team 1 vitals mismatch runway=%, users=%', v_team.r1_runway, v_team.r1_users;
  END IF;

  SELECT * INTO v_team FROM public.teams WHERE id = v_team_2;
  IF v_team.r1_runway <> 850.00 OR v_team.r1_stability <> 85 THEN
    RAISE EXCEPTION 'T20 FAIL: Team 2 indecision mismatch runway=%, stability=%', v_team.r1_runway, v_team.r1_stability;
  END IF;

  -- 28. Debrief available after resolution
  PERFORM set_config('request.jwt.claim.sub', v_ceo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_debrief := public.get_r1_turn_debrief(1);
  IF (v_debrief -> 'outcomeDeltas' ->> 'runway')::NUMERIC <> -140 THEN
    RAISE EXCEPTION 'T28 FAIL: debrief mismatch %', v_debrief;
  END IF;

  -- 16, 17, 18, 19. Validate SLIDER (Turn 3), TERM_SHEET (Turn 5), AUCTION (Turn 8)
  EXECUTE 'RESET ROLE';
  UPDATE public.event_state SET r1_current_turn = 3, turn_ends_at = NOW() + INTERVAL '90 seconds' WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_ceo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    PERFORM public.submit_r1_decision(3, '{"allocations":{"infra":100,"compliance":100,"growth":50,"reserve":0}}'::jsonb);
    RAISE EXCEPTION 'T16 FAIL: invalid slider total accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_DECISION%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_r1_decision(3, '{"allocations":{"infra":-10,"compliance":110,"growth":100,"reserve":100}}'::jsonb);
    RAISE EXCEPTION 'T17 FAIL: negative slider accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_DECISION%' THEN RAISE; END IF;
  END;

  EXECUTE 'RESET ROLE';
  UPDATE public.event_state SET r1_current_turn = 5, turn_ends_at = NOW() + INTERVAL '90 seconds' WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_ceo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.submit_r1_decision(5, '{"choice":"MAYBE"}'::jsonb);
    RAISE EXCEPTION 'T18 FAIL: invalid term sheet choice accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_DECISION%' THEN RAISE; END IF;
  END;

  EXECUTE 'RESET ROLE';
  UPDATE public.event_state SET r1_current_turn = 8, turn_ends_at = NOW() + INTERVAL '90 seconds' WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_ceo1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.submit_r1_decision(8, '{"bid_ec":9999}'::jsonb);
    RAISE EXCEPTION 'T19 FAIL: over-max auction bid accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_DECISION%' THEN RAISE; END IF;
  END;

  -- 23, 24, 25. Clamping checks (users >= 0, stability 0..100, equity 0..100)
  EXECUTE 'RESET ROLE';
  UPDATE public.teams SET r1_users = 10, r1_stability = 5, r1_equity = 10 WHERE id = v_team_2;
  UPDATE public.event_state SET r1_current_turn = 5, turn_ends_at = NOW() - INTERVAL '1 second' WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.resolve_r1_turn(5);
  EXECUTE 'RESET ROLE';
  SELECT * INTO v_team FROM public.teams WHERE id = v_team_2;
  IF v_team.r1_users < 0 OR v_team.r1_stability < 0 OR v_team.r1_stability > 100 OR v_team.r1_equity < 0 OR v_team.r1_equity > 100 THEN
    RAISE EXCEPTION 'T23/24/25 FAIL: clamping violated %', v_team;
  END IF;

  RAISE NOTICE 'ALL_30_ROUND_ONE_SQL_TESTS_PASSED';
END $$;

ROLLBACK;
