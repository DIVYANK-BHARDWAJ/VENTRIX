-- Live SQL Verification Suite for EWE-009 & EWE-009R1
-- Runs inside a rolled-back transaction so local DB state remains clean.

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-000000009001';
  v_judge_id UUID := '00000000-0000-0000-0000-000000009002';
  v_q1_ceo_id UUID := '00000000-0000-0000-0000-000000009003';
  v_q1_cto_id UUID := '00000000-0000-0000-0000-000000009004';
  v_e_ceo_id UUID := '00000000-0000-0000-0000-000000009005';
  v_q2_ceo_id UUID := '00000000-0000-0000-0000-000000009006';
  v_q3_ceo_id UUID := '00000000-0000-0000-0000-000000009007';

  v_team_q1 UUID := '00000000-0000-0000-0000-000000009101';
  v_team_q2 UUID := '00000000-0000-0000-0000-000000009102';
  v_team_q3 UUID := '00000000-0000-0000-0000-000000009103';
  v_team_elim UUID := '00000000-0000-0000-0000-000000009104';

  v_res JSONB;
  v_preserved_name TEXT;
  v_startup_id UUID;
  v_count INTEGER;
BEGIN
  -- Seed auth users
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_admin@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_judge_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_judge@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_q1_ceo_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_q1_ceo@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_q1_cto_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_q1_cto@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_e_ceo_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_e_ceo@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_q2_ceo_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_q2_ceo@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_q3_ceo_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r2_q3_ceo@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  -- Seed 3 QUALIFIED_R2 teams (Q1=READY, Q2=INCOMPLETE, Q3=MISSING) + 1 ELIMINATED_R1 team
  INSERT INTO public.teams (id, team_code, name, domain, status)
  VALUES
    (v_team_q1, 'R2Q1', 'Quantum Pulse', 'FinTech', 'QUALIFIED_R2'),
    (v_team_q2, 'R2Q2', 'Solar Mesh', 'Healthcare', 'QUALIFIED_R2'),
    (v_team_q3, 'R2Q3', 'Missing Co', 'FinTech', 'QUALIFIED_R2'),
    (v_team_elim, 'R2E1', 'Fallen Co', 'FinTech', 'ELIMINATED_R1');

  -- Configure profiles
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;
  UPDATE public.profiles SET team_id = v_team_q1, team_role = 'CEO' WHERE id = v_q1_ceo_id;
  UPDATE public.profiles SET team_id = v_team_q1, team_role = 'CTO' WHERE id = v_q1_cto_id;
  UPDATE public.profiles SET team_id = v_team_elim, team_role = 'CEO' WHERE id = v_e_ceo_id;
  UPDATE public.profiles SET team_id = v_team_q2, team_role = 'CEO' WHERE id = v_q2_ceo_id;
  UPDATE public.profiles SET team_id = v_team_q3, team_role = 'CEO' WHERE id = v_q3_ceo_id;

  -- Test A: Transition R2_BUILD -> R2_JUDGING without deadline set rejected (R2_DEADLINE_NOT_SET)
  UPDATE public.event_state SET phase = 'R2_BUILD', r2_submission_ends_at = NULL WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  BEGIN
    PERFORM public.transition_event_phase('R2_JUDGING');
    RAISE EXCEPTION 'Expected R2_DEADLINE_NOT_SET';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%R2_DEADLINE_NOT_SET%' THEN RAISE; END IF;
  END;

  -- Set future deadline
  UPDATE public.event_state SET r2_submission_ends_at = NOW() + INTERVAL '30 minutes' WHERE id = 1;

  -- Test B: Eliminated R1 team cannot submit
  PERFORM set_config('request.jwt.claim.sub', v_e_ceo_id::text, true);
  BEGIN
    PERFORM public.upsert_round_two_startup('ElimCo', 'Tag', 'Desc text here', 'https://demo.example.com', 'https://deck.example.com', 10000, 20, 100);
    RAISE EXCEPTION 'Expected TEAM_NOT_QUALIFIED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%TEAM_NOT_QUALIFIED%' THEN RAISE; END IF;
  END;

  -- Switch to Q1 CEO
  PERFORM set_config('request.jwt.claim.sub', v_q1_ceo_id::text, true);

  -- Test 1: min_investment = 50 and <= target accepted (10000 / 20% -> target 2500.00)
  v_res := public.upsert_round_two_startup(
    'Quantum Pulse AI',
    'Grid balancing intelligence',
    'Real-time grid optimization for renewable microgrids.',
    'https://demo.quantumpulse.example.com',
    'https://deck.quantumpulse.example.com',
    10000,
    20,
    50
  );
  IF (v_res->>'post_money_val')::NUMERIC <> 12500.00 OR (v_res->>'target_investment')::NUMERIC <> 2500.00 THEN
    RAISE EXCEPTION 'Expected 12500.00 / 2500.00';
  END IF;
  v_startup_id := (v_res->>'id')::UUID;

  -- Test 2: min_investment exactly equal to target accepted (2500.00 == 2500.00)
  v_res := public.upsert_round_two_startup(
    'Quantum Pulse AI',
    'Grid balancing intelligence',
    'Real-time grid optimization for renewable microgrids.',
    'https://demo.quantumpulse.example.com',
    'https://deck.quantumpulse.example.com',
    10000,
    20,
    2500
  );
  IF (v_res->>'min_investment_ec')::NUMERIC <> 2500.00 OR v_res->>'readiness_status' <> 'READY' THEN
    RAISE EXCEPTION 'Expected exact target min_investment 2500.00 to be READY';
  END IF;

  -- Test 3: min_investment > target rejected (2500.01 > 2500.00)
  BEGIN
    PERFORM public.upsert_round_two_startup(
      'Quantum Pulse AI',
      'Grid balancing intelligence',
      'Real-time grid optimization for renewable microgrids.',
      'https://demo.quantumpulse.example.com',
      'https://deck.quantumpulse.example.com',
      10000,
      20,
      2500.01
    );
    RAISE EXCEPTION 'Expected MIN_INVESTMENT_EXCEEDS_TARGET';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%MIN_INVESTMENT_EXCEEDS_TARGET%' THEN RAISE; END IF;
  END;

  -- Test 4: Changed pre-money causing min_investment > new target rejected & prior valid state preserved
  -- pre_money=5000, equity=20% -> target=1250.00, while min_investment=2500 -> rejected
  BEGIN
    PERFORM public.upsert_round_two_startup(
      'Quantum Pulse Invalid PreMoney',
      'Grid balancing intelligence',
      'Real-time grid optimization for renewable microgrids.',
      'https://demo.quantumpulse.example.com',
      'https://deck.quantumpulse.example.com',
      5000,
      20,
      2500
    );
    RAISE EXCEPTION 'Expected MIN_INVESTMENT_EXCEEDS_TARGET';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%MIN_INVESTMENT_EXCEEDS_TARGET%' THEN RAISE; END IF;
  END;

  -- Test 5: Changed max equity causing min_investment > new target rejected
  -- pre_money=10000, equity=10% -> target=1111.11, while min_investment=2500 -> rejected
  BEGIN
    PERFORM public.upsert_round_two_startup(
      'Quantum Pulse Invalid Equity',
      'Grid balancing intelligence',
      'Real-time grid optimization for renewable microgrids.',
      'https://demo.quantumpulse.example.com',
      'https://deck.quantumpulse.example.com',
      10000,
      10,
      2500
    );
    RAISE EXCEPTION 'Expected MIN_INVESTMENT_EXCEEDS_TARGET';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%MIN_INVESTMENT_EXCEEDS_TARGET%' THEN RAISE; END IF;
  END;

  -- Test Case 1: target_investment < 50 rejected even at min_investment = 50 (100 / 10% -> target 11.11 < 50)
  BEGIN
    PERFORM public.upsert_round_two_startup(
      'Tiny Target Startup',
      'Grid balancing intelligence',
      'Real-time grid optimization for renewable microgrids.',
      'https://demo.quantumpulse.example.com',
      'https://deck.quantumpulse.example.com',
      100,
      10,
      50
    );
    RAISE EXCEPTION 'Expected MIN_INVESTMENT_EXCEEDS_TARGET';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%MIN_INVESTMENT_EXCEEDS_TARGET%' THEN RAISE; END IF;
  END;

  -- Confirm prior valid startup name is still preserved after rejected updates
  SELECT name INTO v_preserved_name FROM public.startups WHERE id = v_startup_id;
  IF v_preserved_name <> 'Quantum Pulse AI' THEN
    RAISE EXCEPTION 'Expected preserved startup name Quantum Pulse AI, got %', v_preserved_name;
  END IF;

  -- Test 6: READY submission before deadline can be updated by teammate (CTO)
  PERFORM set_config('request.jwt.claim.sub', v_q1_cto_id::text, true);
  v_res := public.upsert_round_two_startup(
    'Quantum Pulse AI Final',
    'Grid balancing v2',
    'Updated real-time grid optimization for renewable microgrids.',
    'https://demo.quantumpulse.example.com/v2',
    'https://deck.quantumpulse.example.com/v2',
    5000,
    10,
    50
  );
  IF v_res->>'readiness_status' <> 'READY' OR (v_res->>'post_money_val')::NUMERIC <> 5555.56 THEN
    RAISE EXCEPTION 'Expected updated READY startup with 5555.56 post_money_val';
  END IF;

  -- Create INCOMPLETE submission for Q2 (missing demo_url & deck_url)
  PERFORM set_config('request.jwt.claim.sub', v_q2_ceo_id::text, true);
  v_res := public.upsert_round_two_startup(
    'Solar Mesh Draft',
    'Incomplete',
    '',
    '',
    '',
    10000,
    20,
    100
  );
  IF v_res->>'readiness_status' <> 'INCOMPLETE' THEN
    RAISE EXCEPTION 'Expected INCOMPLETE readiness for Q2';
  END IF;

  -- Test 10: Transition before deadline rejected
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.transition_event_phase('R2_JUDGING');
    RAISE EXCEPTION 'Expected R2_SUBMISSION_WINDOW_OPEN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%R2_SUBMISSION_WINDOW_OPEN%' THEN RAISE; END IF;
  END;

  -- Test 12, 13, 19: Admin readiness counts missing Q3 as INCOMPLETE; ready + incomplete = qualified (1 + 2 = 3)
  v_res := public.get_round_two_readiness();
  IF (v_res->>'qualified_teams')::INTEGER <> 3
     OR (v_res->>'startups_created')::INTEGER <> 2
     OR (v_res->>'ready_submissions')::INTEGER <> 1
     OR (v_res->>'incomplete_submissions')::INTEGER <> 2 THEN
    RAISE EXCEPTION 'Unexpected readiness counts: %', v_res;
  END IF;

  -- Test 17: Judgeable startups blocked during R2_BUILD
  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.get_round_two_judgeable_startups();
    RAISE EXCEPTION 'Expected ROUND_TWO_JUDGING_NOT_ACTIVE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ROUND_TWO_JUDGING_NOT_ACTIVE%' THEN RAISE; END IF;
  END;

  -- Move deadline into past
  UPDATE public.event_state SET r2_submission_ends_at = NOW() - INTERVAL '1 minute' WHERE id = 1;

  -- Test 7: READY submission after deadline cannot be updated
  PERFORM set_config('request.jwt.claim.sub', v_q1_ceo_id::text, true);
  BEGIN
    PERFORM public.upsert_round_two_startup('Late Edit', 'Tag', 'Desc text here', 'https://demo.example.com', 'https://deck.example.com', 10000, 20, 100);
    RAISE EXCEPTION 'Expected SUBMISSION_DEADLINE_PASSED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%SUBMISSION_DEADLINE_PASSED%' THEN RAISE; END IF;
  END;

  -- Test 8, 9, 11: Admin transitions R2_BUILD -> R2_JUDGING after deadline despite INCOMPLETE (Q2) & MISSING (Q3)
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.transition_event_phase('R2_JUDGING');
  IF v_res->>'phase' <> 'R2_JUDGING' THEN
    RAISE EXCEPTION 'Expected R2_JUDGING';
  END IF;

  -- Test 17b: PARTICIPANT cannot access judgeable startups
  PERFORM set_config('request.jwt.claim.sub', v_q1_ceo_id::text, true);
  BEGIN
    PERFORM public.get_round_two_judgeable_startups();
    RAISE EXCEPTION 'Expected NOT_AUTHORIZED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_AUTHORIZED%' THEN RAISE; END IF;
  END;

  -- Test 14, 15, 16, 18: JUDGE reads judgeable startups in R2_JUDGING -> only Q1 (READY) returned; Q2 & Q3 excluded
  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  v_res := public.get_round_two_judgeable_startups();
  IF (v_res->>'count')::INTEGER <> 1 THEN
    RAISE EXCEPTION 'Expected 1 judgeable startup, got %', v_res->>'count';
  END IF;
  IF v_res->'startups'->0->>'team_id' <> v_team_q1::text THEN
    RAISE EXCEPTION 'Expected only Q1 in judgeable set, got %', v_res;
  END IF;

  SELECT COUNT(*) INTO v_count FROM public.startups WHERE team_id = v_team_q1;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 startup row for Q1';
  END IF;

  RAISE NOTICE 'ALL EWE-009R1 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
