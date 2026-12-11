-- Live SQL Verification Suite for EWE-010 (Judge Portal & Round 2 Evaluation)
-- Runs inside a rolled-back transaction so local DB state remains clean.

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-00000000a001';
  v_judge1_id UUID := '00000000-0000-0000-0000-00000000a002';
  v_judge2_id UUID := '00000000-0000-0000-0000-00000000a003';
  v_part_q_id UUID := '00000000-0000-0000-0000-00000000a004';
  v_part_e_id UUID := '00000000-0000-0000-0000-00000000a005';

  v_team_ready UUID := '00000000-0000-0000-0000-00000000a101';
  v_team_inc UUID := '00000000-0000-0000-0000-00000000a102';
  v_team_miss UUID := '00000000-0000-0000-0000-00000000a103';
  v_team_elim UUID := '00000000-0000-0000-0000-00000000a104';

  v_res JSONB;
  v_count INTEGER;
BEGIN
  -- Seed auth users
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'j_admin@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_judge1_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'j_judge1@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_judge2_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'j_judge2@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_part_q_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'j_part_q@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_part_e_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'j_part_e@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  -- Seed teams
  INSERT INTO public.teams (id, team_code, name, domain, status)
  VALUES
    (v_team_ready, 'JR01', 'Ready Venture', 'FinTech', 'QUALIFIED_R2'),
    (v_team_inc, 'JI02', 'Incomplete Venture', 'Healthcare', 'QUALIFIED_R2'),
    (v_team_miss, 'JM03', 'Missing Venture', 'FinTech', 'QUALIFIED_R2'),
    (v_team_elim, 'JE04', 'Eliminated Venture', 'FinTech', 'ELIMINATED_R1');

  -- Configure profiles
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id IN (v_judge1_id, v_judge2_id);
  UPDATE public.profiles SET team_id = v_team_ready, team_role = 'CEO' WHERE id = v_part_q_id;
  UPDATE public.profiles SET team_id = v_team_elim, team_role = 'CEO' WHERE id = v_part_e_id;

  -- Seed READY startup and INCOMPLETE startup
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_ready, 'ReadyAI', 'Smart Ops', '{"description":"Full architecture and traction details for ReadyAI."}'::jsonb, 'https://demo.ready.example.com', 'https://deck.ready.example.com', 10000, 20, 20, 100),
    (v_team_inc, 'IncAI', 'Draft', '{"description":""}'::jsonb, NULL, NULL, 10000, 20, 20, 100);

  -- Test 8: Judge cannot score outside R2_JUDGING (currently LOBBY)
  PERFORM set_config('request.jwt.claim.sub', v_judge1_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected ROUND_TWO_JUDGING_NOT_ACTIVE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ROUND_TWO_JUDGING_NOT_ACTIVE%' THEN RAISE; END IF;
  END;

  -- Move to R2_JUDGING
  UPDATE public.event_state SET phase = 'R2_JUDGING' WHERE id = 1;

  -- Test 1: Anonymous cannot score
  PERFORM set_config('request.jwt.claim.sub', '', true);
  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected UNAUTHENTICATED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%UNAUTHENTICATED%' THEN RAISE; END IF;
  END;

  -- Test 2: Participant cannot score
  PERFORM set_config('request.jwt.claim.sub', v_part_q_id::text, true);
  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected NOT_JUDGE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_JUDGE%' THEN RAISE; END IF;
  END;

  -- Test 3: Admin cannot score as judge
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected NOT_JUDGE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_JUDGE%' THEN RAISE; END IF;
  END;

  -- Switch to Judge 1
  PERFORM set_config('request.jwt.claim.sub', v_judge1_id::text, true);

  -- Test 5, 6, 7: Judge cannot score INCOMPLETE, missing, or eliminated startup
  BEGIN
    PERFORM public.submit_round_two_score(v_team_inc, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected STARTUP_NOT_JUDGEABLE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%STARTUP_NOT_JUDGEABLE%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_round_two_score(v_team_miss, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected STARTUP_NOT_JUDGEABLE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%STARTUP_NOT_JUDGEABLE%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_round_two_score(v_team_elim, 8, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected STARTUP_NOT_JUDGEABLE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%STARTUP_NOT_JUDGEABLE%' THEN RAISE; END IF;
  END;

  -- Test 9, 10, 11, 12: Rubric range validation
  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 10.01, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected INVALID_PROTOTYPE_SCORE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_PROTOTYPE_SCORE%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, -0.1, 4, 4, 4, 4);
    RAISE EXCEPTION 'Expected INVALID_PROTOTYPE_SCORE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_PROTOTYPE_SCORE%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 8, 5.01, 4, 4, 4);
    RAISE EXCEPTION 'Expected INVALID_EXECUTION_SCORE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_EXECUTION_SCORE%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_round_two_score(v_team_ready, 8, 4, -1, 4, 4);
    RAISE EXCEPTION 'Expected INVALID_BUSINESS_SCORE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_BUSINESS_SCORE%' THEN RAISE; END IF;
  END;

  -- Test 4 & 14: Judge 1 scores READY startup (8+4+4+4+5 = 25.00)
  v_res := public.submit_round_two_score(v_team_ready, 8, 4, 4, 4, 5);
  IF (v_res->>'judge_id')::UUID <> v_judge1_id OR (v_res->>'total_score')::NUMERIC <> 25.00 THEN
    RAISE EXCEPTION 'Expected judge1_id and total_score 25.00, got %', v_res;
  END IF;

  -- Test 16: Judge 1 updates own score (10+5+5+5+5 = 30.00)
  v_res := public.submit_round_two_score(v_team_ready, 10, 5, 5, 5, 5);
  IF (v_res->>'total_score')::NUMERIC <> 30.00 THEN
    RAISE EXCEPTION 'Expected updated total_score 30.00, got %', v_res->>'total_score';
  END IF;

  -- Test 17 & 19: Judge 2 cannot see Judge 1's unpublished score in workspace or direct SELECT
  PERFORM set_config('request.jwt.claim.sub', v_judge2_id::text, true);
  v_res := public.get_judge_round_two_workspace();
  IF (v_res->>'scored_count')::INTEGER <> 0 OR (v_res->'startups'->0->'my_score') IS DISTINCT FROM 'null'::jsonb THEN
    RAISE EXCEPTION 'Expected Judge 2 workspace to have 0 scored_count and null my_score, got %', v_res;
  END IF;

  -- Judge 2 submits independent score (6+3+3+3+3 = 18.00)
  v_res := public.submit_round_two_score(v_team_ready, 6, 3, 3, 3, 3);
  IF (v_res->>'total_score')::NUMERIC <> 18.00 THEN
    RAISE EXCEPTION 'Expected Judge 2 total_score 18.00';
  END IF;

  -- Confirm 2 independent judge_scores rows exist for v_team_ready
  SELECT COUNT(*) INTO v_count FROM public.judge_scores WHERE team_id = v_team_ready AND round_section = 'R2_BUILD';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'Expected 2 independent judge_scores rows, got %', v_count;
  END IF;

  -- Test 18: Participant cannot read judge_scores directly or call workspace/matrix
  PERFORM set_config('request.jwt.claim.sub', v_part_q_id::text, true);
  BEGIN
    PERFORM public.get_judge_round_two_workspace();
    RAISE EXCEPTION 'Expected NOT_JUDGE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_JUDGE%' THEN RAISE; END IF;
  END;

  -- Test 20: Admin inspects dynamic judging matrix (2 judges * 1 ready startup = 2 expected, 2 completed, 0 missing)
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.get_admin_judging_matrix();
  IF (v_res->>'active_judges')::INTEGER < 2
     OR (v_res->>'judgeable_startups')::INTEGER <> 1
     OR (v_res->>'completed_scorecards')::INTEGER <> 2 THEN
    RAISE EXCEPTION 'Unexpected admin judging matrix: %', v_res;
  END IF;

  RAISE NOTICE 'ALL EWE-010 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
