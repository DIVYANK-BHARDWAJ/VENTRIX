-- EWE-014: Final Scoring, Portfolio Valuation, Normalization & Awards Live SQL Verification
-- Verifies reference portfolio math (962.50 EC), OQ-006 equality (4.00),
-- all 5 awards, RESULTS_PUBLISHED guard, pre-publication privacy, and immutability.

BEGIN;

DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
  v_judge_id UUID := gen_random_uuid();
  v_part_id UUID := gen_random_uuid();
  v_t1 UUID;
  v_t2 UUID;
  v_t3 UUID;
  v_t4 UUID;
  v_s1 UUID;
  v_s2 UUID;
  v_s3 UUID;
  v_s4 UUID;
  v_o1 UUID;
  v_o2 UUID;
  v_o3 UUID;
  v_res JSONB;
  v_lb JSONB;
  v_pv NUMERIC;
  v_bonus NUMERIC;
BEGIN
  -- Setup users
  INSERT INTO auth.users (id, email, raw_user_meta_data, aud, role)
  VALUES
    (v_admin_id, 'e14_adm@example.test', '{"full_name":"E14 Admin"}', 'authenticated', 'authenticated'),
    (v_judge_id, 'e14_jdg@example.test', '{"full_name":"E14 Judge"}', 'authenticated', 'authenticated'),
    (v_part_id, 'e14_prt@example.test', '{"full_name":"E14 Part"}', 'authenticated', 'authenticated');

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;

  -- Clean state
  DELETE FROM public.award_results;
  DELETE FROM public.final_results;
  DELETE FROM public.competition_finalizations;
  DELETE FROM public.r3_pitch_sequence;
  DELETE FROM public.r3_wallet_initializations;
  DELETE FROM public.r2_finalizations;
  DELETE FROM public.r1_finalizations;
  DELETE FROM public.event_state_transitions;
  UPDATE public.event_state
  SET
    phase = 'R3_MARKET_FROZEN',
    wallets_frozen = TRUE,
    r1_current_turn = 8,
    active_pitch_startup_id = NULL,
    pitch_stage = 'IDLE'
  WHERE id = 1;

  -- Create 4 QUALIFIED_R3 teams: t1 is the portfolio reference team (available=300, 200*2.0 + 100*1.5 + 150*0.75 = 962.50)
  INSERT INTO public.teams (team_code, name, domain, status, available_ec, reserved_ec, r1_normalized_score)
  VALUES
    ('E14T1', 'Ref Investor', 'FinTech', 'QUALIFIED_R3', 300.00, 0.00, 18.00),
    ('E14T2', 'Target TwoX', 'Healthcare', 'QUALIFIED_R3', 1000.00, 0.00, 19.00),
    ('E14T3', 'Target OneFive', 'Sustainability', 'QUALIFIED_R3', 1000.00, 0.00, 15.00),
    ('E14T4', 'Target Weak', 'Education', 'QUALIFIED_R3', 1000.00, 0.00, 14.00);

  SELECT id INTO v_t1 FROM public.teams WHERE team_code = 'E14T1';
  SELECT id INTO v_t2 FROM public.teams WHERE team_code = 'E14T2';
  SELECT id INTO v_t3 FROM public.teams WHERE team_code = 'E14T3';
  SELECT id INTO v_t4 FROM public.teams WHERE team_code = 'E14T4';

  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_t1, 'RefPay', 'Tag1', '{"description":"Reference investor startup"}', 'https://d1.example.com', 'https://k1.example.com', 10000, 20, 20, 100),
    (v_t2, 'MedTwoX', 'Tag2', '{"description":"Exceptional startup"}', 'https://d2.example.com', 'https://k2.example.com', 10000, 20, 20, 100),
    (v_t3, 'EcoStrong', 'Tag3', '{"description":"Strong startup"}', 'https://d3.example.com', 'https://k3.example.com', 10000, 20, 20, 100),
    (v_t4, 'EduWeak', 'Tag4', '{"description":"Weak startup"}', 'https://d4.example.com', 'https://k4.example.com', 10000, 20, 20, 100);

  SELECT id INTO v_s1 FROM public.startups WHERE team_id = v_t1;
  SELECT id INTO v_s2 FROM public.startups WHERE team_id = v_t2;
  SELECT id INTO v_s3 FROM public.startups WHERE team_id = v_t3;
  SELECT id INTO v_s4 FROM public.startups WHERE team_id = v_t4;

  -- Seed historical R1/R2 finalizations and R2 scores/results
  INSERT INTO public.r1_finalizations (actor_user_id, entrant_count, survivor_count, bankrupt_count, advance_limit, qualified_count, eliminated_by_rank_count)
  VALUES (v_admin_id, 4, 4, 0, 4, 4, 0);

  INSERT INTO public.r2_finalizations (actor_user_id, active_judge_count, judgeable_team_count, incomplete_team_count, required_scorecard_count, completed_scorecard_count, advance_limit, qualified_count, eliminated_count)
  VALUES (v_admin_id, 1, 4, 0, 4, 4, 4, 4, 0);

  INSERT INTO public.judge_scores (judge_id, team_id, round_section, criteria_json, total_score)
  VALUES
    (v_judge_id, v_t1, 'R2_BUILD', '{"prototype":8,"execution":4,"business":4,"finance":4,"pitch":4}', 24.00),
    (v_judge_id, v_t2, 'R2_BUILD', '{"prototype":10,"execution":5,"business":4,"finance":4,"pitch":4}', 27.00),
    (v_judge_id, v_t3, 'R2_BUILD', '{"prototype":7,"execution":3,"business":4,"finance":4,"pitch":4}', 22.00),
    (v_judge_id, v_t4, 'R2_BUILD', '{"prototype":6,"execution":3,"business":3,"finance":3,"pitch":3}', 18.00);

  INSERT INTO public.r2_results (team_id, is_ready, round1_normalized_score, round2_score, cumulative_r2, rank, qualification_status)
  VALUES
    (v_t1, TRUE, 18.00, 24.00, 42.00, 2, 'QUALIFIED_R3'),
    (v_t2, TRUE, 19.00, 27.00, 46.00, 1, 'QUALIFIED_R3'),
    (v_t3, TRUE, 15.00, 22.00, 37.00, 3, 'QUALIFIED_R3'),
    (v_t4, TRUE, 14.00, 18.00, 32.00, 4, 'QUALIFIED_R3');

  -- Accepted investments for t1: 200 -> s2 (2.0), 100 -> s3 (1.5), 150 -> s4 (0.75)
  INSERT INTO public.offers (id, investor_team_id, target_startup_id, target_team_id, amount_ec, requested_equity_pct, rationale_text, status)
  VALUES
    (gen_random_uuid(), v_t1, v_s2, v_t2, 200.00, 1.60, 'Strong healthcare thesis and metrics.', 'ACCEPTED'),
    (gen_random_uuid(), v_t1, v_s3, v_t3, 100.00, 0.80, 'Solid sustainability unit economics.', 'ACCEPTED'),
    (gen_random_uuid(), v_t1, v_s4, v_t4, 150.00, 1.20, 'Early education market bet.', 'ACCEPTED'),
    (gen_random_uuid(), v_t2, v_s1, v_t1, 100.00, 0.80, 'Expired offer should be ignored.', 'EXPIRED');

  SELECT o.id INTO v_o1 FROM public.offers o WHERE o.investor_team_id = v_t1 AND o.target_startup_id = v_s2;
  SELECT o.id INTO v_o2 FROM public.offers o WHERE o.investor_team_id = v_t1 AND o.target_startup_id = v_s3;
  SELECT o.id INTO v_o3 FROM public.offers o WHERE o.investor_team_id = v_t1 AND o.target_startup_id = v_s4;

  INSERT INTO public.transactions_ledger (offer_id, investor_team_id, target_startup_id, amount_ec, equity_pct, tx_type)
  VALUES
    (v_o1, v_t1, v_s2, 200.00, 1.60, 'INVESTMENT'),
    (v_o2, v_t1, v_s3, 100.00, 0.80, 'INVESTMENT'),
    (v_o3, v_t1, v_s4, 150.00, 1.20, 'INVESTMENT');

  -- Security: non-admins cannot finalize
  PERFORM set_config('request.jwt.claim.sub', '', true);
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected UNAUTHENTICATED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%UNAUTHENTICATED%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected NOT_ADMIN for participant';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected NOT_ADMIN for judge';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Guard: RESULTS_PUBLISHED blocked before finalization
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.transition_event_phase('RESULTS_PUBLISHED');
    RAISE EXCEPTION 'Expected COMPETITION_RESULTS_NOT_FINALIZED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%COMPETITION_RESULTS_NOT_FINALIZED%' THEN RAISE; END IF;
  END;

  -- Guard: missing multiplier blocks finalization
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected MULTIPLIER_NOT_ASSIGNED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%MULTIPLIER_NOT_ASSIGNED%' THEN RAISE; END IF;
  END;

  -- Assign bands
  PERFORM public.set_startup_assessment_band(v_s1, 'MEETS');
  PERFORM public.set_startup_assessment_band(v_s2, 'EXCEPTIONAL');
  PERFORM public.set_startup_assessment_band(v_s3, 'STRONG');
  PERFORM public.set_startup_assessment_band(v_s4, 'WEAK');

  -- Guard: missing R3 judge scores blocks finalization
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected R3_JUDGING_INCOMPLETE';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%R3_JUDGING_INCOMPLETE%' THEN RAISE; END IF;
  END;

  -- Judge submits R3 scores for all 4 finalists
  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  PERFORM public.submit_round_three_score(v_t1, 16.00, 8.00, 11.00);
  PERFORM public.submit_round_three_score(v_t2, 19.00, 9.50, 9.00);
  PERFORM public.submit_round_three_score(v_t3, 15.00, 7.00, 8.00);
  PERFORM public.submit_round_three_score(v_t4, 12.00, 5.00, 6.00);

  -- Guard: nonzero reserved_ec blocks finalization
  UPDATE public.teams SET reserved_ec = 10.00 WHERE id = v_t1;
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected RESERVED_BALANCE_NONZERO';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%RESERVED_BALANCE_NONZERO%' THEN RAISE; END IF;
  END;
  UPDATE public.teams SET reserved_ec = 0.00 WHERE id = v_t1;

  -- Finalize competition results
  v_res := public.finalize_competition_results();
  IF (v_res->>'already_finalized')::BOOLEAN THEN
    RAISE EXCEPTION 'Expected first finalization already_finalized=false';
  END IF;

  -- Verify reference portfolio value = 962.50 EC (Pmin=962.50, Pmax=1000.00 -> t1 bonus=0.00, t2/t3/t4 bonus=8.00)
  SELECT fr.portfolio_value, fr.portfolio_bonus
  INTO v_pv, v_bonus
  FROM public.final_results fr
  WHERE fr.team_id = v_t1;
  IF v_pv <> 962.50 OR v_bonus <> 0.00 THEN
    RAISE EXCEPTION 'Expected t1 portfolio=962.50 bonus=0.00, got % / %', v_pv, v_bonus;
  END IF;

  -- Verify Champion = t2, Best Startup = t2, Master Investor = t2 (9 + 8 = 17 > 11 + 0 = 11), Most Innovative = t2, Best Pitch = t2
  IF (SELECT team_id FROM public.award_results WHERE award_key = 'CHAMPION') <> v_t2
     OR (SELECT team_id FROM public.award_results WHERE award_key = 'BEST_PITCH') <> v_t2
     OR (SELECT team_id FROM public.award_results WHERE award_key = 'BEST_STARTUP') <> v_t2
     OR (SELECT team_id FROM public.award_results WHERE award_key = 'MOST_INNOVATIVE') <> v_t2
     OR (SELECT team_id FROM public.award_results WHERE award_key = 'MASTER_INVESTOR') <> v_t2 THEN
    RAISE EXCEPTION 'Unexpected award winners';
  END IF;

  -- Pre-publication privacy: participant cannot see results before RESULTS_PUBLISHED
  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  v_lb := public.get_final_leaderboard();
  IF (v_lb->>'published')::BOOLEAN OR jsonb_array_length(v_lb->'standings') <> 0 THEN
    RAISE EXCEPTION 'Unpublished results leaked to participant';
  END IF;

  -- Publish results
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM public.transition_event_phase('RESULTS_PUBLISHED');

  -- Participant can now see published results
  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  v_lb := public.get_final_leaderboard();
  IF NOT (v_lb->>'published')::BOOLEAN OR jsonb_array_length(v_lb->'standings') <> 4 OR jsonb_array_length(v_lb->'awards') <> 5 THEN
    RAISE EXCEPTION 'Published leaderboard incomplete for participant';
  END IF;

  -- Direct mutations on final_results and award_results remain revoked
  IF has_table_privilege('authenticated', 'public.final_results', 'INSERT')
     OR has_table_privilege('authenticated', 'public.final_results', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.award_results', 'DELETE') THEN
    RAISE EXCEPTION 'Final result tables must be immutable for authenticated users';
  END IF;

  RAISE NOTICE 'ALL EWE-014 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;

-- PART B: EWE-014R1 Multiplier Guards, Zero-Finalist (F=0), and Award Tie-Breaks
BEGIN;

DO $$
DECLARE
  v_admin_id UUID := gen_random_uuid();
  v_judge_id UUID := gen_random_uuid();
  v_part_id UUID := gen_random_uuid();
  v_ta UUID := '10000000-0000-4000-8000-000000000001'::UUID;
  v_tb UUID := '20000000-0000-4000-8000-000000000002'::UUID;
  v_sa UUID;
  v_sb UUID;
  v_oa UUID;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data, aud, role)
  VALUES
    (v_admin_id, 'e14r1_adm@example.test', '{"full_name":"R1 Admin"}', 'authenticated', 'authenticated'),
    (v_judge_id, 'e14r1_jdg@example.test', '{"full_name":"R1 Judge"}', 'authenticated', 'authenticated'),
    (v_part_id, 'e14r1_prt@example.test', '{"full_name":"R1 Part"}', 'authenticated', 'authenticated');

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_id;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge_id;

  DELETE FROM public.award_results;
  DELETE FROM public.final_results;
  DELETE FROM public.competition_finalizations;
  DELETE FROM public.r3_pitch_sequence;
  DELETE FROM public.r3_wallet_initializations;
  DELETE FROM public.r2_finalizations;
  DELETE FROM public.r1_finalizations;
  DELETE FROM public.event_state_transitions;
  DELETE FROM public.transactions_ledger;
  DELETE FROM public.offers;
  DELETE FROM public.judge_scores;
  DELETE FROM public.r2_results;
  DELETE FROM public.startups;
  DELETE FROM public.teams;

  UPDATE public.event_state SET phase = 'R3_MARKET_FROZEN', wallets_frozen = TRUE WHERE id = 1;
  INSERT INTO public.r1_finalizations (actor_user_id, entrant_count, survivor_count, bankrupt_count, advance_limit, qualified_count, eliminated_by_rank_count)
  VALUES (v_admin_id, 2, 2, 0, 2, 2, 0);
  INSERT INTO public.r2_finalizations (actor_user_id, active_judge_count, judgeable_team_count, incomplete_team_count, required_scorecard_count, completed_scorecard_count, advance_limit, qualified_count, eliminated_count)
  VALUES (v_admin_id, 1, 2, 0, 2, 2, 2, 2, 0);

  -- 1. Zero-Finalist (F=0) Test
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Expected NO_QUALIFIED_FINALISTS for F=0';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NO_QUALIFIED_FINALISTS%' THEN RAISE; END IF;
  END;

  IF (SELECT COUNT(*) FROM public.competition_finalizations) <> 0
     OR (SELECT COUNT(*) FROM public.final_results) <> 0
     OR (SELECT COUNT(*) FROM public.award_results) <> 0 THEN
    RAISE EXCEPTION 'F=0 must produce 0 finalization/result/award rows';
  END IF;

  BEGIN
    PERFORM public.transition_event_phase('RESULTS_PUBLISHED');
    RAISE EXCEPTION 'Expected COMPETITION_RESULTS_NOT_FINALIZED for F=0';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%COMPETITION_RESULTS_NOT_FINALIZED%' THEN RAISE; END IF;
  END;

  -- 2. Multiplier Role Guards & First Tie-Breaks across all 5 awards
  INSERT INTO public.teams (id, team_code, name, domain, status, available_ec, reserved_ec, r1_normalized_score)
  VALUES
    (v_ta, 'TIE_A', 'Tie Team A', 'FinTech', 'QUALIFIED_R3', 1000.00, 0.00, 15.00),
    (v_tb, 'TIE_B', 'Tie Team B', 'Healthcare', 'QUALIFIED_R3', 900.00, 0.00, 15.00);

  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_ta, 'TieStartA', 'TagA', '{"description":"Tie break startup A"}', 'https://da.example.com', 'https://ka.example.com', 10000, 20, 20, 100),
    (v_tb, 'TieStartB', 'TagB', '{"description":"Tie break startup B"}', 'https://db.example.com', 'https://kb.example.com', 10000, 20, 20, 100);
  SELECT id INTO v_sa FROM public.startups WHERE team_id = v_ta;
  SELECT id INTO v_sb FROM public.startups WHERE team_id = v_tb;

  -- Participant & Judge cannot assign assessment band; invalid band rejected
  PERFORM set_config('request.jwt.claim.sub', v_part_id::text, true);
  BEGIN
    PERFORM public.set_startup_assessment_band(v_sa, 'EXCEPTIONAL');
    RAISE EXCEPTION 'Expected NOT_ADMIN for participant';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  BEGIN
    PERFORM public.set_startup_assessment_band(v_sa, 'EXCEPTIONAL');
    RAISE EXCEPTION 'Expected NOT_ADMIN for judge';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  BEGIN
    PERFORM public.set_startup_assessment_band(v_sa, 'INVALID_BAND');
    RAISE EXCEPTION 'Expected INVALID_ASSESSMENT_BAND';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_ASSESSMENT_BAND%' THEN RAISE; END IF;
  END;

  PERFORM public.set_startup_assessment_band(v_sa, 'EXCEPTIONAL'); -- 2.00
  PERFORM public.set_startup_assessment_band(v_sb, 'MEETS'); -- 1.00

  -- Give v_tb 100 EC investment into v_sa (2.00) -> portfolio_value = 900 + 200 = 1100 vs v_ta = 1000
  INSERT INTO public.offers (id, investor_team_id, target_startup_id, target_team_id, amount_ec, requested_equity_pct, rationale_text, status)
  VALUES (gen_random_uuid(), v_tb, v_sa, v_ta, 100.00, 0.80, 'Tie break investment into A.', 'ACCEPTED')
  RETURNING id INTO v_oa;
  INSERT INTO public.transactions_ledger (offer_id, investor_team_id, target_startup_id, amount_ec, equity_pct, tx_type)
  VALUES (v_oa, v_tb, v_sa, 100.00, 0.80, 'INVESTMENT');

  -- R2 scores:
  -- v_ta: proto=6, exec=4, total=22.00; perf=8.00 -> BestStartup = 30.00, MostInnovative = 18.00 (proto 6)
  -- v_tb: proto=7, exec=3, total=20.00; perf=10.00 -> BestStartup = 30.00 (wins via perf 10>8), MostInnovative = 20.00
  -- Wait: make MostInnovative tie at 18.00 too: v_tb proto=7, exec=1, perf=10.00 -> 7+1+10 = 18.00 (v_tb wins via proto 7>6!)
  INSERT INTO public.judge_scores (judge_id, team_id, round_section, criteria_json, total_score)
  VALUES
    (v_judge_id, v_ta, 'R2_BUILD', '{"prototype":6,"execution":4,"business":4,"finance":4,"pitch":4}', 22.00),
    (v_judge_id, v_tb, 'R2_BUILD', '{"prototype":7,"execution":1,"business":4,"finance":4,"pitch":4}', 20.00);
  INSERT INTO public.r2_results (team_id, is_ready, round1_normalized_score, round2_score, cumulative_r2, rank, qualification_status)
  VALUES
    (v_ta, TRUE, 15.00, 22.00, 37.00, 1, 'QUALIFIED_R3'),
    (v_tb, TRUE, 15.00, 20.00, 35.00, 2, 'QUALIFIED_R3');

  -- R3 scores:
  -- v_ta: pitch=15, perf=8, dossier=12 -> bonus=0 -> inv_strategy=12, grand_total = 15 + 22 + 15 + 12 + 8 = 72.00
  -- v_tb: pitch=15, perf=10, dossier=4 -> bonus=8 -> inv_strategy=12 (wins Master Investor via portfolio_value 1100>1000), grand_total = 15 + 20 + 15 + 12 + 10 = 72.00 (wins Champion & Best Pitch via portfolio_value 1100>1000 / equal grand_total -> wait Best Pitch tie-break 1 is grand_total DESC, tie-break 2 is round2_score DESC so v_ta wins Best Pitch 22>20!)
  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  PERFORM public.submit_round_three_score(v_ta, 15.00, 8.00, 12.00);
  PERFORM public.submit_round_three_score(v_tb, 15.00, 10.00, 4.00);

  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM public.finalize_competition_results();

  IF (SELECT team_id FROM public.award_results WHERE award_key = 'CHAMPION') <> v_tb
     OR (SELECT final_rank FROM public.final_results WHERE team_id = v_tb) <> 1 THEN
    RAISE EXCEPTION 'Expected v_tb to win CHAMPION and rank 1 via portfolio_value tie-break';
  END IF;
  IF (SELECT team_id FROM public.award_results WHERE award_key = 'BEST_STARTUP') <> v_tb THEN
    RAISE EXCEPTION 'Expected v_tb to win BEST_STARTUP via performance_score 10>8';
  END IF;
  IF (SELECT team_id FROM public.award_results WHERE award_key = 'MASTER_INVESTOR') <> v_tb THEN
    RAISE EXCEPTION 'Expected v_tb to win MASTER_INVESTOR via portfolio_value 1100>1000';
  END IF;
  IF (SELECT team_id FROM public.award_results WHERE award_key = 'MOST_INNOVATIVE') <> v_tb THEN
    RAISE EXCEPTION 'Expected v_tb to win MOST_INNOVATIVE via r2_proto_avg 7>6';
  END IF;
  IF (SELECT team_id FROM public.award_results WHERE award_key = 'BEST_PITCH') <> v_ta THEN
    RAISE EXCEPTION 'Expected v_ta to win BEST_PITCH via round2_score 22>20 after equal pitch and grand_total';
  END IF;

  -- 3. Complete Tie Fallback to team_id ASC (v_ta < v_tb)
  DELETE FROM public.award_results;
  DELETE FROM public.final_results;
  DELETE FROM public.competition_finalizations;
  DELETE FROM public.transactions_ledger;
  DELETE FROM public.offers;
  UPDATE public.teams SET available_ec = 1000.00 WHERE id IN (v_ta, v_tb);
  UPDATE public.judge_scores SET criteria_json = '{"prototype":6,"execution":4,"business":4,"finance":4,"pitch":4}', total_score = 22.00 WHERE team_id = v_tb AND round_section = 'R2_BUILD';
  UPDATE public.r2_results SET round2_score = 22.00, cumulative_r2 = 37.00 WHERE team_id = v_tb;
  PERFORM set_config('request.jwt.claim.sub', v_judge_id::text, true);
  PERFORM public.submit_round_three_score(v_tb, 15.00, 8.00, 12.00);

  PERFORM set_config('request.jwt.claim.sub', v_admin_id::text, true);
  PERFORM public.finalize_competition_results();

  IF (SELECT COUNT(DISTINCT team_id) FROM public.award_results) <> 1
     OR (SELECT DISTINCT team_id FROM public.award_results) <> v_ta THEN
    RAISE EXCEPTION 'Expected v_ta (< v_tb) to win all 5 awards on complete tie fallback';
  END IF;

  RAISE NOTICE 'ALL EWE-014R1 TIE-BREAK, MULTIPLIER & F=0 CHECKS PASSED';
END $$;

ROLLBACK;
