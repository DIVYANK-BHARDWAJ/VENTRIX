-- EWE-011: Round 3 Wallet, Escrow & Trading Foundation
-- Implements:
-- - r3_wallet_initializations immutable audit table
-- - offers.idempotency_key unique index per investor team
-- - initialize_round_three_wallets(p_wallet_amount_ec)
-- - place_investment_offer(...)
-- - accept_investment_offer(p_offer_id)
-- - withdraw_or_reject_offer(p_offer_id)
-- - freeze_and_reconcile_market() + atomic R3_MARKET_FROZEN transition
-- - get_my_round_three_wallet(), get_my_round_three_offers(), get_admin_market_summary()

-- 1. Wallet Initialization Audit Table
CREATE TABLE public.r3_wallet_initializations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE RESTRICT,
  wallet_amount_ec NUMERIC(12, 2) NOT NULL CHECK (wallet_amount_ec > 0),
  finalist_count INTEGER NOT NULL CHECK (finalist_count >= 0),
  initialized_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.r3_wallet_initializations ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.r3_wallet_initializations FROM anon, authenticated;

CREATE POLICY r3_wallet_initializations_select_admin
  ON public.r3_wallet_initializations
  FOR SELECT
  TO authenticated
  USING (public.current_system_role() = 'ADMIN');

-- 2. Offer Idempotency Key
ALTER TABLE public.offers
ADD COLUMN IF NOT EXISTS idempotency_key UUID;

