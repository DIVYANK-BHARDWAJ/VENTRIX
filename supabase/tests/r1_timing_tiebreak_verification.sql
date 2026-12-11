-- =============================================================================
-- VENTRIX — Round 1 Timing Tie-Break Verification (EWE-008R1)
-- Covers all 9 timing average cases + cutoff qualification test.
-- Runs inside rolled-back transactions.
-- =============================================================================

-- PART A: 8-turn, 7-turn, 4-turn, 0-turn averages, NULL handling, and exact equality fallback
BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_t_8 UUID;
  v_t_7 UUID;
  v_t_4 UUID;
  v_t_0 UUID;
  v_t_eq_min UUID;
  v_t_eq_max UUID;
  v_t INT;
  v_row RECORD;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES (v_admin, 'tm_adm@example.test', '{"full_name":"Timing Admin"}'::jsonb);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  -- All 6 teams have identical VR1 = 1500.00
  INSERT INTO public.teams (team_code, name, domain) VALUES
    ('TM08', 'All 8 Turns', 'FinTech'),
    ('TM07', 'Seven Turns', 'FinTech'),
    ('TM04', 'Four Turns', 'FinTech'),
    ('TM00', 'Zero Turns', 'FinTech'),
    ('TME1', 'Exact Eq 1', 'FinTech'),
    ('TME2', 'Exact Eq 2', 'FinTech');

  SELECT id INTO v_t_8 FROM public.teams WHERE team_code = 'TM08';
  SELECT id INTO v_t_7 FROM public.teams WHERE team_code = 'TM07';
  SELECT id INTO v_t_4 FROM public.teams WHERE team_code = 'TM04';
  SELECT id INTO v_t_0 FROM public.teams WHERE team_code = 'TM00';
  SELECT LEAST(id1, id2), GREATEST(id1, id2) INTO v_t_eq_min, v_t_eq_max
  FROM (
    SELECT
      (SELECT id FROM public.teams WHERE team_code = 'TME1') AS id1,
      (SELECT id FROM public.teams WHERE team_code = 'TME2') AS id2
  ) x;

  -- 1. Team 8: 8 turns x 40,000 ms -> avg 40,000 ms
  FOR v_t IN 1..8 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (v_t_8, v_t, '{}'::jsonb, 40000, NOW());
  END LOOP;

  -- 2. Team 7: 7 turns x 40,000 ms + 1 missed (0 ms) -> avg 35,000 ms
  FOR v_t IN 1..7 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (v_t_7, v_t, '{}'::jsonb, 40000, NOW());
  END LOOP;
  INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
  VALUES (v_t_7, 8, '{}'::jsonb, 0, NOW());

  -- 3. Team 4: 4 turns x 60,000 ms + 4 missed -> avg 30,000 ms
  -- (Proves missing turns are not excluded: 60,000 * 4 / 8 = 30,000 < 35,000 and 40,000)
  FOR v_t IN 1..4 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (v_t_4, v_t, '{}'::jsonb, 60000, NOW());
  END LOOP;
  FOR v_t IN 5..8 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (v_t_4, v_t, '{}'::jsonb, 0, NOW());
  END LOOP;

  -- 4 & 6. Team 0: misses all 8 turns (only Turn 8 resolved marker with 0 ms) -> avg 0 ms (not NULL)
  INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
  VALUES (v_t_0, 8, '{}'::jsonb, 0, NOW());

  -- 9. Exact equality of VR1 and timing -> deterministic team_id ASC
  FOR v_t IN 1..8 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES
      (v_t_eq_min, v_t, '{}'::jsonb, 10000, NOW()),
      (v_t_eq_max, v_t, '{}'::jsonb, 10000, NOW());
  END LOOP;

  UPDATE public.event_state
  SET phase = 'R1_ELIMINATION_LOCKED', r1_current_turn = 8, r1_advance_limit = 12
  WHERE id = 1;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.finalize_round_one();
  EXECUTE 'RESET ROLE';

  SELECT * INTO v_row FROM public.teams WHERE id = v_t_8;
  IF v_row.r1_avg_time_rem_ms <> 40000 OR v_row.r1_rank <> 1 THEN
    RAISE EXCEPTION 'TM08 mismatch: avg=%, rank=%', v_row.r1_avg_time_rem_ms, v_row.r1_rank;
  END IF;

  SELECT * INTO v_row FROM public.teams WHERE id = v_t_7;
  IF v_row.r1_avg_time_rem_ms <> 35000 OR v_row.r1_rank <> 2 THEN
    RAISE EXCEPTION 'TM07 mismatch: avg=%, rank=%', v_row.r1_avg_time_rem_ms, v_row.r1_rank;
  END IF;

  SELECT * INTO v_row FROM public.teams WHERE id = v_t_4;
  IF v_row.r1_avg_time_rem_ms <> 30000 OR v_row.r1_rank <> 3 THEN
    RAISE EXCEPTION 'TM04 mismatch: avg=%, rank=%', v_row.r1_avg_time_rem_ms, v_row.r1_rank;
  END IF;

  SELECT * INTO v_row FROM public.teams WHERE id = v_t_eq_min;
  IF v_row.r1_avg_time_rem_ms <> 10000 OR v_row.r1_rank <> 4 THEN
    RAISE EXCEPTION 'TME_MIN mismatch: avg=%, rank=%', v_row.r1_avg_time_rem_ms, v_row.r1_rank;
  END IF;

  SELECT * INTO v_row FROM public.teams WHERE id = v_t_eq_max;
  IF v_row.r1_avg_time_rem_ms <> 10000 OR v_row.r1_rank <> 5 THEN
    RAISE EXCEPTION 'TME_MAX mismatch: avg=%, rank=%', v_row.r1_avg_time_rem_ms, v_row.r1_rank;
  END IF;

  SELECT * INTO v_row FROM public.teams WHERE id = v_t_0;
  IF v_row.r1_avg_time_rem_ms IS NULL OR v_row.r1_avg_time_rem_ms <> 0 OR v_row.r1_rank <> 6 THEN
    RAISE EXCEPTION 'TM00 mismatch: avg=%, rank=%', v_row.r1_avg_time_rem_ms, v_row.r1_rank;
  END IF;

  RAISE NOTICE 'PART_A_TIMING_AVERAGES_PASSED';
