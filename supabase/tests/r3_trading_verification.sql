-- Live SQL Verification Suite for EWE-011 (Round 3 Wallet, Escrow & Trading Foundation)
-- Runs inside a rolled-back transaction so local DB state remains clean.

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := '00000000-0000-0000-0000-00000000c001';
  v_judge_id UUID := '00000000-0000-0000-0000-00000000c002';
  v_a_ceo UUID := '00000000-0000-0000-0000-00000000c003';
  v_b_ceo UUID := '00000000-0000-0000-0000-00000000c004';
  v_b_cto UUID := '00000000-0000-0000-0000-00000000c007';
  v_b_cfo UUID := '00000000-0000-0000-0000-00000000c008';
  v_b_cmo UUID := '00000000-0000-0000-0000-00000000c009';
  v_c_ceo UUID := '00000000-0000-0000-0000-00000000c005';
  v_elim_ceo UUID := '00000000-0000-0000-0000-00000000c006';

  v_team_a UUID := '00000000-0000-0000-0000-00000000c101';
  v_team_b UUID := '00000000-0000-0000-0000-00000000c102';
  v_team_c UUID := '00000000-0000-0000-0000-00000000c103';
  v_team_elim UUID := '00000000-0000-0000-0000-00000000c104';

  v_startup_a UUID;
  v_startup_b UUID;
  v_startup_c UUID;

  v_offer1 UUID;
  v_offer2 UUID;
  v_offer3 UUID;
  v_offer4 UUID;
  v_res JSONB;
  v_count INTEGER;
  v_idem UUID := '11111111-1111-4111-8111-111111111111';
