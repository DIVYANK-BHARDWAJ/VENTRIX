-- EWE-018: Dynamic Round 1 Team-Specific Scenario Engine Live SQL Verification

BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_judge UUID := gen_random_uuid();
  v_a_ceo UUID := gen_random_uuid();
  v_a_cto UUID := gen_random_uuid();
  v_a_cfo UUID := gen_random_uuid();
  v_a_cmo UUID := gen_random_uuid();
  v_b_ceo UUID := gen_random_uuid();
  v_b_cto UUID := gen_random_uuid();
  v_ta UUID;
  v_tb UUID;
  v_tc UUID;
  v_res JSONB;
  v_readiness JSONB;
  v_ceo_view JSONB;
  v_cto_view JSONB;
  v_cfo_view JSONB;
  v_cmo_view JSONB;
  v_b_view JSONB;
  v_p1 JSONB;
  v_p1_regen JSONB;
  v_p1_v2 JSONB;
  v_exp_runway_a NUMERIC;
  v_exp_users_a INTEGER;
  v_exp_runway_b NUMERIC;
  v_exp_users_b INTEGER;
  v_act_runway_a NUMERIC;
  v_act_users_a INTEGER;
  v_act_runway_b NUMERIC;
  v_act_users_b INTEGER;
  v_bad_bounds INTEGER;
