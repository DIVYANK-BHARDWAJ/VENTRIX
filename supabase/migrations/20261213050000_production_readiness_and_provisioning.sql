-- EWE-017: Pre-Event Readiness Check & Admin Team Provisioning RPCs

CREATE OR REPLACE FUNCTION public.admin_provision_teams(
  p_teams JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_phase TEXT;
  v_inserted INTEGER := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT es.phase INTO v_phase FROM public.event_state es WHERE es.id = 1 FOR UPDATE;
  IF v_phase IS DISTINCT FROM 'LOBBY' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF p_teams IS NULL OR jsonb_typeof(p_teams) <> 'array' OR jsonb_array_length(p_teams) = 0 THEN
    RAISE EXCEPTION 'INVALID_TEAM_BATCH' USING ERRCODE = 'P0001';
  END IF;

  WITH rows_in AS (
    SELECT
      BTRIM(elem->>'team_code') AS team_code,
      BTRIM(elem->>'name') AS name,
      BTRIM(elem->>'domain') AS domain
    FROM jsonb_array_elements(p_teams) AS elem
  ),
  ins AS (
    INSERT INTO public.teams (team_code, name, domain, status)
    SELECT r.team_code, r.name, r.domain, 'ACTIVE_R1'
    FROM rows_in r
    RETURNING id
  )
  SELECT COUNT(*)::INTEGER INTO v_inserted FROM ins;

  RETURN jsonb_build_object(
    'inserted_count', v_inserted
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_provision_teams(JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_provision_teams(JSONB) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_pre_event_readiness()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_team_count INTEGER := 0;
  v_invalid_codes INTEGER := 0;
  v_admin_count INTEGER := 0;
  v_judge_count INTEGER := 0;
  v_dup_roles INTEGER := 0;
  v_r1_fin INTEGER := 0;
  v_r2_fin INTEGER := 0;
  v_r3_wal INTEGER := 0;
  v_r3_seq INTEGER := 0;
  v_offers_cnt INTEGER := 0;
  v_ledger_cnt INTEGER := 0;
  v_final_cnt INTEGER := 0;
  v_ready BOOLEAN := TRUE;
  v_checks JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  SELECT COUNT(*)::INTEGER INTO v_team_count FROM public.teams;
  SELECT COUNT(*)::INTEGER INTO v_invalid_codes FROM public.teams WHERE team_code IS NULL OR BTRIM(team_code) = '';
  SELECT COUNT(*)::INTEGER INTO v_admin_count FROM public.profiles WHERE system_role = 'ADMIN';
  SELECT COUNT(*)::INTEGER INTO v_judge_count FROM public.profiles WHERE system_role = 'JUDGE';
  SELECT COUNT(*)::INTEGER INTO v_dup_roles FROM (
    SELECT team_id, team_role FROM public.profiles WHERE team_id IS NOT NULL AND team_role IS NOT NULL GROUP BY team_id, team_role HAVING COUNT(*) > 1
  ) d;
  SELECT COUNT(*)::INTEGER INTO v_r1_fin FROM public.r1_finalizations;
  SELECT COUNT(*)::INTEGER INTO v_r2_fin FROM public.r2_finalizations;
  SELECT COUNT(*)::INTEGER INTO v_r3_wal FROM public.r3_wallet_initializations;
  SELECT COUNT(*)::INTEGER INTO v_r3_seq FROM public.r3_pitch_sequence;
  SELECT COUNT(*)::INTEGER INTO v_offers_cnt FROM public.offers;
  SELECT COUNT(*)::INTEGER INTO v_ledger_cnt FROM public.transactions_ledger;
  SELECT COUNT(*)::INTEGER INTO v_final_cnt FROM public.final_results;

  v_ready := (
    v_state.phase = 'LOBBY'
    AND v_team_count > 0
    AND v_invalid_codes = 0
    AND v_admin_count >= 1
    AND v_dup_roles = 0
    AND v_r1_fin = 0
    AND v_r2_fin = 0
    AND v_r3_wal = 0
    AND v_r3_seq = 0
    AND v_offers_cnt = 0
    AND v_ledger_cnt = 0
    AND v_final_cnt = 0
    AND NOT v_state.wallets_frozen
  );

  v_checks := jsonb_build_array(
    jsonb_build_object('check', 'event_state_lobby', 'status', CASE WHEN v_state.phase = 'LOBBY' THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'team_count_nonzero', 'status', CASE WHEN v_team_count > 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'admin_count_min_1', 'status', CASE WHEN v_admin_count >= 1 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'judge_count_min_1', 'status', CASE WHEN v_judge_count >= 1 THEN 'PASS' ELSE 'WARN' END),
    jsonb_build_object('check', 'valid_team_codes', 'status', CASE WHEN v_invalid_codes = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_duplicate_roles', 'status', CASE WHEN v_dup_roles = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_stale_r1_finalization', 'status', CASE WHEN v_r1_fin = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_stale_r2_finalization', 'status', CASE WHEN v_r2_fin = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_r3_wallets_initialized', 'status', CASE WHEN v_r3_wal = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_pitch_sequence_initialized', 'status', CASE WHEN v_r3_seq = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_offers_or_ledger_residue', 'status', CASE WHEN v_offers_cnt = 0 AND v_ledger_cnt = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'no_final_results', 'status', CASE WHEN v_final_cnt = 0 THEN 'PASS' ELSE 'FAIL' END),
    jsonb_build_object('check', 'wallets_not_frozen', 'status', CASE WHEN NOT v_state.wallets_frozen THEN 'PASS' ELSE 'FAIL' END)
  );

  RETURN jsonb_build_object(
    'status', CASE WHEN v_ready THEN 'READY' ELSE 'NOT_READY' END,
    'counts', jsonb_build_object(
      'teams', v_team_count,
      'admins', v_admin_count,
      'judges', v_judge_count
    ),
    'checks', v_checks
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_pre_event_readiness() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_pre_event_readiness() TO authenticated;
