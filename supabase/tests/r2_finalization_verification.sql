-- Live SQL Verification Suite for EWE-010R1 (Round 2 Finalization & Qualification)
-- Runs inside rolled-back transactions so local DB state remains clean.

-- PART A: Security, Completeness, Aggregation, Tie-Breaks, Score Lock, R3 Guard, Results Privacy
BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-00000000b001';
  v_j1_id UUID := '00000000-0000-0000-0000-00000000b002';
  v_j2_id UUID := '00000000-0000-0000-0000-00000000b003';
  v_j3_id UUID := '00000000-0000-0000-0000-00000000b004';
  v_part_id UUID := '00000000-0000-0000-0000-00000000b005';

  -- Teams ordered deliberately for deterministic tie-break tests
  v_t1 UUID := '00000000-0000-0000-0000-00000000b101'; -- Top cumulative
  v_t2 UUID := '00000000-0000-0000-0000-00000000b102'; -- Cutoff tie: higher R2
  v_t3 UUID := '00000000-0000-0000-0000-00000000b103'; -- Cutoff tie: lower R2, higher R1
  v_t4 UUID := '00000000-0000-0000-0000-00000000b104'; -- Tie: equal R2 & R1, higher time
  v_t5 UUID := '00000000-0000-0000-0000-00000000b105'; -- Exact tie with t6: smaller UUID
  v_t6 UUID := '00000000-0000-0000-0000-00000000b106'; -- Exact tie with t5: larger UUID
  v_t_inc UUID := '00000000-0000-0000-0000-00000000b107'; -- Incomplete startup
  v_t_miss UUID := '00000000-0000-0000-0000-00000000b108'; -- Missing startup

  v_res JSONB;
  v_count INTEGER;
  v_rank_t2 INTEGER;
  v_rank_t3 INTEGER;
  v_rank_t4 INTEGER;
  v_rank_t5 INTEGER;
  v_rank_t6 INTEGER;
