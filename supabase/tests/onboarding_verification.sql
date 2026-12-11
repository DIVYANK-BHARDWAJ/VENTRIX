-- =============================================================================
-- VENTRIX — Team Onboarding & Role-Claim Security Verification (EWE-005)
-- Executes inside a rolled-back transaction.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_team_1 UUID;
  v_team_2 UUID;
  v_part_1 UUID := gen_random_uuid();
  v_part_2 UUID := gen_random_uuid();
  v_judge UUID := gen_random_uuid();
  v_admin UUID := gen_random_uuid();
  v_res JSONB;
  v_avail JSONB;
  v_count INT;
BEGIN
  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('ONB01', 'Onboarding Alpha', 'FinTech')
  RETURNING id INTO v_team_1;

  INSERT INTO public.teams (team_code, name, domain)
  VALUES ('ONB02', 'Onboarding Beta', 'Healthcare')
  RETURNING id INTO v_team_2;

  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    (v_part_1, 'onb1@example.test', '{"full_name":"Onb One"}'::jsonb),
    (v_part_2, 'onb2@example.test', '{"full_name":"Onb Two"}'::jsonb),
    (v_judge, 'onbj@example.test', '{"full_name":"Onb Judge"}'::jsonb),
    (v_admin, 'onba@example.test', '{"full_name":"Onb Admin"}'::jsonb);

  UPDATE public.profiles SET system_role = 'JUDGE' WHERE id = v_judge;
  UPDATE public.profiles SET system_role = 'ADMIN' WHERE id = v_admin;

  -- 1. Anonymous cannot execute onboarding RPCs
  EXECUTE 'SET LOCAL ROLE anon';
  BEGIN
    PERFORM public.join_team_and_claim_role('ONB01', 'CEO');
    RAISE EXCEPTION 'T01 FAIL: anon called join_team_and_claim_role';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  EXECUTE 'RESET ROLE';

  -- 2. Judge cannot join team
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', v_judge::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.join_team_and_claim_role('ONB01', 'CEO');
    RAISE EXCEPTION 'T02 FAIL: judge joined team';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_PARTICIPANT%' THEN RAISE; END IF;
  END;
  EXECUTE 'RESET ROLE';

  -- 3. Admin cannot join team
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    PERFORM public.join_team_and_claim_role('ONB01', 'CEO');
    RAISE EXCEPTION 'T03 FAIL: admin joined team';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%NOT_PARTICIPANT%' THEN RAISE; END IF;
  END;
  EXECUTE 'RESET ROLE';

  -- Switch to Participant 1
  PERFORM set_config('request.jwt.claim.sub', v_part_1::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- 6. Invalid role rejected
  BEGIN
    PERFORM public.join_team_and_claim_role('ONB01', 'INTERN');
    RAISE EXCEPTION 'T06 FAIL: invalid role accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%INVALID_TEAM_ROLE%' THEN RAISE; END IF;
  END;

  -- 7. Invalid team code rejected
  BEGIN
    PERFORM public.join_team_and_claim_role('NOPE99', 'CEO');
    RAISE EXCEPTION 'T07 FAIL: invalid team code accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%TEAM_NOT_FOUND%' THEN RAISE; END IF;
  END;

  -- 4, 5, 17. Valid join returns only approved fields
  v_res := public.join_team_and_claim_role('ONB01', 'ceo');
  IF (v_res ->> 'team_id')::UUID <> v_team_1
     OR (v_res ->> 'team_name') <> 'Onboarding Alpha'
     OR (v_res ->> 'domain') <> 'FinTech'
     OR (v_res ->> 'team_role') <> 'CEO' THEN
    RAISE EXCEPTION 'T04/05/17 FAIL: unexpected RPC result %', v_res;
  END IF;

  -- 8, 9, 11. Already onboarded participant cannot join second team or claim second role
  BEGIN
    PERFORM public.join_team_and_claim_role('ONB02', 'CTO');
    RAISE EXCEPTION 'T08/09/11 FAIL: onboarded participant joined second team';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%ALREADY_ONBOARDED%' THEN RAISE; END IF;
  END;

  -- 12. Participant cannot bypass RPC via direct profiles UPDATE
  BEGIN
    UPDATE public.profiles SET team_id = v_team_2, team_role = 'CFO' WHERE id = v_part_1;
    RAISE EXCEPTION 'T12 FAIL: direct profile team/role update succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- 15 & 16. Participant reads own team only
  SELECT COUNT(*) INTO v_count FROM public.teams;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'T15/16 FAIL: expected 1 visible team, got %', v_count;
  END IF;

  -- Switch to Participant 2
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', v_part_2::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- 14. Role availability leaks no member identities
  v_avail := public.get_team_role_availability('ONB01');
  IF (v_avail -> 'roles' ->> 'CEO') <> 'TAKEN'
     OR (v_avail -> 'roles' ->> 'CTO') <> 'AVAILABLE'
     OR v_avail::text LIKE '%onb1%' THEN
    RAISE EXCEPTION 'T14 FAIL: unexpected availability payload %', v_avail;
  END IF;

  -- 13. Duplicate role claim rejected with ROLE_ALREADY_CLAIMED
  BEGIN
    PERFORM public.join_team_and_claim_role('ONB01', 'CEO');
    RAISE EXCEPTION 'T13 FAIL: duplicate CEO role claim succeeded';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%ROLE_ALREADY_CLAIMED%' THEN RAISE; END IF;
  END;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'ALL_ONBOARDING_SQL_TESTS_PASSED';
END $$;

ROLLBACK;
