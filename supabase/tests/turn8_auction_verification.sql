-- =============================================================================
-- VENTRIX — Turn 8 Auction Tie-Break & Edge-Case Verification (EWE-007R1)
-- Covers all 10 required auction tests + fewer-than-15 edge case.
-- Runs inside rolled-back transactions.
-- =============================================================================

-- PART A: 17 eligible teams (14 high bids, 2 tied at cutoff 15/16, 1 low bid)
BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_team_ids UUID[] := ARRAY[]::UUID[];
  v_t_id UUID;
  v_i INT;
  v_t15 UUID;
  v_t16 UUID;
  v_t17 UUID;
  v_res JSONB;
  v_win_count INT;
  v_row RECORD;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES (v_admin, 't8_adm@example.test', '{"full_name":"T8 Admin"}'::jsonb);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  FOR v_i IN 1..17 LOOP
    INSERT INTO public.teams (team_code, name, domain, r1_runway, r1_users)
    VALUES (
      'AUC' || LPAD(v_i::TEXT, 2, '0'),
      'Auction Team ' || v_i,
      'FinTech',
      1000.00,
      500
    )
    RETURNING id INTO v_t_id;
    v_team_ids := ARRAY_APPEND(v_team_ids, v_t_id);
  END LOOP;

  -- Teams 1..14 bid 400..270 (guaranteed top 14)
  FOR v_i IN 1..14 LOOP
    INSERT INTO public.r1_submissions (
      team_id, turn_number, decision_payload,
      ceo_locked_at, cosigned_at, time_remaining_ms
    ) VALUES (
      v_team_ids[v_i], 8, jsonb_build_object('bid_ec', 410 - (v_i * 10)),
      NOW(), NOW(), 10000
    );
  END LOOP;

  -- Cutoff tie at positions 15 & 16: both bid 200 EC; Team 15 has higher time_remaining_ms (50000 vs 20000)
  v_t15 := v_team_ids[15];
  v_t16 := v_team_ids[16];
  v_t17 := v_team_ids[17];

  INSERT INTO public.r1_submissions (
    team_id, turn_number, decision_payload,
    ceo_locked_at, cosigned_at, time_remaining_ms
  ) VALUES
    (v_t15, 8, '{"bid_ec":200}'::jsonb, NOW(), NOW(), 50000),
    (v_t16, 8, '{"bid_ec":200}'::jsonb, NOW(), NOW(), 20000),
    (v_t17, 8, '{"bid_ec":100}'::jsonb, NOW(), NOW(), 80000);

  UPDATE public.event_state
  SET phase = 'R1_ACTIVE', r1_current_turn = 8, turn_ends_at = NOW() - INTERVAL '1 second'
  WHERE id = 1;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  v_res := public.resolve_r1_turn(8);
  IF (v_res ->> 'resolvedCount')::INT <> 17 THEN
    RAISE EXCEPTION 'Expected 17 resolved, got %', v_res;
  END IF;

  -- 9 & 10. Re-running resolution is idempotent (no double charge or double multiplier)
  v_res := public.resolve_r1_turn(8);
  IF (v_res ->> 'resolvedCount')::INT <> 0 OR (v_res ->> 'skippedCount')::INT <> 17 THEN
    RAISE EXCEPTION 'Expected idempotent skip, got %', v_res;
  END IF;

  EXECUTE 'RESET ROLE';

  -- 4 & 5. Exactly 15 winners (teams with 750 users)
  SELECT COUNT(*) INTO v_win_count
  FROM public.teams
  WHERE id = ANY(v_team_ids) AND r1_users = 750;
  IF v_win_count <> 15 THEN
    RAISE EXCEPTION 'Expected exactly 15 winners, got %', v_win_count;
  END IF;

  -- 2, 6, 7. Team 15 (higher time_remaining_ms) won cutoff: paid 200 EC -> 800.00, users 500 -> 750
  SELECT * INTO v_row FROM public.teams WHERE id = v_t15;
  IF v_row.r1_runway <> 800.00 OR v_row.r1_users <> 750 THEN
    RAISE EXCEPTION 'Team 15 winner mismatch: runway=%, users=%', v_row.r1_runway, v_row.r1_users;
  END IF;

  -- 8. Team 16 (cutoff loser) paid 10% of 200 = 20 EC -> 980.00, users 500
  SELECT * INTO v_row FROM public.teams WHERE id = v_t16;
  IF v_row.r1_runway <> 980.00 OR v_row.r1_users <> 500 THEN
    RAISE EXCEPTION 'Team 16 loser mismatch: runway=%, users=%', v_row.r1_runway, v_row.r1_users;
  END IF;

  -- 1 & 8. Team 17 (lowest bid 100) paid 10% = 10 EC -> 990.00, users 500
  SELECT * INTO v_row FROM public.teams WHERE id = v_t17;
  IF v_row.r1_runway <> 990.00 OR v_row.r1_users <> 500 THEN
    RAISE EXCEPTION 'Team 17 loser mismatch: runway=%, users=%', v_row.r1_runway, v_row.r1_users;
  END IF;

  RAISE NOTICE 'PART_A_CUTOFF_AND_TIMING_PASSED';
