-- EWE-011R1: Round 3 Founder Offer Authority Formalization (OQ-024)
-- Enforces CEO-only authority for founder-side ACCEPT and REJECT on incoming
-- PENDING offers while preserving CTO/CFO/CMO read-only visibility and
-- investor-side WITHDRAW semantics.

-- 1. Update accept_investment_offer() to require target team CEO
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

  IF v_profile.team_role IS DISTINCT FROM 'CEO' THEN
    RAISE EXCEPTION 'CEO_AUTHORITY_REQUIRED' USING ERRCODE = 'P0001';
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
    'Offer accepted by target founder CEO in Round 3'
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

-- 2. Update withdraw_or_reject_offer() so founder REJECT requires target CEO while investor WITHDRAW is unchanged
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
    IF v_profile.team_role IS DISTINCT FROM 'CEO' THEN
      RAISE EXCEPTION 'CEO_AUTHORITY_REQUIRED' USING ERRCODE = 'P0001';
    END IF;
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