BEGIN
  -- Direct SELECT on r1_team_scenarios must be revoked
  IF has_table_privilege('authenticated', 'public.r1_team_scenarios', 'SELECT')
     OR has_table_privilege('anon', 'public.r1_team_scenarios', 'SELECT') THEN
    RAISE EXCEPTION 'Direct SELECT on r1_team_scenarios must remain revoked';
  END IF;

  INSERT INTO auth.users (id, email, raw_user_meta_data, aud, role)
  VALUES
    (v_admin, 'e18_adm@example.test', '{"full_name":"E18 Admin"}', 'authenticated', 'authenticated'),
    (v_judge, 'e18_jdg@example.test', '{"full_name":"E18 Judge"}', 'authenticated', 'authenticated'),
    (v_a_ceo, 'e18_aceo@example.test', '{"full_name":"A CEO"}', 'authenticated', 'authenticated'),
    (v_a_cto, 'e18_acto@example.test', '{"full_name":"A CTO"}', 'authenticated', 'authenticated'),
    (v_a_cfo, 'e18_acfo@example.test', '{"full_name":"A CFO"}', 'authenticated', 'authenticated'),
    (v_a_cmo, 'e18_acmo@example.test', '{"full_name":"A CMO"}', 'authenticated', 'authenticated'),
    (v_b_ceo, 'e18_bceo@example.test', '{"full_name":"B CEO"}', 'authenticated', 'authenticated'),
    (v_b_cto, 'e18_bcto@example.test', '{"full_name":"B CTO"}', 'authenticated', 'authenticated');

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge;

  DELETE FROM public.r1_team_scenarios;
  DELETE FROM public.r1_submissions;
  DELETE FROM public.teams WHERE team_code LIKE 'E18_%';
  UPDATE public.event_state SET phase = 'LOBBY', r1_current_turn = 0, turn_ends_at = NULL WHERE id = 1;

  INSERT INTO public.teams (team_code, name, domain, status)
  VALUES
    ('E18_A', 'E18 Team A', 'FinTech', 'ACTIVE_R1'),
    ('E18_B', 'E18 Team B', 'Healthcare', 'ACTIVE_R1');
  SELECT id INTO v_ta FROM public.teams WHERE team_code = 'E18_A';
  SELECT id INTO v_tb FROM public.teams WHERE team_code = 'E18_B';

  UPDATE public.profiles SET team_id = v_ta, team_role = 'CEO' WHERE id = v_a_ceo;
  UPDATE public.profiles SET team_id = v_ta, team_role = 'CTO' WHERE id = v_a_cto;
  UPDATE public.profiles SET team_id = v_ta, team_role = 'CFO' WHERE id = v_a_cfo;
  UPDATE public.profiles SET team_id = v_ta, team_role = 'CMO' WHERE id = v_a_cmo;
  UPDATE public.profiles SET team_id = v_tb, team_role = 'CEO' WHERE id = v_b_ceo;
  UPDATE public.profiles SET team_id = v_tb, team_role = 'CTO' WHERE id = v_b_cto;

  -- Security: participant & judge cannot initialize scenarios
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  BEGIN
    PERFORM public.initialize_round_one_team_scenarios();
    RAISE EXCEPTION 'Expected NOT_ADMIN for participant';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge::text, true);
  BEGIN
    PERFORM public.initialize_round_one_team_scenarios();
    RAISE EXCEPTION 'Expected NOT_ADMIN for judge';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  -- Admin initializes scenarios (2 teams * 8 = 16)
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  v_res := public.initialize_round_one_team_scenarios();
  IF (v_res->>'scenarios_total')::INTEGER <> 16 OR (v_res->>'newly_generated')::INTEGER <> 16 THEN
    RAISE EXCEPTION 'Unexpected init count: %', v_res;
  END IF;

  -- Idempotent replay
  v_res := public.initialize_round_one_team_scenarios();
  IF NOT (v_res->>'already_initialized')::BOOLEAN OR (v_res->>'newly_generated')::INTEGER <> 0 THEN
    RAISE EXCEPTION 'Expected idempotent replay: %', v_res;
  END IF;

  -- Determinism & Version Change test
  SELECT resolved_parameters INTO v_p1 FROM public.r1_team_scenarios WHERE team_id = v_ta AND turn_number = 1;
  DELETE FROM public.r1_team_scenarios WHERE team_id = v_ta AND turn_number = 1;
  PERFORM public.initialize_round_one_team_scenarios();
  SELECT resolved_parameters INTO v_p1_regen FROM public.r1_team_scenarios WHERE team_id = v_ta AND turn_number = 1;
  IF v_p1 <> v_p1_regen THEN
    RAISE EXCEPTION 'Determinism mismatch: % vs %', v_p1, v_p1_regen;
  END IF;

  v_p1_v2 := public._generate_r1_team_scenario_payload(v_ta, 1, 'R1_DYNAMIC_V2')->'resolved_parameters';
  IF v_p1_v2 = v_p1 THEN
    RAISE EXCEPTION 'Expected R1_DYNAMIC_V2 to differ from R1_DYNAMIC_V1';
  END IF;

  -- Late-added team before R1 fails readiness until initialized
  INSERT INTO public.teams (team_code, name, domain, status) VALUES ('E18_C', 'E18 Team C', 'Education', 'ACTIVE_R1') RETURNING id INTO v_tc;
  v_readiness := public.get_pre_event_readiness();
  IF v_readiness->>'status' <> 'NOT_READY' THEN
    RAISE EXCEPTION 'Expected NOT_READY when team C lacks scenarios';
  END IF;

  v_res := public.initialize_round_one_team_scenarios();
  IF (v_res->>'newly_generated')::INTEGER <> 8 THEN
    RAISE EXCEPTION 'Expected only 8 newly generated for Team C, got %', v_res;
  END IF;

  -- Fairness envelope validation across all 24 generated scenarios
  SELECT COUNT(*)::INTEGER INTO v_bad_bounds
  FROM public.r1_team_scenarios ts
  WHERE (ts.turn_number = 1 AND (
           (ts.resolved_parameters->>'auto_scale_cost')::INTEGER < 125
           OR (ts.resolved_parameters->>'auto_scale_cost')::INTEGER > 155
           OR (ts.resolved_parameters->>'auto_scale_users')::INTEGER < 270
           OR (ts.resolved_parameters->>'auto_scale_users')::INTEGER > 330
        ))
     OR (ts.turn_number = 3 AND (
           (ts.resolved_parameters->>'infra_floor')::INTEGER
           + (ts.resolved_parameters->>'compliance_floor')::INTEGER
           + (ts.resolved_parameters->>'growth_floor')::INTEGER
           + (ts.resolved_parameters->>'reserve_floor')::INTEGER <> 300
        ))
     OR (ts.turn_number = 5 AND (
           (ts.resolved_parameters->>'equity_dilution_pct')::INTEGER < 22
           OR (ts.resolved_parameters->>'equity_dilution_pct')::INTEGER > 28
        ));
  IF v_bad_bounds > 0 THEN
    RAISE EXCEPTION 'Found % scenarios outside fairness bounds', v_bad_bounds;
  END IF;

  -- Start R1 -> regeneration blocked
  PERFORM public.transition_event_phase('R1_ACTIVE');
  BEGIN
    PERFORM public.initialize_round_one_team_scenarios();
    RAISE EXCEPTION 'Expected INVALID_PHASE after R1 start';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%INVALID_PHASE%' THEN RAISE; END IF;
  END;

  -- Open Turn 1 and inspect Role Fog of War + Cross-Team Variation
  PERFORM public.set_r1_turn_state(1, NOW() + INTERVAL '60 seconds');

  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  v_ceo_view := public.get_my_turn_view(1);
  PERFORM set_config('request.jwt.claim.sub', v_a_cto::text, true);
  v_cto_view := public.get_my_turn_view(1);
  PERFORM set_config('request.jwt.claim.sub', v_a_cfo::text, true);
  v_cfo_view := public.get_my_turn_view(1);
  PERFORM set_config('request.jwt.claim.sub', v_a_cmo::text, true);
  v_cmo_view := public.get_my_turn_view(1);

  IF (v_ceo_view->'intel') ? 'runway_impact'
     OR NOT ((v_cfo_view->'intel') ? 'runway_impact')
     OR NOT ((v_cto_view->'intel') ? 'stability_impact')
     OR NOT ((v_cmo_view->'intel') ? 'users_impact') THEN
    RAISE EXCEPTION 'Fog of War role slice failure';
  END IF;

  -- Team A and Team B both choose AUTO_SCALE and resolve -> each mutates by its own persisted parameters
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  PERFORM public.submit_r1_decision(1, '{"option_id":"AUTO_SCALE"}'::jsonb);
  PERFORM set_config('request.jwt.claim.sub', v_a_cto::text, true);
  PERFORM public.cosign_r1_decision(1);

  PERFORM set_config('request.jwt.claim.sub', v_b_ceo::text, true);
  v_b_view := public.get_my_turn_view(1);
  PERFORM public.submit_r1_decision(1, '{"option_id":"AUTO_SCALE"}'::jsonb);
  PERFORM set_config('request.jwt.claim.sub', v_b_cto::text, true);
  PERFORM public.cosign_r1_decision(1);

  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  UPDATE public.event_state SET turn_ends_at = NOW() - INTERVAL '1 second' WHERE id = 1;
  PERFORM public.resolve_r1_turn(1);

  SELECT 1000.00 + (resolution_rules->'options'->'AUTO_SCALE'->>'runway')::NUMERIC,
         500 + (resolution_rules->'options'->'AUTO_SCALE'->>'users')::INTEGER
  INTO v_exp_runway_a, v_exp_users_a
  FROM public.r1_team_scenarios WHERE team_id = v_ta AND turn_number = 1;

  SELECT 1000.00 + (resolution_rules->'options'->'AUTO_SCALE'->>'runway')::NUMERIC,
         500 + (resolution_rules->'options'->'AUTO_SCALE'->>'users')::INTEGER
  INTO v_exp_runway_b, v_exp_users_b
  FROM public.r1_team_scenarios WHERE team_id = v_tb AND turn_number = 1;

  SELECT r1_runway, r1_users INTO v_act_runway_a, v_act_users_a FROM public.teams WHERE id = v_ta;
  SELECT r1_runway, r1_users INTO v_act_runway_b, v_act_users_b FROM public.teams WHERE id = v_tb;

  IF v_act_runway_a <> v_exp_runway_a OR v_act_users_a <> v_exp_users_a
     OR v_act_runway_b <> v_exp_runway_b OR v_act_users_b <> v_exp_users_b THEN
    RAISE EXCEPTION 'Resolution mismatch against persisted team scenarios';
  END IF;

  RAISE NOTICE 'ALL EWE-018 LIVE SQL VERIFICATION CHECKS PASSED';
END $$;

ROLLBACK;
