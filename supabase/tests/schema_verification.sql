-- =============================================================================
-- VENTRIX — Schema & Constraint Verification Script (EWE-003R1)
-- Executes all 26 live database invariant tests inside a rolled-back transaction.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_count INT;
  v_team_a UUID;
  v_team_b UUID;
  v_user_1 UUID := gen_random_uuid();
  v_user_2 UUID := gen_random_uuid();
  v_judge_1 UUID := gen_random_uuid();
  v_startup_b UUID;
  v_offer_id UUID;
  v_post_val NUMERIC(14, 2);
  v_old_ts TIMESTAMPTZ := '2020-01-01T00:00:00Z';
  v_new_ts TIMESTAMPTZ;
BEGIN
  -- 1. event_state singleton exists
  SELECT COUNT(*) INTO v_count FROM public.event_state WHERE id = 1;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'T01 FAIL: Expected singleton event_state row, got %', v_count;
  END IF;

  -- 2. duplicate event_state row rejected
  BEGIN
    INSERT INTO public.event_state (id) VALUES (2);
    RAISE EXCEPTION 'T02 FAIL: Expected CHECK (id = 1) failure on event_state';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 3. valid team creation accepted
  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('VTX01', 'Alpha FinTech', 'FinTech')
  RETURNING id INTO v_team_a;

  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('VTX02', 'Beta Health', 'Healthcare')
  RETURNING id INTO v_team_b;

  -- 4. duplicate team_code rejected even when team name differs
  BEGIN
    INSERT INTO public.teams (team_code, name, domain)
    VALUES ('VTX01', 'Different Name Team', 'Education');
    RAISE EXCEPTION 'T04 FAIL: Expected unique_violation on duplicate team_code';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- 5. duplicate team name rejected even when team_code differs
  BEGIN
    INSERT INTO public.teams (team_code, name, domain)
    VALUES ('VTX99', 'Alpha FinTech', 'Education');
    RAISE EXCEPTION 'T05 FAIL: Expected unique_violation on duplicate team name';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- 6. invalid team domain rejected
  BEGIN
    INSERT INTO public.teams (team_code, name, domain)
    VALUES ('BAD01', 'Bad Domain Team', 'Crypto');
    RAISE EXCEPTION 'T06 FAIL: Expected check_violation on invalid domain';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 7. negative available_ec rejected
  BEGIN
    UPDATE public.teams SET available_ec = -1.00 WHERE id = v_team_a;
    RAISE EXCEPTION 'T07 FAIL: Expected check_violation on negative available_ec';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 8. negative reserved_ec rejected
  BEGIN
    UPDATE public.teams SET reserved_ec = -0.01 WHERE id = v_team_a;
    RAISE EXCEPTION 'T08 FAIL: Expected check_violation on negative reserved_ec';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 9. r1_stability > 100 rejected
  BEGIN
    UPDATE public.teams SET r1_stability = 101 WHERE id = v_team_a;
    RAISE EXCEPTION 'T09 FAIL: Expected check_violation on r1_stability > 100';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 10. r1_equity < 0 rejected
  BEGIN
    UPDATE public.teams SET r1_equity = -1 WHERE id = v_team_a;
    RAISE EXCEPTION 'T10 FAIL: Expected check_violation on r1_equity < 0';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- Seed temporary auth.users inside rolled-back tx for profiles & judge_scores tests
  INSERT INTO auth.users (id, email) VALUES
    (v_user_1, 'test_u1@ventrix.local'),
    (v_user_2, 'test_u2@ventrix.local'),
    (v_judge_1, 'test_j1@ventrix.local');

  INSERT INTO public.profiles (id, full_name, system_role, team_id, team_role)
  VALUES (v_user_1, 'Test CEO', 'PARTICIPANT', v_team_a, 'CEO');

  -- 11. duplicate team role rejected
  BEGIN
    INSERT INTO public.profiles (id, full_name, system_role, team_id, team_role)
    VALUES (v_user_2, 'Duplicate CEO', 'PARTICIPANT', v_team_a, 'CEO');
    RAISE EXCEPTION 'T11 FAIL: Expected unique_violation on duplicate (team_id, team_role)';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- 12. duplicate R1 team/turn submission rejected
  INSERT INTO public.r1_scenarios (
    turn_number, scenario_type, title, duration_sec,
    ceo_payload, cto_payload, cfo_payload, cmo_payload,
    resolution_rules, debrief_summary
  )
  VALUES (
    1, 'PLAYBOOK', 'Test Turn 1', 90,
    '{}'::jsonb, '{}'::jsonb, '{}'::jsonb, '{}'::jsonb,
    '{}'::jsonb, 'Test debrief'
  );

  INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload)
  VALUES (v_team_a, 1, '{"card":"A"}'::jsonb);

  BEGIN
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload)
    VALUES (v_team_a, 1, '{"card":"B"}'::jsonb);
    RAISE EXCEPTION 'T12 FAIL: Expected unique_violation on duplicate (team_id, turn_number)';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- 13. startup with invalid pre-money valuation rejected
  BEGIN
    INSERT INTO public.startups (
      team_id, name, concept_json, pre_money_val,
      max_equity_pct, remaining_equity_pct, min_investment_ec
    )
    VALUES (
      v_team_a, 'Zero PreMoney', '{}'::jsonb, 0.00, 20.00, 20.00, 50.00
    );
    RAISE EXCEPTION 'T13 FAIL: Expected check_violation on pre_money_val <= 0';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 14. startup max equity > 49 rejected
  BEGIN
    INSERT INTO public.startups (
      team_id, name, concept_json, pre_money_val,
      max_equity_pct, remaining_equity_pct, min_investment_ec
    )
    VALUES (
      v_team_a, 'Over Equity', '{}'::jsonb, 10000.00, 50.00, 50.00, 50.00
    );
    RAISE EXCEPTION 'T14 FAIL: Expected check_violation on max_equity_pct > 49';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 15. remaining equity greater than maximum equity rejected
  BEGIN
    INSERT INTO public.startups (
      team_id, name, concept_json, pre_money_val,
      max_equity_pct, remaining_equity_pct, min_investment_ec
    )
    VALUES (
      v_team_a, 'Over Remaining', '{}'::jsonb, 10000.00, 20.00, 25.00, 50.00
    );
    RAISE EXCEPTION 'T15 FAIL: Expected check_violation on remaining_equity_pct > max_equity_pct';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 16. minimum investment below 50 rejected
  BEGIN
    INSERT INTO public.startups (
      team_id, name, concept_json, pre_money_val,
      max_equity_pct, remaining_equity_pct, min_investment_ec
    )
    VALUES (
      v_team_a, 'Low Min Inv', '{}'::jsonb, 10000.00, 20.00, 20.00, 49.99
    );
    RAISE EXCEPTION 'T16 FAIL: Expected check_violation on min_investment_ec < 50';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 25. post-money generated calculation: 10000.00 + 20.00% -> 12500.00
  INSERT INTO public.startups (
    team_id, name, concept_json, pre_money_val,
    max_equity_pct, remaining_equity_pct, min_investment_ec
  )
  VALUES (
    v_team_b, 'Beta Health AI', '{"summary":"Test"}'::jsonb,
    10000.00, 20.00, 20.00, 50.00
  )
  RETURNING id, post_money_val INTO v_startup_b, v_post_val;

  IF v_post_val <> 12500.00 THEN
    RAISE EXCEPTION 'T25 FAIL: Expected post_money_val 12500.00, got %', v_post_val;
  END IF;

  -- 17. self-investment offer rejected
  BEGIN
    INSERT INTO public.offers (
      investor_team_id, target_startup_id, target_team_id,
      amount_ec, requested_equity_pct, rationale_text
    )
    VALUES (
      v_team_b, v_startup_b, v_team_b,
      100.00, 1.00, 'Self investment should fail immediately.'
    );
    RAISE EXCEPTION 'T17 FAIL: Expected check_violation on self-investment';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 18. zero investment amount rejected
  BEGIN
    INSERT INTO public.offers (
      investor_team_id, target_startup_id, target_team_id,
      amount_ec, requested_equity_pct, rationale_text
    )
    VALUES (
      v_team_a, v_startup_b, v_team_b,
      0.00, 1.00, 'Zero amount should fail immediately.'
    );
    RAISE EXCEPTION 'T18 FAIL: Expected check_violation on zero amount_ec';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 19. negative investment amount rejected
  BEGIN
    INSERT INTO public.offers (
      investor_team_id, target_startup_id, target_team_id,
      amount_ec, requested_equity_pct, rationale_text
    )
    VALUES (
      v_team_a, v_startup_b, v_team_b,
      -50.00, 1.00, 'Negative amount should fail immediately.'
    );
    RAISE EXCEPTION 'T19 FAIL: Expected check_violation on negative amount_ec';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 20. rationale shorter than PRD minimum (15 chars) rejected
  BEGIN
    INSERT INTO public.offers (
      investor_team_id, target_startup_id, target_team_id,
      amount_ec, requested_equity_pct, rationale_text
    )
    VALUES (
      v_team_a, v_startup_b, v_team_b,
      100.00, 1.00, 'Too short'
    );
    RAISE EXCEPTION 'T20 FAIL: Expected check_violation on rationale_text < 15 chars';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- Valid offer for ledger & trigger tests
  INSERT INTO public.offers (
    investor_team_id, target_startup_id, target_team_id,
    amount_ec, requested_equity_pct, rationale_text, updated_at
  )
  VALUES (
    v_team_a, v_startup_b, v_team_b,
    250.00, 2.00, 'Strong clinical workflow moat and unit economics.', v_old_ts
  )
  RETURNING id INTO v_offer_id;

  -- 26. updated_at trigger behaves correctly on UPDATE
  UPDATE public.offers SET status = 'WITHDRAWN' WHERE id = v_offer_id
  RETURNING updated_at INTO v_new_ts;

  IF v_new_ts <= v_old_ts THEN
    RAISE EXCEPTION 'T26 FAIL: Expected updated_at trigger to advance timestamp from %, got %', v_old_ts, v_new_ts;
  END IF;

  -- 21. duplicate judge/team/round score rejected
  INSERT INTO public.profiles (id, full_name, system_role)
  VALUES (v_judge_1, 'Judge One', 'JUDGE');

  INSERT INTO public.judge_scores (judge_id, team_id, round_section, criteria_json, total_score)
  VALUES (v_judge_1, v_team_b, 'R2_BUILD', '{"proto":8}'::jsonb, 24.00);

  BEGIN
    INSERT INTO public.judge_scores (judge_id, team_id, round_section, criteria_json, total_score)
    VALUES (v_judge_1, v_team_b, 'R2_BUILD', '{"proto":9}'::jsonb, 25.00);
    RAISE EXCEPTION 'T21 FAIL: Expected unique_violation on duplicate (judge_id, team_id, round_section)';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- 22. INVESTMENT ledger record without offer rejected
  BEGIN
    INSERT INTO public.transactions_ledger (
      offer_id, investor_team_id, target_startup_id,
      amount_ec, equity_pct, tx_type
    )
    VALUES (
      NULL, v_team_a, v_startup_b,
      250.00, 2.00, 'INVESTMENT'
    );
    RAISE EXCEPTION 'T22 FAIL: Expected check_violation on INVESTMENT without offer_id';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  -- 23. valid ANGEL_BONUS with NULL offer accepted
  INSERT INTO public.transactions_ledger (
    offer_id, investor_team_id, target_startup_id,
    amount_ec, equity_pct, tx_type, approved_by, notes
  )
  VALUES (
    NULL, v_team_a, NULL,
    150.00, NULL, 'ANGEL_BONUS', 'ADMIN_TEST', 'Fictional test bonus'
  );

  -- 24. invalid transaction type rejected
  BEGIN
    INSERT INTO public.transactions_ledger (
      offer_id, investor_team_id, target_startup_id,
      amount_ec, equity_pct, tx_type
    )
    VALUES (
      v_offer_id, v_team_a, v_startup_b,
      100.00, 1.00, 'INVALID_TX'
    );
    RAISE EXCEPTION 'T24 FAIL: Expected check_violation on invalid tx_type';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;

  RAISE NOTICE 'ALL_26_SCHEMA_VERIFICATION_TESTS_PASSED';
END $$;

ROLLBACK;