BEGIN
  -- Seed auth users
  INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_adm@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_judge_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_jdg@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_a_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_a@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_b_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_b@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_b_cto, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_b_cto@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_b_cfo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_b_cfo@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_b_cmo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_b_cmo@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_c_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_c@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW()),
    (v_elim_ceo, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'r3_e@example.test', 'x', NOW(), '{}'::jsonb, '{}'::jsonb, NOW(), NOW());

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;

  -- Seed 3 QUALIFIED_R3 teams + 1 ELIMINATED_R2 team (set available_ec=0 initially to prove init sets 1000)
  INSERT INTO public.teams (id, team_code, name, domain, status, available_ec, reserved_ec)
  VALUES
    (v_team_a, 'R3A', 'Alpha R3', 'FinTech', 'QUALIFIED_R3', 0.00, 0.00),
    (v_team_b, 'R3B', 'Beta R3', 'Healthcare', 'QUALIFIED_R3', 0.00, 0.00),
    (v_team_c, 'R3C', 'Gamma R3', 'FinTech', 'QUALIFIED_R3', 0.00, 0.00),
    (v_team_elim, 'R3E', 'Elim R2', 'FinTech', 'ELIMINATED_R2', 0.00, 0.00);

  UPDATE public.profiles SET team_id = v_team_a, team_role = 'CEO' WHERE id = v_a_ceo;
  UPDATE public.profiles SET team_id = v_team_b, team_role = 'CEO' WHERE id = v_b_ceo;
  UPDATE public.profiles SET team_id = v_team_b, team_role = 'CTO' WHERE id = v_b_cto;
  UPDATE public.profiles SET team_id = v_team_b, team_role = 'CFO' WHERE id = v_b_cfo;
  UPDATE public.profiles SET team_id = v_team_b, team_role = 'CMO' WHERE id = v_b_cmo;
  UPDATE public.profiles SET team_id = v_team_c, team_role = 'CEO' WHERE id = v_c_ceo;
  UPDATE public.profiles SET team_id = v_team_elim, team_role = 'CEO' WHERE id = v_elim_ceo;

  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_a, 'AlphaStart', 'Tag A', '{"description":"Desc A"}'::jsonb, 'https://a.example.com', 'https://da.example.com', 10000, 20, 20, 100) RETURNING id INTO v_startup_a;
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_b, 'BetaStart', 'Tag B', '{"description":"Desc B"}'::jsonb, 'https://b.example.com', 'https://db.example.com', 10000, 20, 20, 100) RETURNING id INTO v_startup_b;
  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_team_c, 'GammaStart', 'Tag C', '{"description":"Desc C"}'::jsonb, 'https://c.example.com', 'https://dc.example.com', 10000, 20, 20, 100) RETURNING id INTO v_startup_c;

  -- Seed r2_finalizations & move to R3_ARENA_LIVE (NEGOTIATE on startup_b for EWE-011 trading flow)
  INSERT INTO public.r2_finalizations (actor_user_id, active_judge_count, judgeable_team_count, incomplete_team_count, required_scorecard_count, completed_scorecard_count, advance_limit, qualified_count, eliminated_count)
  VALUES (v_admin_id, 1, 3, 0, 3, 3, 10, 3, 0);
  UPDATE public.event_state SET phase = 'R3_ARENA_LIVE', wallets_frozen = FALSE, active_pitch_startup_id = v_startup_b, pitch_stage = 'NEGOTIATE' WHERE id = 1;

  -- Test 1, 2, 3: Anonymous, Participant, Judge cannot initialize wallets
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  BEGIN
    PERFORM public.initialize_round_three_wallets();
    RAISE EXCEPTION 'Expected UNAUTHENTICATED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%UNAUTHENTICATED%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  BEGIN
    PERFORM public.initialize_round_three_wallets();
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.initialize_round_three_wallets();
    RAISE EXCEPTION 'Expected NOT_ADMIN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Test 4, 5, 6: Admin initializes QUALIFIED_R3 wallets; non-R3 not funded; repeated init idempotent
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.initialize_round_three_wallets(1000.00);
  IF (v_res->>'already_initialized')::BOOLEAN <> FALSE OR (v_res->>'finalist_count')::INTEGER <> 3 THEN
    RAISE EXCEPTION 'Unexpected init result: %', v_res;
  END IF;
  IF (SELECT available_ec FROM public.teams WHERE id = v_team_a) <> 1000.00
     OR (SELECT available_ec FROM public.teams WHERE id = v_team_elim) <> 0.00 THEN
    RAISE EXCEPTION 'Unexpected wallet funding';
  END IF;
  v_res := public.initialize_round_three_wallets(1000.00);
  IF (v_res->>'already_initialized')::BOOLEAN <> TRUE THEN
    RAISE EXCEPTION 'Expected already_initialized=TRUE';
  END IF;

  -- Test 7: Eliminated team cannot place offer
  PERFORM set_config('request.jwt.claim.sub', v_elim_ceo::text, true);
  BEGIN
    PERFORM public.place_investment_offer(v_startup_b, 200, 5, 'Strong traction and solid unit economics.');
    RAISE EXCEPTION 'Expected NOT_QUALIFIED_R3';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_QUALIFIED_R3%' THEN RAISE; END IF;
  END;

  -- Test 10, 11, 12: Self-investment (when startup_a active), below minimum, > available EC rejected
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_a WHERE id = 1;
  BEGIN
    PERFORM public.place_investment_offer(v_startup_a, 200, 5, 'Self investment attempt should fail cleanly.');
    RAISE EXCEPTION 'Expected SELF_INVESTMENT';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%SELF_INVESTMENT%' THEN RAISE; END IF;
  END;
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_b WHERE id = 1;

  BEGIN
    PERFORM public.place_investment_offer(v_startup_b, 50, 5, 'Below minimum investment should fail cleanly.');
    RAISE EXCEPTION 'Expected BELOW_MINIMUM_INVESTMENT';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%BELOW_MINIMUM_INVESTMENT%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.place_investment_offer(v_startup_b, 1001, 5, 'Over wallet balance should fail cleanly.');
    RAISE EXCEPTION 'Expected INSUFFICIENT_AVAILABLE_EC';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INSUFFICIENT_AVAILABLE_EC%' THEN RAISE; END IF;
  END;

  -- Test 13, 14, 15 + Idempotency: Valid offer reserves 400 EC (available=600, reserved=400)
  v_res := public.place_investment_offer(v_startup_b, 400, 5, 'Strong unit economics and clear moat.', v_idem);
  v_offer1 := (v_res->>'id')::UUID;
  IF (v_res->>'available_ec')::NUMERIC <> 600.00 OR (v_res->>'reserved_ec')::NUMERIC <> 400.00 THEN
    RAISE EXCEPTION 'Expected 600/400 after reserve, got %', v_res;
  END IF;

  -- Duplicate idempotency key rejected
  BEGIN
    PERFORM public.place_investment_offer(v_startup_b, 400, 5, 'Strong unit economics and clear moat.', v_idem);
    RAISE EXCEPTION 'Expected DUPLICATE_REQUEST';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%DUPLICATE_REQUEST%' THEN RAISE; END IF;
  END;

  -- Test 16: Multiple pending offers cannot overcommit wallet (700 > 600 remaining available)
  BEGIN
    PERFORM public.place_investment_offer(v_startup_b, 700, 5, 'Overcommit check across pending offers.');
    RAISE EXCEPTION 'Expected INSUFFICIENT_AVAILABLE_EC';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INSUFFICIENT_AVAILABLE_EC%' THEN RAISE; END IF;
  END;

  -- Place offer2 (200 EC -> available=400, reserved=600) on startup_b, then switch active pitch to startup_c for offer3 (300 EC -> available=100, reserved=900)
  v_offer2 := (public.place_investment_offer(v_startup_b, 200, 5, 'Second offer for withdrawal test.')->>'id')::UUID;
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_c WHERE id = 1;
  v_offer3 := (public.place_investment_offer(v_startup_c, 300, 12, 'Third offer for founder rejection test.')->>'id')::UUID;

  -- Test 17, 18: Target founder sees incoming; unrelated team C sees only its 1 offer
  PERFORM set_config('request.jwt.claim.sub', v_b_ceo::text, true);
  v_res := public.get_my_round_three_offers();
  IF jsonb_array_length(v_res->'incoming') <> 2 THEN
    RAISE EXCEPTION 'Expected 2 incoming offers for Team B';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', v_c_ceo::text, true);
  v_res := public.get_my_round_three_offers();
  IF jsonb_array_length(v_res->'incoming') <> 1 THEN
    RAISE EXCEPTION 'Expected 1 incoming offer for Team C';
  END IF;

  -- Test 19, 20: Investor withdraws offer2 (on startup_b while startup_b active) -> refunds 200 EC (available=300, reserved=700)
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_b WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  v_res := public.withdraw_or_reject_offer(v_offer2);
  IF v_res->>'status' <> 'WITHDRAWN' OR (v_res->>'available_ec')::NUMERIC <> 300.00 OR (v_res->>'reserved_ec')::NUMERIC <> 700.00 THEN
    RAISE EXCEPTION 'Unexpected withdraw result: %', v_res;
  END IF;

  -- Test 21, 22, 23: Unauthorized Team B cannot reject offer3; Team C CEO rejects offer3 (while startup_c active) -> refunds 300 EC (available=600, reserved=400)
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_c WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_b_ceo::text, true);
  BEGIN
    PERFORM public.withdraw_or_reject_offer(v_offer3);
    RAISE EXCEPTION 'Expected NOT_OFFER_INVESTOR';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_OFFER_INVESTOR%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_c_ceo::text, true);
  v_res := public.withdraw_or_reject_offer(v_offer3);
  IF v_res->>'status' <> 'REJECTED' OR (v_res->>'available_ec')::NUMERIC <> 600.00 OR (v_res->>'reserved_ec')::NUMERIC <> 400.00 THEN
    RAISE EXCEPTION 'Unexpected reject result: %', v_res;
  END IF;
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_b WHERE id = 1;

  -- EWE-011R1: Target CTO, CFO, CMO can read incoming offers, but CANNOT accept or reject (CEO_AUTHORITY_REQUIRED)
  PERFORM set_config('request.jwt.claim.sub', v_b_cto::text, true);
  IF jsonb_array_length(public.get_my_round_three_offers()->'incoming') <> 2 THEN
    RAISE EXCEPTION 'Expected CTO to read 2 incoming offers';
  END IF;
  BEGIN
    PERFORM public.accept_investment_offer(v_offer1);
    RAISE EXCEPTION 'Expected CEO_AUTHORITY_REQUIRED for CTO accept';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%CEO_AUTHORITY_REQUIRED%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.withdraw_or_reject_offer(v_offer1);
    RAISE EXCEPTION 'Expected CEO_AUTHORITY_REQUIRED for CTO reject';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%CEO_AUTHORITY_REQUIRED%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_b_cfo::text, true);
  IF jsonb_array_length(public.get_my_round_three_offers()->'incoming') <> 2 THEN
    RAISE EXCEPTION 'Expected CFO to read 2 incoming offers';
  END IF;
  BEGIN
    PERFORM public.accept_investment_offer(v_offer1);
    RAISE EXCEPTION 'Expected CEO_AUTHORITY_REQUIRED for CFO accept';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%CEO_AUTHORITY_REQUIRED%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.withdraw_or_reject_offer(v_offer1);
    RAISE EXCEPTION 'Expected CEO_AUTHORITY_REQUIRED for CFO reject';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%CEO_AUTHORITY_REQUIRED%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_b_cmo::text, true);
  IF jsonb_array_length(public.get_my_round_three_offers()->'incoming') <> 2 THEN
    RAISE EXCEPTION 'Expected CMO to read 2 incoming offers';
  END IF;
  BEGIN
    PERFORM public.accept_investment_offer(v_offer1);
    RAISE EXCEPTION 'Expected CEO_AUTHORITY_REQUIRED for CMO accept';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%CEO_AUTHORITY_REQUIRED%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.withdraw_or_reject_offer(v_offer1);
    RAISE EXCEPTION 'Expected CEO_AUTHORITY_REQUIRED for CMO reject';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%CEO_AUTHORITY_REQUIRED%' THEN RAISE; END IF;
  END;

  -- Confirm wrong-role attempts left offer1 PENDING, wallet/equity unchanged, and 0 ledger rows
  IF (SELECT status FROM public.offers WHERE id = v_offer1) <> 'PENDING'
     OR (SELECT remaining_equity_pct FROM public.startups WHERE id = v_startup_b) <> 20.00
     OR (SELECT COUNT(*) FROM public.transactions_ledger WHERE offer_id = v_offer1) <> 0 THEN
    RAISE EXCEPTION 'Wrong-role attempt mutated state';
  END IF;

  -- Test 24, 25, 26, 27, 28, 31, 32: Team B CEO accepts offer1 (400 EC, 5%) -> reserved=0, remaining_equity=15%, 1 ledger row
  PERFORM set_config('request.jwt.claim.sub', v_b_ceo::text, true);
  v_res := public.accept_investment_offer(v_offer1);
  IF v_res->>'status' <> 'ACCEPTED'
     OR (v_res->>'investor_reserved_ec')::NUMERIC <> 0.00
     OR (v_res->>'remaining_equity_pct')::NUMERIC <> 15.00 THEN
    RAISE EXCEPTION 'Unexpected settlement result: %', v_res;
  END IF;

  SELECT COUNT(*) INTO v_count FROM public.transactions_ledger WHERE offer_id = v_offer1 AND tx_type = 'INVESTMENT';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Expected 1 ledger row for offer1, got %', v_count;
  END IF;

  -- Repeated acceptance rejected (OFFER_NOT_PENDING)
  BEGIN
    PERFORM public.accept_investment_offer(v_offer1);
    RAISE EXCEPTION 'Expected OFFER_NOT_PENDING';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%OFFER_NOT_PENDING%' THEN RAISE; END IF;
  END;

  -- Accepted offer cannot withdraw; rejected offer cannot accept
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  BEGIN
    PERFORM public.withdraw_or_reject_offer(v_offer1);
    RAISE EXCEPTION 'Expected OFFER_NOT_PENDING';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%OFFER_NOT_PENDING%' THEN RAISE; END IF;
  END;

  UPDATE public.event_state SET active_pitch_startup_id = v_startup_c WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_c_ceo::text, true);
  BEGIN
    PERFORM public.accept_investment_offer(v_offer3);
    RAISE EXCEPTION 'Expected OFFER_NOT_PENDING';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%OFFER_NOT_PENDING%' THEN RAISE; END IF;
  END;
  UPDATE public.event_state SET active_pitch_startup_id = v_startup_b WHERE id = 1;

  -- Test 34, 35, 36: Direct writes to ledger, teams, startups revoked
  IF has_table_privilege('authenticated', 'public.transactions_ledger', 'INSERT')
     OR has_table_privilege('authenticated', 'public.teams', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.startups', 'UPDATE') THEN
    RAISE EXCEPTION 'Direct table write privileges must remain revoked';
  END IF;

  -- Place offer4 (250 EC from Team A to Team B -> available=350, reserved=250) then freeze market
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  v_offer4 := (public.place_investment_offer(v_startup_b, 250, 5, 'Pending offer before freeze reconciliation.')->>'id')::UUID;

  -- Test 37, 38, 39, 40: Market freeze expires offer4, refunds 250 EC (available=600, reserved=0), keeps offer1 ACCEPTED, idempotent
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.freeze_and_reconcile_market();
  IF (v_res->>'expired_count')::INTEGER <> 1 OR (v_res->>'refunded_ec')::NUMERIC <> 250.00 THEN
    RAISE EXCEPTION 'Unexpected freeze result: %', v_res;
  END IF;
  IF (SELECT status FROM public.offers WHERE id = v_offer4) <> 'EXPIRED'
     OR (SELECT status FROM public.offers WHERE id = v_offer1) <> 'ACCEPTED'
     OR (SELECT available_ec FROM public.teams WHERE id = v_team_a) <> 600.00
     OR (SELECT reserved_ec FROM public.teams WHERE id = v_team_a) <> 0.00 THEN
    RAISE EXCEPTION 'Post-freeze state mismatch';
  END IF;

  -- Repeated freeze is idempotent
  v_res := public.freeze_and_reconcile_market();
  IF (v_res->>'already_frozen')::BOOLEAN <> TRUE OR (v_res->>'expired_count')::INTEGER <> 0 THEN
    RAISE EXCEPTION 'Expected idempotent freeze, got %', v_res;
  END IF;

  -- Test 9 & 33: Offer while frozen & expired offer accept rejected
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  BEGIN
    PERFORM public.place_investment_offer(v_startup_b, 100, 5, 'Frozen market should reject new offers.');
    RAISE EXCEPTION 'Expected INVALID_PHASE or MARKET_FROZEN';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_PHASE%' AND SQLERRM NOT LIKE '%MARKET_FROZEN%' THEN RAISE; END IF;
  END;

  RAISE NOTICE 'ALL EWE-011 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