CREATE UNIQUE INDEX IF NOT EXISTS idx_offers_investor_idempotency_key
  ON public.offers (investor_team_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

-- 3. Admin-Only Idempotent Round 3 Wallet Initialization
CREATE OR REPLACE FUNCTION public.initialize_round_three_wallets(
  p_wallet_amount_ec NUMERIC DEFAULT 1000.00
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_existing public.r3_wallet_initializations%ROWTYPE;
  v_amount NUMERIC(12, 2);
  v_count INTEGER := 0;
  v_audit public.r3_wallet_initializations%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND OR v_state.phase NOT IN ('R2_JUDGING', 'R3_ARENA_LIVE') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.r2_finalizations) THEN
    RAISE EXCEPTION 'ROUND_TWO_NOT_FINALIZED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_existing FROM public.r3_wallet_initializations LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object(
      'already_initialized', TRUE,
      'wallet_amount_ec', v_existing.wallet_amount_ec,
      'finalist_count', v_existing.finalist_count,
      'initialized_at', v_existing.initialized_at
    );
  END IF;

  IF p_wallet_amount_ec IS NULL OR p_wallet_amount_ec <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = 'P0001';
  END IF;

  v_amount := ROUND(p_wallet_amount_ec, 2);

  WITH updated_teams AS (
    UPDATE public.teams
    SET
      available_ec = v_amount,
      reserved_ec = 0.00
    WHERE status = 'QUALIFIED_R3'
    RETURNING id
  )
  SELECT COUNT(*)::INTEGER INTO v_count FROM updated_teams;

  INSERT INTO public.r3_wallet_initializations (
    actor_user_id,
    wallet_amount_ec,
    finalist_count
  )
  VALUES (
    v_user_id,
    v_amount,
    v_count
  )
  RETURNING * INTO v_audit;

  RETURN jsonb_build_object(
    'already_initialized', FALSE,
    'wallet_amount_ec', v_audit.wallet_amount_ec,
    'finalist_count', v_audit.finalist_count,
    'initialized_at', v_audit.initialized_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.initialize_round_three_wallets(NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.initialize_round_three_wallets(NUMERIC) TO authenticated;

-- 4. Atomic Place Investment Offer (Reserves EC immediately)
CREATE OR REPLACE FUNCTION public.place_investment_offer(
  p_target_startup_id UUID,
  p_amount_ec NUMERIC,
  p_requested_equity_pct NUMERIC,
  p_rationale_text TEXT,
  p_idempotency_key UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_investor public.teams%ROWTYPE;
  v_startup public.startups%ROWTYPE;
  v_target_team public.teams%ROWTYPE;
  v_amount NUMERIC(12, 2);
  v_equity NUMERIC(5, 2);
  v_rationale TEXT := BTRIM(COALESCE(p_rationale_text, ''));
  v_offer public.offers%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  -- Serialize with freeze_and_reconcile_market()
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  -- Lock investor team FOR UPDATE
  SELECT *
  INTO v_investor
  FROM public.teams t
  WHERE t.id = v_profile.team_id
  FOR UPDATE;

  IF NOT FOUND OR v_investor.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  IF p_idempotency_key IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.offers o
    WHERE o.investor_team_id = v_investor.id
      AND o.idempotency_key = p_idempotency_key
  ) THEN
    RAISE EXCEPTION 'DUPLICATE_REQUEST' USING ERRCODE = 'P0001';
  END IF;

  IF p_target_startup_id IS NULL THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_startup
  FROM public.startups s
  WHERE s.id = p_target_startup_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_startup.team_id = v_investor.id THEN
    RAISE EXCEPTION 'SELF_INVESTMENT' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_target_team
  FROM public.teams t
  WHERE t.id = v_startup.team_id;

  IF NOT FOUND OR v_target_team.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF p_amount_ec IS NULL OR p_amount_ec <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = 'P0001';
  END IF;

  v_amount := ROUND(p_amount_ec, 2);

  IF v_amount < v_startup.min_investment_ec THEN
    RAISE EXCEPTION 'BELOW_MINIMUM_INVESTMENT' USING ERRCODE = 'P0001';
  END IF;

  IF v_investor.available_ec < v_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_AVAILABLE_EC' USING ERRCODE = 'P0001';
  END IF;

  IF p_requested_equity_pct IS NULL OR p_requested_equity_pct <= 0 OR p_requested_equity_pct > 49 THEN
    RAISE EXCEPTION 'INVALID_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  v_equity := ROUND(p_requested_equity_pct, 2);
  IF v_equity <= 0 THEN
    RAISE EXCEPTION 'INVALID_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  IF v_equity > v_startup.remaining_equity_pct THEN
    RAISE EXCEPTION 'INSUFFICIENT_REMAINING_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  IF char_length(v_rationale) < 15 THEN
    RAISE EXCEPTION 'TRADING_ERROR' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.teams
  SET
    available_ec = available_ec - v_amount,
    reserved_ec = reserved_ec + v_amount
  WHERE id = v_investor.id
  RETURNING * INTO v_investor;

  INSERT INTO public.offers (
    investor_team_id,
    target_startup_id,
    target_team_id,
    amount_ec,
    requested_equity_pct,
    rationale_text,
    status,
    idempotency_key
  )
  VALUES (
    v_investor.id,
    v_startup.id,
    v_target_team.id,
    v_amount,
    v_equity,
    v_rationale,
    'PENDING',
    p_idempotency_key
  )
  RETURNING * INTO v_offer;

  RETURN jsonb_build_object(
    'id', v_offer.id,
    'investor_team_id', v_offer.investor_team_id,
    'target_startup_id', v_offer.target_startup_id,
    'target_team_id', v_offer.target_team_id,
    'amount_ec', v_offer.amount_ec,
    'requested_equity_pct', v_offer.requested_equity_pct,
    'rationale_text', v_offer.rationale_text,
    'status', v_offer.status,
    'created_at', v_offer.created_at,
    'available_ec', v_investor.available_ec,
    'reserved_ec', v_investor.reserved_ec,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.place_investment_offer(UUID, NUMERIC, NUMERIC, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.place_investment_offer(UUID, NUMERIC, NUMERIC, TEXT, UUID) TO authenticated;

-- 5. Atomic Accept Investment Offer (Settles Escrow, Equity & Ledger)
CREATE OR REPLACE FUNCTION public.accept_investment_offer(
  p_offer_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_offer public.offers%ROWTYPE;
  v_startup public.startups%ROWTYPE;
  v_investor public.teams%ROWTYPE;
  v_target_team public.teams%ROWTYPE;
  v_ledger public.transactions_ledger%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_TARGET_FOUNDER' USING ERRCODE = 'P0001';
  END IF;

  -- Serialize with freeze_and_reconcile_market()
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF p_offer_id IS NULL THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  -- Strict lock order: offers -> startups -> teams
  SELECT *
  INTO v_offer
  FROM public.offers o
  WHERE o.id = p_offer_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.target_team_id <> v_profile.team_id THEN
    RAISE EXCEPTION 'NOT_TARGET_FOUNDER' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.status <> 'PENDING' THEN
    RAISE EXCEPTION 'OFFER_NOT_PENDING' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_startup
  FROM public.startups s
  WHERE s.id = v_offer.target_startup_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'STARTUP_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_target_team
  FROM public.teams t
  WHERE t.id = v_offer.target_team_id;

  IF NOT FOUND OR v_target_team.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_investor
  FROM public.teams t
  WHERE t.id = v_offer.investor_team_id
  FOR UPDATE;

  IF NOT FOUND OR v_investor.status <> 'QUALIFIED_R3' THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  IF v_investor.reserved_ec < v_offer.amount_ec THEN
    RAISE EXCEPTION 'TRADING_ERROR' USING ERRCODE = 'P0001';
  END IF;

  IF v_startup.remaining_equity_pct < v_offer.requested_equity_pct THEN
    RAISE EXCEPTION 'INSUFFICIENT_REMAINING_EQUITY' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.offers
  SET status = 'ACCEPTED'
  WHERE id = v_offer.id
  RETURNING * INTO v_offer;

  UPDATE public.teams
  SET reserved_ec = reserved_ec - v_offer.amount_ec
  WHERE id = v_investor.id
  RETURNING * INTO v_investor;

  UPDATE public.startups
  SET remaining_equity_pct = remaining_equity_pct - v_offer.requested_equity_pct
  WHERE id = v_startup.id
  RETURNING * INTO v_startup;

  INSERT INTO public.transactions_ledger (
    offer_id,
    investor_team_id,
    target_startup_id,
    amount_ec,
    equity_pct,
    tx_type,
    approved_by,
    notes
  )
  VALUES (
    v_offer.id,
    v_investor.id,
    v_startup.id,
    v_offer.amount_ec,
    v_offer.requested_equity_pct,
    'INVESTMENT',
    v_user_id::TEXT,
    'Offer accepted in Round 3'
  )
  RETURNING * INTO v_ledger;

  RETURN jsonb_build_object(
    'offer_id', v_offer.id,
    'status', v_offer.status,
    'ledger_id', v_ledger.id,
    'amount_ec', v_ledger.amount_ec,
    'equity_pct', v_ledger.equity_pct,
    'remaining_equity_pct', v_startup.remaining_equity_pct,
    'investor_available_ec', v_investor.available_ec,
    'investor_reserved_ec', v_investor.reserved_ec,
    'created_at', v_ledger.created_at,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.accept_investment_offer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_investment_offer(UUID) TO authenticated;

-- 6. Atomic Withdraw (Investor) or Reject (Target Founder) Offer
CREATE OR REPLACE FUNCTION public.withdraw_or_reject_offer(
  p_offer_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_offer public.offers%ROWTYPE;
  v_investor public.teams%ROWTYPE;
  v_next_status TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_OFFER_INVESTOR' USING ERRCODE = 'P0001';
  END IF;

  -- Serialize with freeze_and_reconcile_market()
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR SHARE;

  IF NOT FOUND OR v_state.phase <> 'R3_ARENA_LIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.wallets_frozen THEN
    RAISE EXCEPTION 'MARKET_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF p_offer_id IS NULL THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_offer
  FROM public.offers o
  WHERE o.id = p_offer_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'OFFER_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.investor_team_id = v_profile.team_id THEN
    v_next_status := 'WITHDRAWN';
  ELSIF v_offer.target_team_id = v_profile.team_id THEN
    v_next_status := 'REJECTED';
  ELSE
    RAISE EXCEPTION 'NOT_OFFER_INVESTOR' USING ERRCODE = 'P0001';
  END IF;

  IF v_offer.status <> 'PENDING' THEN
    RAISE EXCEPTION 'OFFER_NOT_PENDING' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_investor
  FROM public.teams t
  WHERE t.id = v_offer.investor_team_id
  FOR UPDATE;

  IF v_investor.reserved_ec < v_offer.amount_ec THEN
    RAISE EXCEPTION 'TRADING_ERROR' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.offers
  SET status = v_next_status
  WHERE id = v_offer.id
  RETURNING * INTO v_offer;

  UPDATE public.teams
  SET
    reserved_ec = reserved_ec - v_offer.amount_ec,
    available_ec = available_ec + v_offer.amount_ec
  WHERE id = v_investor.id
  RETURNING * INTO v_investor;

  RETURN jsonb_build_object(
    'offer_id', v_offer.id,
    'status', v_offer.status,
    'amount_ec', v_offer.amount_ec,
    'available_ec', v_investor.available_ec,
    'reserved_ec', v_investor.reserved_ec,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.withdraw_or_reject_offer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.withdraw_or_reject_offer(UUID) TO authenticated;

-- 7. Internal Helper + Admin RPC for Atomic Market Freeze & Reconciliation
CREATE OR REPLACE FUNCTION public._execute_freeze_and_reconcile(
  p_actor_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_state public.event_state%ROWTYPE;
  v_already_frozen BOOLEAN;
  v_expired_count INTEGER := 0;
  v_refunded_ec NUMERIC(14, 2) := 0.00;
BEGIN
  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND OR v_state.phase NOT IN ('R3_ARENA_LIVE', 'R3_MARKET_FROZEN') THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  v_already_frozen := (v_state.phase = 'R3_MARKET_FROZEN' AND v_state.wallets_frozen);

  -- Lock pending offers and affected investor teams deterministically
  PERFORM 1
  FROM public.offers o
  WHERE o.status = 'PENDING'
  ORDER BY o.investor_team_id ASC, o.id ASC
  FOR UPDATE;

  PERFORM 1
  FROM public.teams t
  WHERE t.id IN (SELECT DISTINCT o.investor_team_id FROM public.offers o WHERE o.status = 'PENDING')
  ORDER BY t.id ASC
  FOR UPDATE;

  WITH expired_offers AS (
    UPDATE public.offers
    SET status = 'EXPIRED'
    WHERE status = 'PENDING'
    RETURNING investor_team_id, amount_ec
  ),
  refunds_by_team AS (
    SELECT
      eo.investor_team_id,
      COUNT(*)::INTEGER AS cnt,
      SUM(eo.amount_ec)::NUMERIC(14, 2) AS total_refund
    FROM expired_offers eo
    GROUP BY eo.investor_team_id
  ),
  applied_refunds AS (
    UPDATE public.teams t
    SET
      available_ec = t.available_ec + r.total_refund,
      reserved_ec = t.reserved_ec - r.total_refund
    FROM refunds_by_team r
    WHERE t.id = r.investor_team_id
    RETURNING r.cnt, r.total_refund
  )
  SELECT
    COALESCE(SUM(ar.cnt), 0)::INTEGER,
    COALESCE(SUM(ar.total_refund), 0.00)::NUMERIC(14, 2)
  INTO v_expired_count, v_refunded_ec
  FROM applied_refunds ar;

  IF v_state.phase = 'R3_ARENA_LIVE' THEN
    UPDATE public.event_state
    SET
      phase = 'R3_MARKET_FROZEN',
      wallets_frozen = TRUE
    WHERE id = 1;

    INSERT INTO public.event_state_transitions (
      from_phase,
      to_phase,
      actor_user_id
    )
    VALUES (
      'R3_ARENA_LIVE',
      'R3_MARKET_FROZEN',
      p_actor_user_id
    );
  ELSIF NOT v_state.wallets_frozen THEN
    UPDATE public.event_state
    SET wallets_frozen = TRUE
    WHERE id = 1;
  END IF;

  RETURN jsonb_build_object(
    'already_frozen', v_already_frozen,
    'phase', 'R3_MARKET_FROZEN',
    'wallets_frozen', TRUE,
    'expired_count', v_expired_count,
    'refunded_ec', v_refunded_ec,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public._execute_freeze_and_reconcile(UUID) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.freeze_and_reconcile_market()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  RETURN public._execute_freeze_and_reconcile(v_user_id);
END;
$$;

REVOKE ALL ON FUNCTION public.freeze_and_reconcile_market() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.freeze_and_reconcile_market() TO authenticated;

-- 8. Integrate freeze reconciliation into transition_event_phase() for R3_ARENA_LIVE -> R3_MARKET_FROZEN
CREATE OR REPLACE FUNCTION public.transition_event_phase(p_target_phase TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_target TEXT := UPPER(BTRIM(COALESCE(p_target_phase, '')));
  v_state public.event_state%ROWTYPE;
  v_updated public.event_state%ROWTYPE;
  v_expected_next TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  IF v_target NOT IN (
    'LOBBY',
    'R1_ACTIVE',
    'R1_ELIMINATION_LOCKED',
    'R2_BUILD',
    'R2_JUDGING',
    'R3_ARENA_LIVE',
    'R3_MARKET_FROZEN',
    'RESULTS_PUBLISHED'
  ) THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_state
  FROM public.event_state
  WHERE id = 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'EVENT_STATE_ERROR' USING ERRCODE = 'P0001';
  END IF;

  v_expected_next := CASE v_state.phase
    WHEN 'LOBBY' THEN 'R1_ACTIVE'
    WHEN 'R1_ACTIVE' THEN 'R1_ELIMINATION_LOCKED'
    WHEN 'R1_ELIMINATION_LOCKED' THEN 'R2_BUILD'
    WHEN 'R2_BUILD' THEN 'R2_JUDGING'
    WHEN 'R2_JUDGING' THEN 'R3_ARENA_LIVE'
    WHEN 'R3_ARENA_LIVE' THEN 'R3_MARKET_FROZEN'
    WHEN 'R3_MARKET_FROZEN' THEN 'RESULTS_PUBLISHED'
    ELSE NULL
  END;

  IF v_expected_next IS NULL OR v_target <> v_expected_next THEN
    RAISE EXCEPTION 'INVALID_TRANSITION' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.phase = 'R1_ELIMINATION_LOCKED' AND v_target = 'R2_BUILD' THEN
    IF NOT EXISTS (SELECT 1 FROM public.r1_finalizations) THEN
      RAISE EXCEPTION 'ROUND_ONE_NOT_FINALIZED' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R2_BUILD' AND v_target = 'R2_JUDGING' THEN
    IF v_state.r2_submission_ends_at IS NULL THEN
      RAISE EXCEPTION 'R2_DEADLINE_NOT_SET' USING ERRCODE = 'P0001';
    END IF;
    IF NOW() < v_state.r2_submission_ends_at THEN
      RAISE EXCEPTION 'R2_SUBMISSION_WINDOW_OPEN' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R2_JUDGING' AND v_target = 'R3_ARENA_LIVE' THEN
    IF NOT EXISTS (SELECT 1 FROM public.r2_finalizations) THEN
      RAISE EXCEPTION 'ROUND_TWO_NOT_FINALIZED' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  IF v_state.phase = 'R3_ARENA_LIVE' AND v_target = 'R3_MARKET_FROZEN' THEN
    PERFORM public._execute_freeze_and_reconcile(v_user_id);
    SELECT * INTO v_updated FROM public.event_state WHERE id = 1;
    RETURN jsonb_build_object(
      'phase', v_updated.phase,
      'r1_current_turn', v_updated.r1_current_turn,
      'turn_ends_at', v_updated.turn_ends_at,
      'r2_submission_ends_at', v_updated.r2_submission_ends_at,
      'active_pitch_startup_id', v_updated.active_pitch_startup_id,
      'pitch_stage', v_updated.pitch_stage,
      'pitch_ends_at', v_updated.pitch_ends_at,
      'wallets_frozen', v_updated.wallets_frozen,
      'r1_advance_limit', v_updated.r1_advance_limit,
      'r2_advance_limit', v_updated.r2_advance_limit,
      'server_now', NOW(),
      'updated_at', v_updated.updated_at
    );
  END IF;

  UPDATE public.event_state
  SET
    phase = v_target,
    r1_current_turn = CASE
      WHEN v_target = 'R1_ACTIVE' THEN 0
      ELSE r1_current_turn
    END,
    turn_ends_at = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R1_ELIMINATION_LOCKED', 'R2_BUILD', 'R2_JUDGING', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN NULL
      ELSE turn_ends_at
    END,
    r2_submission_ends_at = CASE
      WHEN v_target = 'R2_BUILD' THEN NULL
      ELSE r2_submission_ends_at
    END,
    active_pitch_startup_id = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE', 'RESULTS_PUBLISHED') THEN NULL
      ELSE active_pitch_startup_id
    END,
    pitch_stage = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN 'IDLE'
      ELSE pitch_stage
    END,
    pitch_ends_at = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R2_BUILD', 'R3_ARENA_LIVE', 'R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN NULL
      ELSE pitch_ends_at
    END,
    wallets_frozen = CASE
      WHEN v_target IN ('R1_ACTIVE', 'R3_ARENA_LIVE') THEN FALSE
      WHEN v_target IN ('R3_MARKET_FROZEN', 'RESULTS_PUBLISHED') THEN TRUE
      ELSE wallets_frozen
    END
  WHERE id = 1
  RETURNING * INTO v_updated;

  INSERT INTO public.event_state_transitions (
    from_phase,
    to_phase,
    actor_user_id
  )
  VALUES (
    v_state.phase,
    v_target,
    v_user_id
  );

  RETURN jsonb_build_object(
    'phase', v_updated.phase,
    'r1_current_turn', v_updated.r1_current_turn,
    'turn_ends_at', v_updated.turn_ends_at,
    'r2_submission_ends_at', v_updated.r2_submission_ends_at,
    'active_pitch_startup_id', v_updated.active_pitch_startup_id,
    'pitch_stage', v_updated.pitch_stage,
    'pitch_ends_at', v_updated.pitch_ends_at,
    'wallets_frozen', v_updated.wallets_frozen,
    'r1_advance_limit', v_updated.r1_advance_limit,
    'r2_advance_limit', v_updated.r2_advance_limit,
    'server_now', NOW(),
    'updated_at', v_updated.updated_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.transition_event_phase(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.transition_event_phase(TEXT) TO authenticated;

-- 9. Own-Team Wallet Snapshot RPC
CREATE OR REPLACE FUNCTION public.get_my_round_three_wallet()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_team public.teams%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_own_startup public.startups%ROWTYPE;
  v_accepted_total NUMERIC(14, 2) := 0.00;
  v_pending_total NUMERIC(14, 2) := 0.00;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_profile FROM public.profiles p WHERE p.id = v_user_id;
  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL THEN
    RAISE EXCEPTION 'NOT_QUALIFIED_R3' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_team FROM public.teams t WHERE t.id = v_profile.team_id;
  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  SELECT * INTO v_own_startup FROM public.startups s WHERE s.team_id = v_team.id;

  SELECT COALESCE(SUM(tl.amount_ec), 0.00)::NUMERIC(14, 2)
  INTO v_accepted_total
  FROM public.transactions_ledger tl
  WHERE tl.investor_team_id = v_team.id
    AND tl.tx_type = 'INVESTMENT';

  SELECT COALESCE(SUM(o.amount_ec), 0.00)::NUMERIC(14, 2)
  INTO v_pending_total
  FROM public.offers o
  WHERE o.investor_team_id = v_team.id
    AND o.status = 'PENDING';

  RETURN jsonb_build_object(
    'team_id', v_team.id,
    'team_name', v_team.name,
    'team_status', v_team.status,
    'phase', v_state.phase,
    'wallets_frozen', v_state.wallets_frozen,
    'available_ec', v_team.available_ec,
    'reserved_ec', v_team.reserved_ec,
    'accepted_investments_total', v_accepted_total,
    'pending_offers_total', v_pending_total,
    'own_startup_id', v_own_startup.id,
    'own_startup_name', v_own_startup.name,
    'own_remaining_equity_pct', v_own_startup.remaining_equity_pct,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_round_three_wallet() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_round_three_wallet() TO authenticated;

-- 10. Participant-Safe Outgoing & Incoming Offers + Investable Startups RPC
CREATE OR REPLACE FUNCTION public.get_my_round_three_offers()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_outgoing JSONB := '[]'::JSONB;
  v_incoming JSONB := '[]'::JSONB;
  v_startups JSONB := '[]'::JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_profile FROM public.profiles p WHERE p.id = v_user_id;
  IF NOT FOUND OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL THEN
    RETURN jsonb_build_object(
      'outgoing', '[]'::JSONB,
      'incoming', '[]'::JSONB,
      'investable_startups', '[]'::JSONB,
      'server_now', NOW()
    );
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', o.id,
        'investor_team_id', o.investor_team_id,
        'target_startup_id', o.target_startup_id,
        'target_startup_name', s.name,
        'target_team_id', o.target_team_id,
        'target_team_name', tt.name,
        'amount_ec', o.amount_ec,
        'requested_equity_pct', o.requested_equity_pct,
        'rationale_text', o.rationale_text,
        'status', o.status,
        'created_at', o.created_at,
        'updated_at', o.updated_at
      )
      ORDER BY o.created_at DESC
    ),
    '[]'::JSONB
  )
  INTO v_outgoing
  FROM public.offers o
  INNER JOIN public.startups s ON s.id = o.target_startup_id
  INNER JOIN public.teams tt ON tt.id = o.target_team_id
  WHERE o.investor_team_id = v_profile.team_id;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', o.id,
        'investor_team_id', o.investor_team_id,
        'investor_team_name', it.name,
        'target_startup_id', o.target_startup_id,
        'target_startup_name', s.name,
        'target_team_id', o.target_team_id,
        'amount_ec', o.amount_ec,
        'requested_equity_pct', o.requested_equity_pct,
        'rationale_text', o.rationale_text,
        'status', o.status,
        'created_at', o.created_at,
        'updated_at', o.updated_at
      )
      ORDER BY o.created_at DESC
    ),
    '[]'::JSONB
  )
  INTO v_incoming
  FROM public.offers o
  INNER JOIN public.startups s ON s.id = o.target_startup_id
  INNER JOIN public.teams it ON it.id = o.investor_team_id
  WHERE o.target_team_id = v_profile.team_id;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'startup_id', s.id,
        'team_id', t.id,
        'team_name', t.name,
        'name', s.name,
        'post_money_val', s.post_money_val,
        'remaining_equity_pct', s.remaining_equity_pct,
        'min_investment_ec', s.min_investment_ec
      )
      ORDER BY s.name ASC
    ),
    '[]'::JSONB
  )
  INTO v_startups
  FROM public.teams t
  INNER JOIN public.startups s ON s.team_id = t.id
  WHERE t.status = 'QUALIFIED_R3'
    AND t.id <> v_profile.team_id;

  RETURN jsonb_build_object(
    'outgoing', v_outgoing,
    'incoming', v_incoming,
    'investable_startups', v_startups,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_round_three_offers() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_round_three_offers() TO authenticated;

-- 11. Admin-Only Dynamic Round 3 Market Summary RPC
CREATE OR REPLACE FUNCTION public.get_admin_market_summary()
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
  v_init public.r3_wallet_initializations%ROWTYPE;
  v_wallets_initialized BOOLEAN := FALSE;
  v_finalist_count INTEGER := 0;
  v_total_available NUMERIC(14, 2) := 0.00;
  v_total_reserved NUMERIC(14, 2) := 0.00;
  v_pending_offers INTEGER := 0;
  v_accepted_offers INTEGER := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role
  INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  SELECT * INTO v_init FROM public.r3_wallet_initializations LIMIT 1;
  v_wallets_initialized := FOUND;

  SELECT
    COUNT(*)::INTEGER,
    COALESCE(SUM(t.available_ec), 0.00)::NUMERIC(14, 2),
    COALESCE(SUM(t.reserved_ec), 0.00)::NUMERIC(14, 2)
  INTO v_finalist_count, v_total_available, v_total_reserved
  FROM public.teams t
  WHERE t.status = 'QUALIFIED_R3';

  SELECT
    COUNT(*) FILTER (WHERE o.status = 'PENDING')::INTEGER,
    COUNT(*) FILTER (WHERE o.status = 'ACCEPTED')::INTEGER
  INTO v_pending_offers, v_accepted_offers
  FROM public.offers o;

  RETURN jsonb_build_object(
    'phase', v_state.phase,
    'wallets_frozen', v_state.wallets_frozen,
    'wallets_initialized', v_wallets_initialized,
    'initialized_at', CASE WHEN v_wallets_initialized THEN v_init.initialized_at ELSE NULL END,
    'finalist_count', v_finalist_count,
    'total_available_ec', v_total_available,
    'total_reserved_ec', v_total_reserved,
    'pending_offer_count', v_pending_offers,
    'accepted_offer_count', v_accepted_offers,
    'server_now', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_admin_market_summary() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_admin_market_summary() TO authenticated;
