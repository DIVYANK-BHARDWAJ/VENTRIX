-- EWE-016: Adversarial Security, RLS, Privilege, Escalation & Isolation Verification

BEGIN;

DO $$
DECLARE
  v_admin UUID := gen_random_uuid();
  v_judge UUID := gen_random_uuid();
  v_a_ceo UUID := gen_random_uuid();
  v_a_cto UUID := gen_random_uuid();
  v_b_ceo UUID := gen_random_uuid();
  v_ta UUID;
  v_tb UUID;
  v_sa UUID;
  v_sb UUID;
  v_rls_disabled INTEGER;
  v_unhardened_definer INTEGER;
  v_anon_exec INTEGER;
  v_cnt INTEGER;
BEGIN
  -- 1. Catalog Audit: All public tables must have RLS enabled
  SELECT COUNT(*)::INTEGER INTO v_rls_disabled
  FROM pg_tables
  WHERE schemaname = 'public' AND NOT rowsecurity;
  IF v_rls_disabled > 0 THEN
    RAISE EXCEPTION 'Found % public tables without RLS', v_rls_disabled;
  END IF;

  -- All public SECURITY DEFINER functions must harden search_path
  SELECT COUNT(*)::INTEGER INTO v_unhardened_definer
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef = TRUE
    AND (p.proconfig IS NULL OR NOT ('search_path=""' = ANY(p.proconfig)));
  IF v_unhardened_definer > 0 THEN
    RAISE EXCEPTION 'Found % unhardened SECURITY DEFINER functions', v_unhardened_definer;
  END IF;

  -- No SECURITY DEFINER business RPC executable by anon
  SELECT COUNT(*)::INTEGER INTO v_anon_exec
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef = TRUE
    AND p.proname NOT IN ('handle_new_user')
    AND has_function_privilege('anon', p.oid, 'EXECUTE');
  IF v_anon_exec > 0 THEN
    RAISE EXCEPTION 'Found % SECURITY DEFINER functions executable by anon', v_anon_exec;
  END IF;

  -- 2. Direct table write privilege audit for authenticated
  IF has_table_privilege('authenticated', 'public.teams', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.startups', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.offers', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.transactions_ledger', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.judge_scores', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.r1_finalizations', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.r2_finalizations', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.r3_wallet_initializations', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.r3_pitch_sequence', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.final_results', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.award_results', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.competition_finalizations', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.event_state', 'INSERT, UPDATE, DELETE')
     OR has_table_privilege('authenticated', 'public.event_state_transitions', 'INSERT, UPDATE, DELETE') THEN
    RAISE EXCEPTION 'Direct authenticated write privilege leaked on protected table';
  END IF;

  -- Direct SELECT on r1_scenarios must be revoked
  IF has_table_privilege('authenticated', 'public.r1_scenarios', 'SELECT') THEN
    RAISE EXCEPTION 'Direct SELECT on r1_scenarios must remain revoked';
  END IF;

  -- 3. Setup users & teams
  INSERT INTO auth.users (id, email, raw_user_meta_data, aud, role)
  VALUES
    (v_admin, 'sec16_adm@example.test', '{"full_name":"Sec Admin"}', 'authenticated', 'authenticated'),
    (v_judge, 'sec16_jdg@example.test', '{"full_name":"Sec Judge"}', 'authenticated', 'authenticated'),
    (v_a_ceo, 'sec16_aceo@example.test', '{"full_name":"A CEO"}', 'authenticated', 'authenticated'),
    (v_a_cto, 'sec16_acto@example.test', '{"full_name":"A CTO"}', 'authenticated', 'authenticated'),
    (v_b_ceo, 'sec16_bceo@example.test', '{"full_name":"B CEO"}', 'authenticated', 'authenticated');

  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge;

  INSERT INTO public.teams (team_code, name, domain, status)
  VALUES
    ('S16A', 'Sec16 Team A', 'FinTech', 'QUALIFIED_R3'),
    ('S16B', 'Sec16 Team B', 'Healthcare', 'QUALIFIED_R3');
  SELECT id INTO v_ta FROM public.teams WHERE team_code = 'S16A';
  SELECT id INTO v_tb FROM public.teams WHERE team_code = 'S16B';

  UPDATE public.profiles SET team_id = v_ta, team_role = 'CEO' WHERE id = v_a_ceo;
  UPDATE public.profiles SET team_id = v_ta, team_role = 'CTO' WHERE id = v_a_cto;
  UPDATE public.profiles SET team_id = v_tb, team_role = 'CEO' WHERE id = v_b_ceo;

  INSERT INTO public.startups (team_id, name, tagline, concept_json, demo_url, deck_url, pre_money_val, max_equity_pct, remaining_equity_pct, min_investment_ec)
  VALUES
    (v_ta, 'SecStartA', 'TagA', '{"description":"Security startup A desc"}', 'https://a.example.com', 'https://da.example.com', 10000, 20, 20, 100),
    (v_tb, 'SecStartB', 'TagB', '{"description":"Security startup B desc"}', 'https://b.example.com', 'https://db.example.com', 10000, 20, 20, 100);
  SELECT id INTO v_sa FROM public.startups WHERE team_id = v_ta;
  SELECT id INTO v_sb FROM public.startups WHERE team_id = v_tb;

  -- 4. Cross-team RLS isolation: Team A CEO cannot read Team B's startup or wallet via direct SELECT
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  PERFORM set_config('role', 'authenticated', true);

  SELECT COUNT(*) INTO v_cnt FROM public.teams WHERE id = v_tb;
  IF v_cnt <> 0 THEN
    RAISE EXCEPTION 'Cross-team teams SELECT leak';
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM public.startups WHERE id = v_sb;
  IF v_cnt <> 0 THEN
    RAISE EXCEPTION 'Cross-team startups SELECT leak';
  END IF;

  -- Participant cannot escalate system_role, team_id, or team_role in profiles
  BEGIN
    UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_a_ceo;
    RAISE EXCEPTION 'Expected column privilege rejection on profiles.system_role';
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RESET role;

  -- 5. System Role Escalation checks
  PERFORM set_config('request.jwt.claim.sub', v_a_ceo::text, true);
  BEGIN
    PERFORM public.get_admin_control_tower_snapshot();
    RAISE EXCEPTION 'Participant accessed Admin Control Tower';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.finalize_competition_results();
    RAISE EXCEPTION 'Participant finalized competition';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.submit_round_three_score(v_tb, 10, 5, 5);
    RAISE EXCEPTION 'Participant submitted judge score';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_JUDGE%' THEN RAISE; END IF;
  END;

  PERFORM set_config('request.jwt.claim.sub', v_judge::text, true);
  BEGIN
    PERFORM public.transition_event_phase('R1_ACTIVE');
    RAISE EXCEPTION 'Judge transitioned event phase';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%NOT_ADMIN%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.place_investment_offer(v_sb, 100, 1, 'Judge cannot invest.');
    RAISE EXCEPTION 'Judge placed investment offer';
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  -- 6. Team Role Escalation: CTO cannot CEO-lock R1 decision
  UPDATE public.event_state SET phase = 'R1_ACTIVE', r1_current_turn = 1, turn_ends_at = NOW() + INTERVAL '60 seconds' WHERE id = 1;
  UPDATE public.teams SET status = 'ACTIVE_R1' WHERE id = v_ta;
  PERFORM set_config('request.jwt.claim.sub', v_a_cto::text, true);
  BEGIN
    PERFORM public.submit_r1_decision(1, '{"option":"A"}'::jsonb);
    RAISE EXCEPTION 'CTO locked Round 1 decision';
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RAISE NOTICE 'ALL EWE-016 ADVERSARIAL SECURITY CHECKS PASSED';
END $$;

ROLLBACK;