END $$;

ROLLBACK;

-- PART B: Cutoff Qualification Test (8 turns vs 7 turns + 1 missed)
-- Team A: 8 turns x 38,000 ms = 38,000 ms avg
-- Team B: 7 turns x 40,000 ms + 1 missed (0 ms) = 35,000 ms avg (would be 40,000 if missed turn excluded!)
-- With r1_advance_limit = 1, Team A MUST qualify and Team B MUST be eliminated.
BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_team_a UUID;
  v_team_b UUID;
  v_t INT;
  v_row_a RECORD;
  v_row_b RECORD;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES (v_admin, 'cut_adm@example.test', '{"full_name":"Cutoff Admin"}'::jsonb);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  INSERT INTO public.teams (team_code, name, domain) VALUES
    ('CUTA', 'Cutoff Team A', 'FinTech'),
    ('CUTB', 'Cutoff Team B', 'FinTech');
  SELECT id INTO v_team_a FROM public.teams WHERE team_code = 'CUTA';
  SELECT id INTO v_team_b FROM public.teams WHERE team_code = 'CUTB';

  FOR v_t IN 1..8 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (v_team_a, v_t, '{}'::jsonb, 38000, NOW());
  END LOOP;

  FOR v_t IN 1..7 LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
    VALUES (v_team_b, v_t, '{}'::jsonb, 40000, NOW());
  END LOOP;
  INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload, time_remaining_ms, resolved_at)
  VALUES (v_team_b, 8, '{}'::jsonb, 0, NOW());

  UPDATE public.event_state
  SET phase = 'R1_ELIMINATION_LOCKED', r1_current_turn = 8, r1_advance_limit = 1
  WHERE id = 1;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.finalize_round_one();
  EXECUTE 'RESET ROLE';

  SELECT * INTO v_row_a FROM public.teams WHERE id = v_team_a;
  SELECT * INTO v_row_b FROM public.teams WHERE id = v_team_b;

  IF v_row_a.r1_avg_time_rem_ms <> 38000 OR v_row_a.status <> 'QUALIFIED_R2' OR v_row_a.r1_rank <> 1 THEN
    RAISE EXCEPTION 'Cutoff Team A expected QUALIFIED_R2 (#1, 38000ms), got %', v_row_a;
  END IF;

  IF v_row_b.r1_avg_time_rem_ms <> 35000 OR v_row_b.status <> 'ELIMINATED_R1' OR v_row_b.r1_rank <> 2 THEN
    RAISE EXCEPTION 'Cutoff Team B expected ELIMINATED_R1 (#2, 35000ms), got %', v_row_b;
  END IF;

  RAISE NOTICE 'PART_B_CUTOFF_QUALIFICATION_PASSED';
END $$;

ROLLBACK;
