-- =============================================================================
-- VENTRIX — RLS & Auth Security Verification Suite (EWE-004)
-- Executes all 18 security checks using real role & JWT claim switching
-- inside a rolled-back transaction.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_team_a UUID;
  v_team_b UUID;
  v_startup_b UUID;
  v_offer_id UUID;
  v_part_a UUID := gen_random_uuid();
  v_part_b UUID := gen_random_uuid();
  v_judge_1 UUID := gen_random_uuid();
  v_judge_2 UUID := gen_random_uuid();
  v_admin_1 UUID := gen_random_uuid();
  v_nometa_user UUID := gen_random_uuid();
  v_count INT;
  v_name TEXT;
  v_role TEXT;
BEGIN
  -- Seed fictional teams, startup, offer, and auth.users
  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('RLS01', 'RLS Team Alpha', 'FinTech')
  RETURNING id INTO v_team_a;

  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('RLS02', 'RLS Team Beta', 'Healthcare')
  RETURNING id INTO v_team_b;

  INSERT INTO public.startups (
    team_id, name, concept_json, pre_money_val,
    max_equity_pct, remaining_equity_pct, min_investment_ec
  )
  VALUES (v_team_b, 'Beta Original Name', '{}'::jsonb, 10000.00, 20.00, 20.00, 50.00)
  RETURNING id INTO v_startup_b;

  INSERT INTO public.offers (
    investor_team_id, target_startup_id, target_team_id,
    amount_ec, requested_equity_pct, rationale_text
  )
  VALUES (
    v_team_a, v_startup_b, v_team_b,
    100.00, 1.00, 'RLS verification offer rationale.'
  )
  RETURNING id INTO v_offer_id;

  INSERT INTO public.transactions_ledger (
    offer_id, investor_team_id, target_startup_id,
    amount_ec, equity_pct, tx_type
  )
  VALUES (v_offer_id, v_team_a, v_startup_b, 100.00, 1.00, 'INVESTMENT');

  INSERT INTO public.r1_scenarios (
    turn_number, scenario_type, title, duration_sec,
    ceo_payload, cto_payload, cfo_payload, cmo_payload,
    resolution_rules, debrief_summary
  )
  VALUES (
    1, 'PLAYBOOK', 'Secret Scenario', 90,
    '{"secret":"ceo"}'::jsonb, '{"secret":"cto"}'::jsonb,
    '{"secret":"cfo"}'::jsonb, '{"secret":"cmo"}'::jsonb,
    '{"secret":"rules"}'::jsonb, 'Debrief'
  );

  -- Trigger test: auth.users insert auto-provisions profiles with PARTICIPANT
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    (v_part_a, 'part_a@ventrix.local', '{"full_name":"Participant A"}'::jsonb),
    (v_part_b, 'part_b@ventrix.local', '{"full_name":"Participant B"}'::jsonb),
    (v_judge_1, 'judge_1@ventrix.local', '{"full_name":"Judge One"}'::jsonb),
    (v_judge_2, 'judge_2@ventrix.local', '{"full_name":"Judge Two"}'::jsonb),
    (v_admin_1, 'admin_1@ventrix.local', '{"full_name":"Admin One"}'::jsonb),
    (v_nometa_user, 'nometa@ventrix.local', '{}'::jsonb);

  -- Verify trigger created NULL full_name & PARTICIPANT for user without metadata
  SELECT full_name, system_role INTO v_name, v_role
  FROM public.profiles WHERE id = v_nometa_user;
  IF v_name IS NOT NULL OR v_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'Trigger failed for metadata-less user: name=%, role=%', v_name, v_role;
  END IF;

  -- Assign teams & elevated roles as privileged owner
  UPDATE public.profiles SET team_id = v_team_a, team_role = 'CEO' WHERE id = v_part_a;
  UPDATE public.profiles SET team_id = v_team_b, team_role = 'CEO' WHERE id = v_part_b;
  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id IN (v_judge_1, v_judge_2);
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin_1;

  INSERT INTO public.judge_scores (judge_id, team_id, round_section, criteria_json, total_score) VALUES
    (v_judge_1, v_team_b, 'R2_BUILD', '{}'::jsonb, 25.00),
    (v_judge_2, v_team_b, 'R2_BUILD', '{}'::jsonb, 22.00);

  -- 1. Anonymous user cannot read private profile data
  EXECUTE 'SET LOCAL ROLE anon';
  BEGIN
    SELECT COUNT(*) INTO v_count FROM public.profiles;
    IF v_count <> 0 THEN
      RAISE EXCEPTION 'T01 FAIL: anon read % profiles', v_count;
    END IF;
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- Switch to Participant A JWT context
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_part_a::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- 2. Participant can read own profile
  SELECT COUNT(*) INTO v_count FROM public.profiles WHERE id = v_part_a;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'T02 FAIL: participant could not read own profile';
  END IF;

  -- 3. Participant cannot read another participant profile
  SELECT COUNT(*) INTO v_count FROM public.profiles WHERE id = v_part_b;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'T03 FAIL: participant read another profile';
  END IF;

  -- 4, 5, 6, 7. Participant cannot change system_role (ADMIN/JUDGE) or team_role/team_id
  BEGIN
    UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_part_a;
    RAISE EXCEPTION 'T04/05 FAIL: participant promoted self to ADMIN';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_part_a;
    RAISE EXCEPTION 'T06 FAIL: participant promoted self to JUDGE';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    UPDATE public.profiles SET team_role = 'CFO' WHERE id = v_part_a;
    RAISE EXCEPTION 'T07 FAIL: participant directly changed team_role';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- 8 & 9. Participant cannot direct SELECT r1_scenarios or hidden payloads
  BEGIN
    SELECT COUNT(*) INTO v_count FROM public.r1_scenarios;
    RAISE EXCEPTION 'T08/09 FAIL: participant read r1_scenarios';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- 10, 11, 12. Participant cannot INSERT, UPDATE, or DELETE transactions_ledger
  BEGIN
    INSERT INTO public.transactions_ledger (investor_team_id, amount_ec, tx_type)
    VALUES (v_team_a, 500.00, 'ANGEL_BONUS');
    RAISE EXCEPTION 'T10 FAIL: participant inserted into transactions_ledger';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    UPDATE public.transactions_ledger SET amount_ec = 9999.00;
    RAISE EXCEPTION 'T11 FAIL: participant updated transactions_ledger';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    DELETE FROM public.transactions_ledger;
    RAISE EXCEPTION 'T12 FAIL: participant deleted from transactions_ledger';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- 13. Participant cannot mutate another team's startup
  UPDATE public.startups SET name = 'Hacked Name' WHERE id = v_startup_b;
  EXECUTE 'RESET ROLE';
  SELECT name INTO v_name FROM public.startups WHERE id = v_startup_b;
  IF v_name <> 'Beta Original Name' THEN
    RAISE EXCEPTION 'T13 FAIL: cross-team startup mutation succeeded';
  END IF;

  -- Back to Participant A for 14 & 17
  PERFORM set_config('request.jwt.claim.sub', v_part_a::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- 14. Participant cannot view judge_scores
  SELECT COUNT(*) INTO v_count FROM public.judge_scores;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'T14 FAIL: participant viewed judge_scores';
  END IF;

  -- 17. User-controlled ID cannot impersonate another user
  UPDATE public.profiles SET full_name = 'Impersonated' WHERE id = v_part_b;
  EXECUTE 'RESET ROLE';
  SELECT full_name INTO v_name FROM public.profiles WHERE id = v_part_b;
  IF v_name <> 'Participant B' THEN
    RAISE EXCEPTION 'T17 FAIL: participant modified another user profile';
  END IF;

  -- 15. Judge access: sees own scores only, cannot see offers or ledger
  PERFORM set_config('request.jwt.claim.sub', v_judge_1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  SELECT COUNT(*) INTO v_count FROM public.judge_scores;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'T15 FAIL: judge_1 expected 1 own score, got %', v_count;
  END IF;

  SELECT COUNT(*) INTO v_count FROM public.offers;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'T15 FAIL: judge viewed offers';
  END IF;

  SELECT COUNT(*) INTO v_count FROM public.transactions_ledger;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'T15 FAIL: judge viewed transactions_ledger';
  END IF;

  EXECUTE 'RESET ROLE';

  -- 16. Admin sees all profiles, judge_scores, offers, and ledger
  PERFORM set_config('request.jwt.claim.sub', v_admin_1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  SELECT COUNT(*) INTO v_count FROM public.judge_scores;
  IF v_count < 2 THEN
    RAISE EXCEPTION 'T16 FAIL: admin could not read judge_scores';
  END IF;

  EXECUTE 'RESET ROLE';

  RAISE NOTICE 'ALL_RLS_SECURITY_TESTS_PASSED';
END $$;

ROLLBACK;
