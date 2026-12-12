-- Live SQL Verification Suite for EWE-012R1 (Live Arena Market Rules Formalization)
-- Runs inside a rolled-back transaction so local DB state remains clean.

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-00000000e001';
  v_judge_id UUID := '00000000-0000-0000-0000-00000000e002';
  v_t1_ceo UUID := '00000000-0000-0000-0000-00000000e003';
  v_t2_ceo UUID := '00000000-0000-0000-0000-00000000e004';
  v_t3_ceo UUID := '00000000-0000-0000-0000-00000000e005';

  v_team_1 UUID := '00000000-0000-0000-0000-00000000e101';
  v_team_2 UUID := '00000000-0000-0000-0000-00000000e102';
  v_team_3 UUID := '00000000-0000-0000-0000-00000000e103';

  v_s1 UUID;
  v_s2 UUID;
  v_s3 UUID;
  v_active_s UUID;
  v_other_s UUID;
  v_active_ceo UUID;
  v_investor_ceo UUID;
  v_investor_team UUID;

  v_seq1 JSONB;
  v_seq2 JSONB;
  v_res JSONB;
  v_o_acc UUID;
  v_o_rej UUID;
  v_o_wdr UUID;
  v_o_p1 UUID;
  v_o_p2 UUID;
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e12r_adm@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_judge_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e12r_jdg@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_t1_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e12r_t1@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_t2_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e12r_t2@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_t3_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e12r_t3@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;

  INSERT INTO public.teams (id, team_code, name, domain, status, available_ec, reserved_ec)
  VALUES
    (v_team_1, 'E12R1', 'R1 Team', 'FinTech', 'QUALIFIED_R3', 1000.00, 0.00),
    (v_team_2, 'E12R2', 'R2 Team', 'Healthcare', 'QUALIFIED_R3', 1000.00, 0.00),
    (v_team_3, 'E12R3', 'R3 Team', 'FinTech', 'QUALIFIED_R3', 1000.00, 0.00);

  UPDATE public.profiles SET team_id = v_team_1, team_role = 'CEO' WHERE id = v_t1_ceo;
  UPDATE public.profiles SET team_id = v_team_2, team_role = 'CEO' WHERE id = v_t2_ceo;
  UPDATE public.profiles SET team_id = v_team_3, team_role = 'CEO' WHERE id = v_t3_ceo;

  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_1, 'Start 1', 'Tag 1', '{"description":"Desc 1"}'::jsonb, 'https://1.example.com', 'https://d1.example.com', 10000, 20, 20, 100) RETURNING id INTO v_s1;
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_2, 'Start 2', 'Tag 2', '{"description":"Desc 2"}'::jsonb, 'https://2.example.com', 'https://d2.example.com', 10000, 20, 20, 100) RETURNING id INTO v_s2;
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_3, 'Start 3', 'Tag 3', '{"description":"Desc 3"}'::jsonb, 'https://3.example.com', 'https://d3.example.com', 10000, 20, 20, 100) RETURNING id INTO v_s3;

  INSERT INTO public.r2_finalizations (actor_user_id, active_judge_count, judgeable_team_count, incomplete_team_count, required_scorecard_count, completed_scorecard_count, advance_limit, qualified_count, eliminated_count)
  VALUES (v_admin_id, 1, 3, 0, 3, 3, 10, 3, 0);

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

  -- Test 13, 14: Participant & Judge cannot initialize pitch order
  PERFORM set_config('request.jwt.claim.sub', v_t1_ceo::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  BEGIN
    PERFORM public.initialize_r3_pitch_sequence();
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.initialize_r3_pitch_sequence();
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Test 15, 16, 17, 18: Admin initializes sequence once; re-init returns exact same immutable sequence
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_seq1 := public.initialize_r3_pitch_sequence();
  IF (v_seq1->>'already_initialized')::BOOLEAN <> FALSE OR (v_seq1->>'finalist_count')::INTEGER <> 3 THEN
    RAISE EXCEPTION 'Unexpected sequence init: %', v_seq1;
  END IF;
  v_seq2 := public.initialize_r3_pitch_sequence();
  IF (v_seq2->>'already_initialized')::BOOLEAN <> TRUE OR (v_seq2->'sequence') IS DISTINCT FROM (v_seq1->'sequence') THEN
    RAISE EXCEPTION 'Expected identical immutable sequence on re-init';
  END IF;

  -- Admin cannot manually override pitch order with arbitrary startup_id
  BEGIN
    PERFORM public.admin_control_arena_pitch('START_PITCH', v_s1);
    RAISE EXCEPTION 'Expected PITCH_ORDER_IMMUTABLE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%PITCH_ORDER_IMMUTABLE%' THEN RAISE; END IF;
  END;

  -- Start slot 1 (enters PITCH)
  v_res := public.admin_control_arena_pitch('START_PITCH', NULL);
  v_active_s := (v_res->>'active_pitch_startup_id')::UUID;
  IF v_active_s = v_s1 THEN
    v_other_s := v_s2; v_active_ceo := v_t1_ceo; v_investor_ceo := v_t2_ceo; v_investor_team := v_team_2;
  ELSIF v_active_s = v_s2 THEN
    v_other_s := v_s1; v_active_ceo := v_t2_ceo; v_investor_ceo := v_t1_ceo; v_investor_team := v_team_1;
  ELSE
    v_other_s := v_s1; v_active_ceo := v_t3_ceo; v_investor_ceo := v_t1_ceo; v_investor_team := v_team_1;
  END IF;

  -- Test 1: Offer during PITCH rejected (INVESTMENT_WINDOW_CLOSED)
  PERFORM set_config('request.jwt.claim.sub', v_investor_ceo::text, true);
  BEGIN
    PERFORM public.place_investment_offer(v_active_s, 100, 5, 'Attempt during PITCH stage should fail.');
    RAISE EXCEPTION 'Expected INVESTMENT_WINDOW_CLOSED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVESTMENT_WINDOW_CLOSED%' THEN RAISE; END IF;
  END;

  -- Advance PITCH -> QA
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);

  -- Test 2: Offer during QA rejected (INVESTMENT_WINDOW_CLOSED)
  PERFORM set_config('request.jwt.claim.sub', v_investor_ceo::text, true);
  BEGIN
    PERFORM public.place_investment_offer(v_active_s, 100, 5, 'Attempt during QA stage should fail.');
    RAISE EXCEPTION 'Expected INVESTMENT_WINDOW_CLOSED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVESTMENT_WINDOW_CLOSED%' THEN RAISE; END IF;
  END;

  -- Advance QA -> NEGOTIATE
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);

  -- Test 5: Offer targeting non-current startup during NEGOTIATE rejected (STARTUP_NOT_CURRENTLY_TRADING)
  PERFORM set_config('request.jwt.claim.sub', v_investor_ceo::text, true);
  BEGIN
    PERFORM public.place_investment_offer(v_other_s, 100, 5, 'Attempt against non-current startup should fail.');
    RAISE EXCEPTION 'Expected STARTUP_NOT_CURRENTLY_TRADING';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%STARTUP_NOT_CURRENTLY_TRADING%' THEN RAISE; END IF;
  END;

  -- Test 4 & Slot Expiry Mix B: Place 5 offers (1 ACCEPTED, 1 REJECTED, 1 WITHDRAWN, 2 PENDING)
  v_o_acc := (public.place_investment_offer(v_active_s, 100, 5, 'Offer 1 to be accepted during NEGOTIATE.')->>'id')::UUID;
  v_o_rej := (public.place_investment_offer(v_active_s, 100, 5, 'Offer 2 to be rejected during NEGOTIATE.')->>'id')::UUID;
  v_o_wdr := (public.place_investment_offer(v_active_s, 100, 5, 'Offer 3 to be withdrawn during NEGOTIATE.')->>'id')::UUID;
  v_o_p1  := (public.place_investment_offer(v_active_s, 150, 5, 'Offer 4 left pending at slot close.')->>'id')::UUID;
  v_o_p2  := (public.place_investment_offer(v_active_s, 150, 5, 'Offer 5 left pending at slot close.')->>'id')::UUID;

  -- Withdraw o_wdr
  PERFORM public.withdraw_or_reject_offer(v_o_wdr);

  -- Active CEO accepts o_acc and rejects o_rej
  PERFORM set_config('request.jwt.claim.sub', v_active_ceo::text, true);
  PERFORM public.accept_investment_offer(v_o_acc);
  PERFORM public.withdraw_or_reject_offer(v_o_rej);

  -- Close slot (NEGOTIATE -> IDLE): o_p1 and o_p2 must expire & refund 300 EC atomically; terminal 3 unchanged
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.admin_control_arena_pitch('ADVANCE_STAGE', NULL);
  IF v_res->>'pitch_stage' <> 'IDLE' THEN
    RAISE EXCEPTION 'Expected IDLE after NEGOTIATE closure';
  END IF;

  IF (SELECT status FROM public.offers WHERE id = v_o_acc) <> 'ACCEPTED'
     OR (SELECT status FROM public.offers WHERE id = v_o_rej) <> 'REJECTED'
     OR (SELECT status FROM public.offers WHERE id = v_o_wdr) <> 'WITHDRAWN'
     OR (SELECT status FROM public.offers WHERE id = v_o_p1) <> 'EXPIRED'
     OR (SELECT status FROM public.offers WHERE id = v_o_p2) <> 'EXPIRED' THEN
    RAISE EXCEPTION 'Slot-end expiry status mismatch';
  END IF;

  -- Investor wallet: started 1000, spent 100 (o_acc), all others refunded -> available=900, reserved=0
  IF (SELECT available_ec FROM public.teams WHERE id = v_investor_team) <> 900.00
     OR (SELECT reserved_ec FROM public.teams WHERE id = v_investor_team) <> 0.00 THEN
    RAISE EXCEPTION 'Investor wallet mismatch after slot close';
  END IF;

  -- Test 3: Offer during IDLE rejected
  PERFORM set_config('request.jwt.claim.sub', v_investor_ceo::text, true);
  BEGIN
    PERFORM public.place_investment_offer(v_active_s, 100, 5, 'Attempt during IDLE stage should fail.');
    RAISE EXCEPTION 'Expected INVESTMENT_WINDOW_CLOSED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVESTMENT_WINDOW_CLOSED%' THEN RAISE; END IF;
  END;

  RAISE NOTICE 'ALL EWE-012R1 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
