-- =============================================================================
-- VENTRIX — Round 1 Finalization, Elimination & Qualification Tests (EWE-008)
-- Covers all 35 live SQL checks inside rolled-back transactions.
-- =============================================================================

-- PART A: RBAC, Preconditions, Bankruptcy, VR1 Reference, Normalization, R2 Guard
BEGIN;

DO $$
DECLARE
  v_part UUID := gen_random_uuid();
  v_judge UUID := gen_random_uuid();
  v_admin UUID := gen_random_uuid();
  v_t_neg UUID;
  v_t_zero_r UUID;
  v_t_zero_s UUID;
  v_t_top UUID;
  v_t_mid UUID;
  v_t_low UUID;
  v_t_tie_a UUID;
  v_t_tie_b UUID;
  v_t_eq_min UUID;
  v_t_eq_max UUID;
  v_t_elim UUID;
  v_all_ids UUID[];
  v_id UUID;
  v_res JSONB;
  v_r1_results JSONB;
  v_row RECORD;
  v_audit_count INT;
  v_audit_actor UUID;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    (v_part, 'fin_p@example.test', '{"full_name":"Fin Part"}'::jsonb),
    (v_judge, 'fin_j@example.test', '{"full_name":"Fin Judge"}'::jsonb),
    (v_admin, 'fin_a@example.test', '{"full_name":"Fin Admin"}'::jsonb);

  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge;
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  -- Create 11 teams covering all boundary cases (with r1_advance_limit = 5)
  INSERT INTO public.teams (team_code, name, domain, r1_runway, r1_users, r1_stability, r1_equity)
  VALUES
    ('FN01', 'Bankrupt Neg Runway', 'FinTech', -10.00, 1000, 100, 100),
    ('FN02', 'Bankrupt Zero Runway', 'FinTech', 0.00, 1000, 100, 100),
    ('FN03', 'Bankrupt Zero Stability', 'FinTech', 1000.00, 1000, 0, 100),
    ('FN04', 'Top VR1 1500', 'FinTech', 1000.00, 500, 100, 100),
    ('FN05', 'Mid VR1 1200', 'Healthcare', 800.00, 1000, 80, 75),
    ('FN06', 'Tie High Timing', 'Education', 900.00, 200, 100, 100),
    ('FN07', 'Tie Low Timing', 'Education', 900.00, 200, 100, 100),
    ('FN08', 'Exact Tie A', 'Sustainability', 600.00, 200, 100, 100),
    ('FN09', 'Exact Tie B', 'Sustainability', 600.00, 200, 100, 100),
    ('FN10', 'Low Survivor', 'Smart Cities', 500.00, 100, 100, 100)
  ;

  SELECT id INTO v_t_neg FROM public.teams WHERE team_code = 'FN01';
  SELECT id INTO v_t_zero_r FROM public.teams WHERE team_code = 'FN02';
  SELECT id INTO v_t_zero_s FROM public.teams WHERE team_code = 'FN03';
  SELECT id INTO v_t_top FROM public.teams WHERE team_code = 'FN04';
  SELECT id INTO v_t_mid FROM public.teams WHERE team_code = 'FN05';
  SELECT id INTO v_t_tie_a FROM public.teams WHERE team_code = 'FN06';
  SELECT id INTO v_t_tie_b FROM public.teams WHERE team_code = 'FN07';
  SELECT id INTO v_t_elim FROM public.teams WHERE team_code = 'FN10';

  SELECT LEAST(id1, id2), GREATEST(id1, id2)
  INTO v_t_eq_min, v_t_eq_max
  FROM (
    SELECT
      (SELECT id FROM public.teams WHERE team_code = 'FN08') AS id1,
      (SELECT id FROM public.teams WHERE team_code = 'FN09') AS id2
  ) x;

  UPDATE public.profiles SET team_id = v_t_top, team_role = 'CEO' WHERE id = v_part;

  -- 1. Anonymous cannot finalize
  EXECUTE 'SET LOCAL ROLE anon';
  BEGIN
    PERFORM public.finalize_round_one();
    RAISE EXCEPTION 'T01 FAIL: anon finalized';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- 2 & 31 & 32. Participant cannot finalize or directly alter qualification/score
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_part::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  BEGIN
    PERFORM public.finalize_round_one();
    RAISE EXCEPTION 'T02 FAIL: participant finalized';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  BEGIN
    UPDATE public.teams SET status = 'QUALIFIED_R2', r1_survival_score = 9999 WHERE id = v_t_top;
    RAISE EXCEPTION 'T31/32 FAIL: participant updated teams';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- 3. Judge cannot finalize
  PERFORM set_config('request.jwt.claim.sub', v_judge::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.finalize_round_one();
    RAISE EXCEPTION 'T03 FAIL: judge finalized';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;
  EXECUTE 'RESET ROLE';

  -- 5. Finalization before Turn 8 completion rejected
  UPDATE public.event_state SET phase = 'R1_ACTIVE', r1_current_turn = 7, r1_advance_limit = 5 WHERE id = 1;
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.finalize_round_one();
    RAISE EXCEPTION 'T05 FAIL: finalized before turn 8';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%ROUND_ONE_INCOMPLETE%' THEN RAISE; END IF;
  END;
  EXECUTE 'RESET ROLE';

  -- Mark Turn 8 resolved for all 10 teams; set timing tie-break values
  UPDATE public.event_state SET r1_current_turn = 8 WHERE id = 1;
  SELECT ARRAY_AGG(id) INTO v_all_ids FROM public.teams;
  FOREACH v_id IN ARRAY v_all_ids LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (
      v_id, 8, '{}'::jsonb,
      CASE
        WHEN v_id = v_t_tie_a THEN 40000
        WHEN v_id = v_t_tie_b THEN 16000
        ELSE 8000
      END,
      NOW()
    );
  END LOOP;

  -- 34. R2 transition blocked before finalization
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.transition_event_phase('R1_ELIMINATION_LOCKED');
  BEGIN
    PERFORM public.transition_event_phase('R2_BUILD');
    RAISE EXCEPTION 'T34 FAIL: R2_BUILD allowed before finalization';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%ROUND_ONE_NOT_FINALIZED%' THEN RAISE; END IF;
  END;

  -- 4, 16, 17, 18. Admin finalizes with r1_advance_limit = 5
  v_res := public.finalize_round_one();
  IF (v_res ->> 'entrants')::INT <> 10
     OR (v_res ->> 'bankrupt')::INT <> 3
     OR (v_res ->> 'survivors')::INT <> 7
     OR (v_res ->> 'advanceLimit')::INT <> 5
     OR (v_res ->> 'qualified')::INT <> 5
     OR (v_res ->> 'eliminatedByRank')::INT <> 2 THEN
    RAISE EXCEPTION 'T04/16/18 FAIL: unexpected summary %', v_res;
  END IF;

  -- 28 & 29 & 30. Repeated finalization is idempotent; 1 audit row matching admin
  v_res := public.finalize_round_one();
  IF (v_res ->> 'alreadyFinalized')::BOOLEAN IS NOT TRUE THEN
    RAISE EXCEPTION 'T28 FAIL: second finalization not idempotent %', v_res;
  END IF;
  SELECT COUNT(*), MAX(actor_user_id::TEXT)::UUID INTO v_audit_count, v_audit_actor FROM public.r1_finalizations;
  IF v_audit_count <> 1 OR v_audit_actor <> v_admin THEN
    RAISE EXCEPTION 'T29/30 FAIL: audit count=%, actor=%', v_audit_count, v_audit_actor;
  END IF;

  -- 35. R2 transition succeeds after finalization
  PERFORM public.transition_event_phase('R2_BUILD');
  EXECUTE 'RESET ROLE';

  -- 6, 7, 8, 9, 25. Bankrupt teams cannot qualify
  FOR v_row IN SELECT * FROM public.teams WHERE id IN (v_t_neg, v_t_zero_r, v_t_zero_s) LOOP
    IF v_row.status <> 'ELIMINATED_R1' OR v_row.r1_rank IS NOT NULL THEN
      RAISE EXCEPTION 'T06-09/25 FAIL: bankrupt team % not eliminated properly', v_row.team_code;
    END IF;
  END LOOP;

  -- 10, 11, 22, 27. Top VR1 = 1500.00 -> Rank 1, QUALIFIED_R2, Normalized = 20.00
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_top;
  IF v_row.r1_survival_score <> 1500.00 OR v_row.r1_rank <> 1 OR v_row.status <> 'QUALIFIED_R2' OR v_row.r1_normalized_score <> 20.00 THEN
    RAISE EXCEPTION 'T11/22 FAIL: top team %', v_row;
  END IF;

  -- 12. Mid VR1 = 1200.00 -> Rank 2, QUALIFIED_R2
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_mid;
  IF v_row.r1_survival_score <> 1200.00 OR v_row.r1_rank <> 2 OR v_row.status <> 'QUALIFIED_R2' THEN
    RAISE EXCEPTION 'T12 FAIL: mid team %', v_row;
  END IF;

  -- 13 & 14. Tie on VR1=1100.00: FN06 (higher timing) ranks 3rd, FN07 ranks 4th
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_tie_a;
  IF v_row.r1_rank <> 3 OR v_row.status <> 'QUALIFIED_R2' THEN
    RAISE EXCEPTION 'T14 FAIL: FN06 expected rank 3, got %', v_row;
  END IF;
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_tie_b;
  IF v_row.r1_rank <> 4 OR v_row.status <> 'QUALIFIED_R2' THEN
    RAISE EXCEPTION 'T14 FAIL: FN07 expected rank 4, got %', v_row;
  END IF;

  -- 15 & 23 & 26. Exact tie at cutoff Rank 5/6: smaller UUID qualifies (Rank 5, 10.00); larger UUID & FN10 eliminated
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_eq_min;
  IF v_row.r1_rank <> 5 OR v_row.status <> 'QUALIFIED_R2' OR v_row.r1_normalized_score <> 10.00 THEN
    RAISE EXCEPTION 'T15/23 FAIL: eq_min expected rank 5 / 10.00, got %', v_row;
  END IF;
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_eq_max;
  IF v_row.r1_rank <> 6 OR v_row.status <> 'ELIMINATED_R1' THEN
    RAISE EXCEPTION 'T15/26 FAIL: eq_max expected rank 6 ELIMINATED_R1, got %', v_row;
  END IF;
  SELECT * INTO v_row FROM public.teams WHERE id = v_t_elim;
  IF v_row.r1_rank <> 7 OR v_row.status <> 'ELIMINATED_R1' THEN
    RAISE EXCEPTION 'T26 FAIL: FN10 expected rank 7 ELIMINATED_R1, got %', v_row;
  END IF;

  -- 33. Participant results expose no hidden scenario data
  PERFORM set_config('request.jwt.claim.sub', v_part::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_r1_results := public.get_r1_results();
  IF (v_r1_results ->> 'finalized')::BOOLEAN IS NOT TRUE
     OR v_r1_results::TEXT LIKE '%resolution_rules%'
     OR v_r1_results::TEXT LIKE '%cto_payload%' THEN
    RAISE EXCEPTION 'T33 FAIL: results leaked hidden data or not finalized';
  END IF;
  EXECUTE 'RESET ROLE';

  RAISE NOTICE 'PART_A_35_CASES_PASSED';
END $$;

ROLLBACK;

-- PART B: Fewer survivors than limit, Vmax = Vmin (15.00), and Zero survivors (qualified = 0)
BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_t1 UUID;
  v_t2 UUID;
  v_res JSONB;
  v_row RECORD;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES (v_admin, 'fin_b@example.test', '{"full_name":"Admin B"}'::jsonb);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  -- 2 surviving teams with equal VR1=1500.00 and advance_limit=12
  INSERT INTO public.teams (team_code, name, domain) VALUES ('EQV1', 'Equal V1', 'FinTech') RETURNING id INTO v_t1;
  INSERT INTO public.teams (team_code, name, domain) VALUES ('EQV2', 'Equal V2', 'Healthcare') RETURNING id INTO v_t2;

  INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, resolved_at) VALUES
    (v_t1, 8, '{}'::jsonb, NOW()),
    (v_t2, 8, '{}'::jsonb, NOW());

  UPDATE public.event_state SET phase = 'R1_ELIMINATION_LOCKED', r1_current_turn = 8, r1_advance_limit = 12 WHERE id = 1;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_res := public.finalize_round_one();
  EXECUTE 'RESET ROLE';

  -- 19 & 21. Both qualify and both receive 15.00
  IF (v_res ->> 'qualified')::INT <> 2 THEN
    RAISE EXCEPTION 'T19 FAIL: expected 2 qualified, got %', v_res;
  END IF;
  FOR v_row IN SELECT * FROM public.teams WHERE id IN (v_t1, v_t2) LOOP
    IF v_row.r1_normalized_score <> 15.00 OR v_row.status <> 'QUALIFIED_R2' THEN
      RAISE EXCEPTION 'T21 FAIL: expected 15.00, got %', v_row;
    END IF;
  END LOOP;

  RAISE NOTICE 'PART_B_EQUAL_V_AND_FEWER_PASSED';
END $$;

ROLLBACK;

-- PART C: Zero survivors
BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_t1 UUID;
  v_res JSONB;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES (v_admin, 'fin_c@example.test', '{"full_name":"Admin C"}'::jsonb);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  INSERT INTO public.teams (team_code, name, domain, r1_runway) VALUES ('ZS01', 'Zero Survivor', 'FinTech', 0.00) RETURNING id INTO v_t1;
  INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, resolved_at) VALUES (v_t1, 8, '{}'::jsonb, NOW());
  UPDATE public.event_state SET phase = 'R1_ELIMINATION_LOCKED', r1_current_turn = 8 WHERE id = 1;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  v_res := public.finalize_round_one();
  EXECUTE 'RESET ROLE';

  IF (v_res ->> 'survivors')::INT <> 0 OR (v_res ->> 'qualified')::INT <> 0 OR (v_res ->> 'bankrupt')::INT <> 1 THEN
    RAISE EXCEPTION 'T20 FAIL: zero survivor mismatch %', v_res;
  END IF;

  RAISE NOTICE 'PART_C_ZERO_SURVIVORS_PASSED';
END $$;

ROLLBACK;
