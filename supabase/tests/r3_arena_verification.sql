-- Live SQL Verification Suite for EWE-012 (Live Investment Arena)
-- Runs inside a rolled-back transaction so local DB state remains clean.

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-00000000d001';
  v_judge_id UUID := '00000000-0000-0000-0000-00000000d002';
  v_part_id UUID := '00000000-0000-0000-0000-00000000d003';

  v_team_1 UUID := '00000000-0000-0000-0000-00000000d101';
  v_team_2 UUID := '00000000-0000-0000-0000-00000000d102';
  v_s1 UUID;
  v_s2 UUID;
  v_res JSONB;
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ar_adm@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_judge_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ar_jdg@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_part_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ar_prt@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;

  INSERT INTO public.teams (id, team_code, name, domain, status)
  VALUES
    (v_team_1, 'AR1', 'Arena Team 1', 'FinTech', 'QUALIFIED_R3'),
    (v_team_2, 'AR2', 'Arena Team 2', 'Healthcare', 'QUALIFIED_R3');

  UPDATE public.profiles SET team_id = v_team_1, team_role = 'CEO' WHERE id = v_part_id;

  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_1, 'ArenaStart 1', 'Tag 1', '{"description":"Desc 1"}'::jsonb, 'https://a1.example.com', 'https://d1.example.com', 10000, 20, 20, 100) RETURNING id INTO v_s1;
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_2, 'ArenaStart 2', 'Tag 2', '{"description":"Desc 2"}'::jsonb, 'https://a2.example.com', 'https://d2.example.com', 10000, 20, 20, 100) RETURNING id INTO v_s2;

  UPDATE public.event_state
  SET phase = 'R3_ARENA_LIVE',
      wallets_frozen = FALSE,
      pitch_stage = 'IDLE',
      active_pitch_startup_id = NULL,
      pitch_started_at = NULL,
      pitch_ends_at = NULL,
      pitch_sequence_position = 0,
      completed_pitch_startup_ids = '{}'::UUID[]
  WHERE id = 1;

  -- Test 1 & 2: Participant and Judge cannot control pitch state
  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  BEGIN
    PERFORM public.admin_control_arena_pitch('START_PITCH', NULL);
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.admin_control_arena_pitch('START_PITCH', NULL);
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Test 3 & 4: Admin cannot ADVANCE_STAGE when IDLE
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);
    RAISE EXCEPTION 'Expected NO_ACTIVE_PITCH';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NO_ACTIVE_PITCH%' THEN RAISE; END IF;
  END;

  -- Start pitch 1 -> PITCH (4 min), slot 1
  v_res := public.admin_control_arena_pitch('START_PITCH', NULL);
  IF v_res->>'pitch_stage' <> 'PITCH'
     OR (v_res->>'pitch_sequence_position')::INTEGER <> 1
     OR (v_res->>'active_pitch_startup_id')::UUID <> v_s1 THEN
    RAISE EXCEPTION 'Unexpected START_PITCH result: %', v_res;
  END IF;

  -- Advance PITCH -> QA (2 min)
  v_res := public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);
  IF v_res->>'pitch_stage' <> 'QA' THEN
    RAISE EXCEPTION 'Expected QA, got %', v_res->>'pitch_stage';
  END IF;

  -- Advance QA -> NEGOTIATE (1 min)
  v_res := public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);
  IF v_res->>'pitch_stage' <> 'NEGOTIATE' THEN
    RAISE EXCEPTION 'Expected NEGOTIATE, got %', v_res->>'pitch_stage';
  END IF;

  -- Advance NEGOTIATE -> IDLE (marks s1 completed)
  v_res := public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);
  IF v_res->>'pitch_stage' <> 'IDLE' OR v_res->>'active_pitch_startup_id' IS NOT NULL THEN
    RAISE EXCEPTION 'Expected IDLE after NEGOTIATE, got %', v_res;
  END IF;

  -- NEXT_PITCH starts s2 in PITCH (slot 2)
  v_res := public.admin_control_arena_pitch('NEXT_PITCH', NULL);
  IF v_res->>'pitch_stage' <> 'PITCH'
     OR (v_res->>'pitch_sequence_position')::INTEGER <> 2
     OR (v_res->>'active_pitch_startup_id')::UUID <> v_s2 THEN
    RAISE EXCEPTION 'Expected s2 at slot 2, got %', v_res;
  END IF;

  -- NEXT_PITCH after last finalist returns to IDLE
  v_res := public.admin_control_arena_pitch('NEXT_PITCH', NULL);
  IF v_res->>'pitch_stage' <> 'IDLE' OR jsonb_array_length(v_res->'completed_pitch_startup_ids') <> 2 THEN
    RAISE EXCEPTION 'Expected IDLE with 2 completed pitches, got %', v_res;
  END IF;

  -- Participant can read authoritative snapshot for reconnect recovery
  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  v_res := public.get_arena_snapshot();
  IF (v_res->>'total_finalists')::INTEGER <> 2 THEN
    RAISE EXCEPTION 'Expected total_finalists=2, got %', v_res->>'total_finalists';
  END IF;

  RAISE NOTICE 'ALL EWE-012 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