END $$;

ROLLBACK;

-- PART B: Exact equality (bid_ec & time_remaining_ms equal) -> deterministic team_id ASC
--         AND Fewer than 15 eligible bidders -> all eligible bidders win
BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_team_ids UUID[] := ARRAY[]::UUID[];
  v_t_id UUID;
  v_i INT;
  v_min_uuid UUID;
  v_max_uuid UUID;
  v_win_count INT;
  v_row RECORD;
BEGIN
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES (v_admin, 't8_adm2@example.test', '{"full_name":"T8 Admin 2"}'::jsonb);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  -- 3. Create 16 teams where 15 and 16 have identical bid AND identical time_remaining_ms
  FOR v_i IN 1..16 LOOP
    INSERT INTO public.teams (team_code, name, domain, r1_runway, r1_users)
    VALUES ('EQ' || LPAD(v_i::TEXT, 2, '0'), 'Equal Team ' || v_i, 'FinTech', 1000.00, 500)
    RETURNING id INTO v_t_id;
    v_team_ids := ARRAY_APPEND(v_team_ids, v_t_id);
  END LOOP;

  FOR v_i IN 1..14 LOOP
    INSERT INTO public.r1_submissions (
      team_id, turn_number, decision_payload, ceo_locked_at, cosigned_at, time_remaining_ms
    ) VALUES (v_team_ids[v_i], 8, '{"bid_ec":300}'::jsonb, NOW(), NOW(), 10000);
  END LOOP;

  v_min_uuid := LEAST(v_team_ids[15], v_team_ids[16]);
  v_max_uuid := GREATEST(v_team_ids[15], v_team_ids[16]);

  INSERT INTO public.r1_submissions (
    team_id, turn_number, decision_payload, ceo_locked_at, cosigned_at, time_remaining_ms
  ) VALUES
    (v_min_uuid, 8, '{"bid_ec":150}'::jsonb, NOW(), NOW(), 25000),
    (v_max_uuid, 8, '{"bid_ec":150}'::jsonb, NOW(), NOW(), 25000);

  UPDATE public.event_state
  SET phase = 'R1_ACTIVE', r1_current_turn = 8, turn_ends_at = NOW() - INTERVAL '1 second'
  WHERE id = 1;

  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.resolve_r1_turn(8);
  EXECUTE 'RESET ROLE';

  SELECT * INTO v_row FROM public.teams WHERE id = v_min_uuid;
  IF v_row.r1_users <> 750 THEN
    RAISE EXCEPTION 'Expected smaller UUID % to win deterministic tie-break', v_min_uuid;
  END IF;
  SELECT * INTO v_row FROM public.teams WHERE id = v_max_uuid;
  IF v_row.r1_users <> 500 THEN
    RAISE EXCEPTION 'Expected larger UUID % to lose deterministic tie-break', v_max_uuid;
  END IF;

  -- Edge case: Fewer than 15 eligible teams (reset submissions & test 8 teams)
  DELETE FROM public.r1_submissions WHERE turn_number = 8;
  UPDATE public.teams SET status = 'ELIMINATED_R1' WHERE id = ANY(v_team_ids[9:16]);
  UPDATE public.teams SET r1_runway = 1000.00, r1_users = 500 WHERE id = ANY(v_team_ids[1:8]);

  FOR v_i IN 1..8 LOOP
    INSERT INTO public.r1_submissions (
      team_id, turn_number, decision_payload, ceo_locked_at, cosigned_at, time_remaining_ms
    ) VALUES (v_team_ids[v_i], 8, '{"bid_ec":100}'::jsonb, NOW(), NOW(), 10000);
  END LOOP;

  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM public.resolve_r1_turn(8);
  EXECUTE 'RESET ROLE';

  SELECT COUNT(*) INTO v_win_count
  FROM public.teams WHERE id = ANY(v_team_ids[1:8]) AND r1_users = 750;
  IF v_win_count <> 8 THEN
    RAISE EXCEPTION 'Expected all 8 eligible bidders (< 15) to win, got %', v_win_count;
  END IF;

  RAISE NOTICE 'PART_B_TEAM_ID_AND_FEWER_THAN_15_PASSED';
END $$;

ROLLBACK;