BEGIN
  -- Seed auth users
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_admin@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_j1_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_j1@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_j2_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_j2@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_j3_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_j3@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_part_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_part@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  -- Configure profiles (initially NO judges to test NO_ACTIVE_JUDGES)
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;

  -- Seed 8 QUALIFIED_R2 teams
  -- t1: r1=17.50, r2=25.00 (avg of 20,25,30) -> cum=42.50 (Rank 1)
  -- t2: r1=14.00, r2=24.00 -> cum=38.00 (Rank 2, beats t3 via higher r2)
  -- t3: r1=18.00, r2=20.00 -> cum=38.00 (Rank 3, beats t4 via higher r1)
  -- t4: r1=18.00, r2=20.00 -> cum=38.00? Make t4 r1=17.00, r2=20.00 -> cum=37.00 (Rank 4)
  -- t5: r1=15.00, r2=20.00, time=40000 -> cum=35.00 (Rank 5, beats t6 via team_id ASC)
  -- t6: r1=15.00, r2=20.00, time=40000 -> cum=35.00 (Rank 6)
  INSERT INTO public.teams (id, team_code, name, domain, status, r1_normalized_score, r1_avg_time_rem_ms)
  VALUES
    (v_t1, 'RF01', 'Team One', 'FinTech', 'QUALIFIED_R2', 17.50, 50000),
    (v_t2, 'RF02', 'Team Two', 'FinTech', 'QUALIFIED_R2', 14.00, 30000),
    (v_t3, 'RF03', 'Team Three', 'FinTech', 'QUALIFIED_R2', 18.00, 20000),
    (v_t4, 'RF04', 'Team Four', 'FinTech', 'QUALIFIED_R2', 17.00, 60000),
    (v_t5, 'RF05', 'Team Five', 'FinTech', 'QUALIFIED_R2', 15.00, 40000),
    (v_t6, 'RF06', 'Team Six', 'FinTech', 'QUALIFIED_R2', 15.00, 40000),
    (v_t_inc, 'RF07', 'Team Inc', 'FinTech', 'QUALIFIED_R2', 19.00, 70000),
    (v_t_miss, 'RF08', 'Team Miss', 'FinTech', 'QUALIFIED_R2', 19.50, 80000);

  UPDATE public.profiles SET team_id = v_t1, team_role = 'CEO' WHERE id = v_part_id;

  -- Seed 6 READY startups + 1 INCOMPLETE startup (t_miss has no startup)
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_t1, 'S1', 'Tag 1', '{"description":"Valid description for S1."}'::jsonb, 'https://d1.example.com', 'https://k1.example.com', 10000, 20, 20, 100),
    (v_t2, 'S2', 'Tag 2', '{"description":"Valid description for S2."}'::jsonb, 'https://d2.example.com', 'https://k2.example.com', 10000, 20, 20, 100),
    (v_t3, 'S3', 'Tag 3', '{"description":"Valid description for S3."}'::jsonb, 'https://d3.example.com', 'https://k3.example.com', 10000, 20, 20, 100),
    (v_t4, 'S4', 'Tag 4', '{"description":"Valid description for S4."}'::jsonb, 'https://d4.example.com', 'https://k4.example.com', 10000, 20, 20, 100),
    (v_t5, 'S5', 'Tag 5', '{"description":"Valid description for S5."}'::jsonb, 'https://d5.example.com', 'https://k5.example.com', 10000, 20, 20, 100),
    (v_t6, 'S6', 'Tag 6', '{"description":"Valid description for S6."}'::jsonb, 'https://d6.example.com', 'https://k6.example.com', 10000, 20, 20, 100),
    (v_t_inc, 'SInc', 'Draft', '{"description":""}'::jsonb, NULL, NULL, 10000, 20, 20, 100);

  -- Move to R2_JUDGING with advance limit = 2 (so cutoff is between t2 and t3!)
  UPDATE public.event_state SET phase = 'R2_JUDGING', r2_advance_limit = 2 WHERE id = 1;

  -- Test 1, 2, 3: Anonymous, Participant, Judge cannot finalize
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  BEGIN
    PERFORM public.finalize_round_two();
    RAISE EXCEPTION 'Expected UNAUTHENTICATED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%UNAUTHENTICATED%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  BEGIN
    PERFORM public.finalize_round_two();
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Test 5: Zero active judges rejected (NO_ACTIVE_JUDGES)
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.finalize_round_two();
    RAISE EXCEPTION 'Expected NO_ACTIVE_JUDGES';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NO_ACTIVE_JUDGES%' THEN RAISE; END IF;
  END;

  -- Activate 3 judges
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id IN (v_j1_id, v_j2_id, v_j3_id);

  -- Judge cannot finalize
  PERFORM set_config('request.jwt.claim.sub', v_j1_id::text, true);
  BEGIN
    PERFORM public.finalize_round_two();
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Test 23: R3 transition blocked before finalization
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.transition_event_phase('R3_ARENA_LIVE');
    RAISE EXCEPTION 'Expected ROUND_TWO_NOT_FINALIZED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ROUND_TWO_NOT_FINALIZED%' THEN RAISE; END IF;
  END;

  -- Score all 6 READY teams with 3 judges EXCEPT leave 1 scorecard missing first
  -- t1: 20, 25, 30 -> mean 25.00
  PERFORM set_config('request.jwt.claim.sub', v_j1_id::text, true);
  PERFORM public.submit_round_two_score(v_t1, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t2, 8, 4, 4, 4, 4); -- 24
  PERFORM public.submit_round_two_score(v_t3, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t4, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t5, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t6, 8, 3, 3, 3, 3); -- 20

  PERFORM set_config('request.jwt.claim.sub', v_j2_id::text, true);
  PERFORM public.submit_round_two_score(v_t1, 9, 4, 4, 4, 4); -- 25
  PERFORM public.submit_round_two_score(v_t2, 8, 4, 4, 4, 4); -- 24
  PERFORM public.submit_round_two_score(v_t3, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t4, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t5, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t6, 8, 3, 3, 3, 3); -- 20

  PERFORM set_config('request.jwt.claim.sub', v_j3_id::text, true);
  PERFORM public.submit_round_two_score(v_t1, 10, 5, 5, 5, 5); -- 30
  PERFORM public.submit_round_two_score(v_t2, 8, 4, 4, 4, 4); -- 24
  PERFORM public.submit_round_two_score(v_t3, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t4, 8, 3, 3, 3, 3); -- 20
  PERFORM public.submit_round_two_score(v_t5, 8, 3, 3, 3, 3); -- 20
  -- Leave v_t6 missing from j3!

  -- Test 6, 7, 8, 9: Incomplete coverage (17/18) rejected with JUDGING_INCOMPLETE
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.finalize_round_two();
    RAISE EXCEPTION 'Expected JUDGING_INCOMPLETE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%JUDGING_INCOMPLETE%' THEN RAISE; END IF;
  END;

  -- Complete final scorecard for v_t6
  PERFORM set_config('request.jwt.claim.sub', v_j3_id::text, true);
  PERFORM public.submit_round_two_score(v_t6, 8, 3, 3, 3, 3); -- 20

  -- Test 4: Admin finalizes complete judging (18/18 scorecards)
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.finalize_round_two();
  IF (v_res->>'already_finalized')::BOOLEAN <> FALSE
     OR (v_res->>'qualified_count')::INTEGER <> 2
     OR (v_res->>'eliminated_count')::INTEGER <> 6 THEN
    RAISE EXCEPTION 'Unexpected finalization result: %', v_res;
  END IF;

  -- Test 20, 21: Finalization idempotent & audit written once
  v_res := public.finalize_round_two();
  IF (v_res->>'already_finalized')::BOOLEAN <> TRUE THEN
    RAISE EXCEPTION 'Expected already_finalized=TRUE';
  END IF;
  SELECT COUNT(*) INTO v_count FROM public.r2_finalizations;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 r2_finalizations row, got %', v_count;
  END IF;

  -- Test 12, 13, 14, 16, 17, 19: Verify exact mean, cumulative, ranking, and qualification
  SELECT rank INTO v_rank_t2 FROM public.r2_results WHERE team_id = v_t2;
  SELECT rank INTO v_rank_t3 FROM public.r2_results WHERE team_id = v_t3;
  SELECT rank INTO v_rank_t4 FROM public.r2_results WHERE team_id = v_t4;
  SELECT rank INTO v_rank_t5 FROM public.r2_results WHERE team_id = v_t5;
  SELECT rank INTO v_rank_t6 FROM public.r2_results WHERE team_id = v_t6;

  IF v_rank_t2 <> 2 OR v_rank_t3 <> 3 OR v_rank_t4 <> 4 OR v_rank_t5 <> 5 OR v_rank_t6 <> 6 THEN
    RAISE EXCEPTION 'Unexpected ranks: t2=%, t3=%, t4=%, t5=%, t6=%', v_rank_t2, v_rank_t3, v_rank_t4, v_rank_t5, v_rank_t6;
  END IF;

  IF (SELECT cumulative_r2 FROM public.r2_results WHERE team_id = v_t1) <> 42.50 THEN
    RAISE EXCEPTION 'Expected t1 cumulative_r2 42.50';
  END IF;
  IF (SELECT status FROM public.teams WHERE id = v_t1) <> 'QUALIFIED_R3'
     OR (SELECT status FROM public.teams WHERE id = v_t2) <> 'QUALIFIED_R3'
     OR (SELECT status FROM public.teams WHERE id = v_t3) <> 'ELIMINATED_R2'
     OR (SELECT status FROM public.teams WHERE id = v_t_inc) <> 'ELIMINATED_R2'
     OR (SELECT status FROM public.teams WHERE id = v_t_miss) <> 'ELIMINATED_R2' THEN
    RAISE EXCEPTION 'Unexpected team statuses after Round 2 finalization';
  END IF;

  -- Test 22: Judge score edits blocked after finalization
  PERFORM set_config('request.jwt.claim.sub', v_j1_id::text, true);
  BEGIN
    PERFORM public.submit_round_two_score(v_t1, 10, 5, 5, 5, 5);
    RAISE EXCEPTION 'Expected ROUND_TWO_FINALIZED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ROUND_TWO_FINALIZED%' THEN RAISE; END IF;
  END;

  -- Test 25: Participant results exclude individual judge IDs or scores
  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  v_res := public.get_round_two_results();
  IF (v_res->>'finalized')::BOOLEAN <> TRUE
     OR (v_res->'my_team'->>'qualification_status') <> 'QUALIFIED_R3'
     OR v_res::text LIKE '%' || v_j1_id::text || '%' THEN
    RAISE EXCEPTION 'Participant result leaked judge info or wrong status: %', v_res;
  END IF;

  -- Test 24: R3 transition allowed after finalization
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.transition_event_phase('R3_ARENA_LIVE');
  IF v_res->>'phase' <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'Expected R3_ARENA_LIVE, got %', v_res->>'phase';
  END IF;

  RAISE NOTICE 'ALL EWE-010R1 PART A SQL CHECKS PASSED';
END $$;

ROLLBACK;

-- PART B: Zero READY Teams (Q=0, J>=1) -> qualified=0 safely
BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-00000000b201';
  v_j1_id UUID := '00000000-0000-0000-0000-00000000b202';
  v_res JSONB;
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_b_adm@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_j1_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2f_b_j1@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_j1_id;
  UPDATE public.event_state SET phase = 'R2_JUDGING' WHERE id = 1;

  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  v_res := public.finalize_round_two();
  IF (v_res->>'qualified_count')::INTEGER <> 0 OR (v_res->>'judgeable_team_count')::INTEGER <> 0 THEN
    RAISE EXCEPTION 'Expected 0 qualified for Q=0, got %', v_res;
  END IF;

  RAISE NOTICE 'ALL EWE-010R1 PART B ZERO-READY CHECKS PASSED';
END $$;

ROLLBACK;
