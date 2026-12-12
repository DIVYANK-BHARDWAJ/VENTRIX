-- EWE-013: Admin Control Tower Live SQL Verification
-- Verifies role security, snapshot aggregation, operational walkthrough,
-- failure scenarios, and audit timeline inside a rolled-back transaction.

BEGIN;

DO $$
DECLARE
  v_admin_a UUID := gen_random_uuid();
  v_admin_b UUID := gen_random_uuid();
  v_part_id UUID := gen_random_uuid();
  v_judge_id UUID := gen_random_uuid();
  v_t1 UUID;
  v_t2 UUID;
  v_s1 UUID;
  v_s2 UUID;
  v_snap JSONB;
  v_res JSONB;
BEGIN
  -- 1. Create users: Admin A, Admin B, Participant, Judge
  INSERT INTO auth.users (id, email, raw_user_meta_data, aud, role)
  VALUES
    (v_admin_a, 'ewe013_adm_a@example.test', '{"full_name":"Admin Alpha"}', 'authenticated', 'authenticated'),
    (v_admin_b, 'ewe013_adm_b@example.test', '{"full_name":"Admin Beta"}', 'authenticated', 'authenticated'),
    (v_part_id, 'ewe013_part@example.test', '{"full_name":"Part User"}', 'authenticated', 'authenticated'),
    (v_judge_id, 'ewe013_judge@example.test', '{"full_name":"Judge One"}', 'authenticated', 'authenticated');

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id IN (v_admin_a, v_admin_b);
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;

  -- Clean slate event_state for deterministic test
  DELETE FROM public.r3_pitch_sequence;
  DELETE FROM public.r3_wallet_initializations;
  DELETE FROM public.r2_finalizations;
  DELETE FROM public.r1_finalizations;
  DELETE FROM public.event_state_transitions;
  UPDATE public.event_state
  SET
    phase = 'LOBBY',
    r1_current_turn = 0,
    turn_ends_at = NULL,
    r2_submission_ends_at = NULL,
    active_pitch_startup_id = NULL,
    pitch_stage = 'IDLE',
    pitch_started_at = NULL,
    pitch_ends_at = NULL,
    pitch_sequence_position = 0,
    completed_pitch_startup_ids = '{}'::UUID[],
    wallets_frozen = FALSE,
    r1_advance_limit = 2,
    r2_advance_limit = 2
  WHERE id = 1;

  -- 2. Security: Unauthenticated / Participant / Judge cannot call get_admin_control_tower_snapshot()
  PERFORM set_config('request.jwt.claim.sub', '', true);
  BEGIN
    PERFORM public.get_admin_control_tower_snapshot();
    RAISE EXCEPTION 'Expected UNAUTHENTICATED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%UNAUTHENTICATED%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  BEGIN
    PERFORM public.get_admin_control_tower_snapshot();
    RAISE EXCEPTION 'Expected NOT_ADMIN for PARTICIPANT';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.get_admin_control_tower_snapshot();
    RAISE EXCEPTION 'Expected NOT_ADMIN for JUDGE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- 3. Seed 2 teams
  INSERT INTO public.teams (team_code, name, domain, status)
  VALUES
    ('E13T1', 'E13 Team 1', 'FinTech', 'ACTIVE_R1'),
    ('E13T2', 'E13 Team 2', 'Healthcare', 'ACTIVE_R1');
  SELECT id INTO v_t1 FROM public.teams WHERE team_code = 'E13T1';
  SELECT id INTO v_t2 FROM public.teams WHERE team_code = 'E13T2';

  -- 4. Operational Walkthrough + Failure Scenarios
  PERFORM set_config('request.jwt.claim.sub', v_admin_a::text, true);
  v_snap := public.get_admin_control_tower_snapshot();
  IF v_snap->'phase_status'->>'phase' <> 'LOBBY' THEN
    RAISE EXCEPTION 'Expected LOBBY';
  END IF;

  -- Failure 1: finalize R1 too early
  BEGIN
    PERFORM public.finalize_round_one();
    RAISE EXCEPTION 'Expected INVALID_PHASE finalizing R1 in LOBBY';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_PHASE%' THEN RAISE; END IF;
  END;

  -- LOBBY -> R1_ACTIVE -> Turn 8 resolved -> R1_ELIMINATION_LOCKED
  PERFORM public.transition_event_phase('R1_ACTIVE');
  PERFORM public.set_r1_turn_state(8, NOW() + INTERVAL '10 seconds');
  UPDATE public.event_state SET turn_ends_at = NOW() - INTERVAL '1 second' WHERE id = 1;
  PERFORM public.resolve_r1_turn(8);
  PERFORM public.transition_event_phase('R1_ELIMINATION_LOCKED');

  -- Failure 2: R2 transition before R1 finalization
  BEGIN
    PERFORM public.transition_event_phase('R2_BUILD');
    RAISE EXCEPTION 'Expected ROUND_ONE_NOT_FINALIZED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ROUND_ONE_NOT_FINALIZED%' THEN RAISE; END IF;
  END;

  -- Finalize R1 -> R2_BUILD
  PERFORM public.finalize_round_one();
  PERFORM public.transition_event_phase('R2_BUILD');

  -- Failure 3: R2 judging before deadline
  BEGIN
    PERFORM public.transition_event_phase('R2_JUDGING');
    RAISE EXCEPTION 'Expected R2_DEADLINE_NOT_SET';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%R2_DEADLINE_NOT_SET%' THEN RAISE; END IF;
  END;

  -- Set elapsed deadline + create 2 READY startups
  UPDATE public.event_state SET r2_submission_ends_at = NOW() - INTERVAL '1 minute' WHERE id = 1;
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_t1, 'E13 Startup 1', 'Tag 1', '{"description":"Round 2 startup description 1"}', 'https://demo1.example.com', 'https://deck1.example.com', 10000, 20, 20, 100),
    (v_t2, 'E13 Startup 2', 'Tag 2', '{"description":"Round 2 startup description 2"}', 'https://demo2.example.com', 'https://deck2.example.com', 10000, 20, 20, 100);
  SELECT id INTO v_s1 FROM public.startups WHERE team_id = v_t1;
  SELECT id INTO v_s2 FROM public.startups WHERE team_id = v_t2;

  PERFORM public.transition_event_phase('R2_JUDGING');

  -- Failure 4: finalize R2 with missing judge scores
  BEGIN
    PERFORM public.finalize_round_two();
    RAISE EXCEPTION 'Expected JUDGING_INCOMPLETE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%JUDGING_INCOMPLETE%' THEN RAISE; END IF;
  END;

  -- Failure 5: R3 transition before R2 finalization
  BEGIN
    PERFORM public.transition_event_phase('R3_ARENA_LIVE');
    RAISE EXCEPTION 'Expected ROUND_TWO_NOT_FINALIZED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%ROUND_TWO_NOT_FINALIZED%' THEN RAISE; END IF;
  END;

  -- Judge scores both startups
  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  PERFORM public.submit_round_two_score(v_t1, 8, 4, 4, 4, 4);
  PERFORM public.submit_round_two_score(v_t2, 7, 4, 4, 4, 4);

  -- Admin B finalizes R2 -> R3_ARENA_LIVE
  PERFORM set_config('request.jwt.claim.sub', v_admin_b::text, true);
  PERFORM public.finalize_round_two();
  PERFORM public.transition_event_phase('R3_ARENA_LIVE');

  -- Initialize wallets & pitch order (idempotent)
  PERFORM public.initialize_round_three_wallets();
  PERFORM public.initialize_r3_pitch_sequence();

  -- Start pitch -> Advance to NEGOTIATE -> Freeze market
  PERFORM public.admin_control_arena_pitch('START_PITCH');
  PERFORM public.admin_control_arena_pitch('ADVANCE_STAGE'); -- QA
  PERFORM public.admin_control_arena_pitch('ADVANCE_STAGE'); -- NEGOTIATE

  v_res := public.freeze_and_reconcile_market();
  IF (v_res->>'already_frozen')::BOOLEAN THEN
    RAISE EXCEPTION 'Expected first freeze already_frozen=false';
  END IF;

  -- Failure 8: freeze twice -> idempotent already_frozen=true
  v_res := public.freeze_and_reconcile_market();
  IF NOT (v_res->>'already_frozen')::BOOLEAN THEN
    RAISE EXCEPTION 'Expected second freeze already_frozen=true';
  END IF;

  -- Verify Control Tower snapshot + Audit Timeline
  v_snap := public.get_admin_control_tower_snapshot();
  IF v_snap->'phase_status'->>'phase' <> 'R3_MARKET_FROZEN'
     OR NOT (v_snap->'round_one'->>'finalized')::BOOLEAN
     OR NOT (v_snap->'round_two'->>'finalized')::BOOLEAN
     OR NOT (v_snap->'round_three'->>'wallets_initialized')::BOOLEAN
     OR NOT (v_snap->'round_three'->>'pitch_sequence_initialized')::BOOLEAN
     OR jsonb_array_length(v_snap->'audit_timeline') < 8 THEN
    RAISE EXCEPTION 'Unexpected Control Tower snapshot: %', v_snap;
  END IF;

  RAISE NOTICE 'ALL EWE-013 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
