-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261212010500_round_one_engine.sql
-- Phase: EWE-007 (Round 1 Simulation Engine & Role-Asymmetric UI)
--
-- Scope:
--   - Explicit idempotency marker: r1_submissions.resolved_at
--   - Deterministic 8-turn scenario bank seed (Turns 1..8)
--   - Hardened SECURITY DEFINER RPCs:
--       get_my_turn_view(p_turn)
--       get_r1_team_vitals()
--       submit_r1_decision(p_turn, p_decision)
--       cosign_r1_decision(p_turn)
--       resolve_r1_turn(p_turn)
--       get_r1_turn_debrief(p_turn)
-- =============================================================================

-- 1. Explicit Idempotency Marker on r1_submissions
ALTER TABLE public.r1_submissions
  ADD COLUMN IF NOT EXISTS resolved_at TIMESTAMPTZ;

-- 2. Deterministic 8-Turn Scenario Bank
INSERT INTO public.r1_scenarios (
  turn_number, scenario_type, title, duration_sec,
  ceo_payload, cto_payload, cfo_payload, cmo_payload,
  resolution_rules, debrief_summary
)
VALUES
  (
    1, 'PLAYBOOK', 'Launch Day Traffic Surge', 90,
    '{"brief":"Early adopters are flooding the platform right after launch. Choose an executive response.","options":[{"id":"AUTO_SCALE","label":"Auto-Scale Cloud","summary":"Provision elastic servers immediately."},{"id":"QUICK_PATCH","label":"Quick Hotfix","summary":"Patch rate limits with minimal spend."},{"id":"PAUSE_SIGNUPS","label":"Pause Signups","summary":"Gate onboarding to protect uptime."},{"id":"DO_NOTHING","label":"Hold Steady","summary":"Monitor without intervention."}]}'::jsonb,
    '{"clue":"Current single-node ceiling is 600 concurrent users; without scaling or gating, crash probability hits 85%."}'::jsonb,
    '{"clue":"Auto-Scale costs 140 EC immediately; Quick Hotfix costs 40 EC; a crash triggers 200 EC SLA penalties."}'::jsonb,
    '{"clue":"Viral waitlist is +300 users if uptime holds, but pausing signups forfeits growth and triggers -50 user churn."}'::jsonb,
    '{"options":{"AUTO_SCALE":{"runway":-140,"users":300,"stability":0,"equity":0},"QUICK_PATCH":{"runway":-40,"users":120,"stability":-10,"equity":0},"PAUSE_SIGNUPS":{"runway":0,"users":-50,"stability":5,"equity":0},"DO_NOTHING":{"runway":-200,"users":-100,"stability":-35,"equity":0}}}'::jsonb,
    'Elastic scaling captured the viral surge while protecting uptime; doing nothing triggered severe SLA penalties.'
  ),
  (
    2, 'PLAYBOOK', 'Zero-Day Dependency Vulnerability', 90,
    '{"brief":"Security researchers flagged a critical auth-library flaw. Select your incident response.","options":[{"id":"SECURITY_SPRINT","label":"Emergency Security Sprint","summary":"Halt features and patch immediately."},{"id":"WAF_RULE","label":"Deploy WAF Mitigation","summary":"Add perimeter filtering while delaying patch."},{"id":"SILENT_PATCH","label":"Silent Rollout","summary":"Patch quietly without customer notice."},{"id":"DEFER","label":"Defer to Next Sprint","summary":"Prioritize roadmap delivery."}]}'::jsonb,
    '{"clue":"Exploitability is high; WAF mitigation blocks 70% of vectors, but only a full Security Sprint eliminates stability loss."}'::jsonb,
    '{"clue":"Security Sprint costs 110 EC; unmitigated breach carries a 250 EC regulatory fine."}'::jsonb,
    '{"clue":"Silent Rollout risks PR backlash (-150 users) if leaked; transparent Security Sprint retains trust (+50 users)."}'::jsonb,
    '{"options":{"SECURITY_SPRINT":{"runway":-110,"users":50,"stability":5,"equity":0},"WAF_RULE":{"runway":-50,"users":0,"stability":-10,"equity":0},"SILENT_PATCH":{"runway":-60,"users":-150,"stability":-5,"equity":0},"DEFER":{"runway":-250,"users":-200,"stability":-30,"equity":0}}}'::jsonb,
    'Immediate, transparent remediation prevented breach fines and preserved user trust.'
  ),
  (
    3, 'SLIDER', 'Q2 Capital Allocation', 90,
    '{"brief":"Allocate exactly 300 EC across Infrastructure, Compliance, Growth, and Reserve.","budget":300,"categories":["infra","compliance","growth","reserve"]}'::jsonb,
    '{"clue":"Infrastructure requires at least 100 EC to prevent database saturation."}'::jsonb,
    '{"clue":"Compliance audit requires at least 80 EC; underfunding triggers a 120 EC fine. Keep >= 40 EC in Reserve."}'::jsonb,
    '{"clue":"Growth spend >= 80 EC yields +200 active users; below 40 EC stalls acquisition."}'::jsonb,
    '{"budget":300,"categories":["infra","compliance","growth","reserve"],"floors":{"infra":100,"compliance":80,"growth":80,"reserve":40},"penalties":{"infra":{"runway":-60,"stability":-20},"compliance":{"runway":-120,"stability":-10},"reserve":{"runway":-40,"stability":-5}},"bonuses":{"growth":{"users":200}}}'::jsonb,
    'Balanced capital allocation met infra/compliance floors while funding sustainable user growth.'
  ),
  (
    4, 'PLAYBOOK', 'Enterprise Anchor Customer Demand', 90,
    '{"brief":"A flagship enterprise prospect demands custom SOC2 features in 48 hours.","options":[{"id":"DEDICATED_POD","label":"Assign Dedicated Pod","summary":"Reallocate core engineers to close the deal."},{"id":"STANDARD_SLA","label":"Offer Standard SLA","summary":"Hold firm on product roadmap."},{"id":"PARTNER_INTEGRATION","label":"Partner Integration","summary":"Co-build via third-party connector."},{"id":"DECLINE","label":"Decline Deal","summary":"Focus exclusively on self-serve."}]}'::jsonb,
    '{"clue":"Dedicated Pod strains core stability (-12%) unless paired with partner tooling; Partner Integration preserves stability."}'::jsonb,
    '{"clue":"Enterprise contract adds +220 EC net runway for Dedicated Pod or +160 EC for Partner Integration; Decline adds 0 EC."}'::jsonb,
    '{"clue":"Closing the anchor logo boosts credibility (+150 users); Standard SLA loses the deal (-40 users)."}'::jsonb,
    '{"options":{"DEDICATED_POD":{"runway":220,"users":150,"stability":-12,"equity":0},"STANDARD_SLA":{"runway":0,"users":-40,"stability":0,"equity":0},"PARTNER_INTEGRATION":{"runway":160,"users":120,"stability":0,"equity":0},"DECLINE":{"runway":0,"users":20,"stability":5,"equity":0}}}'::jsonb,
    'Structured partner integration captured enterprise revenue without destabilizing core systems.'
  ),
  (
    5, 'TERM_SHEET', 'Predatory Emergency Term-Sheet', 90,
    '{"brief":"An opportunistic fund offers an emergency 350 EC bridge, demanding 25% founder equity and liquidation preference.","choices":["ACCEPT","REJECT"]}'::jsonb,
    '{"clue":"Core platform architecture is healthy; no emergency hardware rewrite is needed this turn."}'::jsonb,
    '{"clue":"Accepting injects +350 EC runway but slashes founder equity by 25 percentage points, heavily penalizing final valuation."}'::jsonb,
    '{"clue":"Rejecting signals capital discipline (+60 users) if runway can survive a minor -60 EC burn."}'::jsonb,
    '{"choices":{"ACCEPT":{"runway":350,"users":0,"stability":5,"equity":-25},"REJECT":{"runway":-60,"users":60,"stability":0,"equity":0}}}'::jsonb,
    'Protecting cap-table equity outperformed short-term predatory cash when core unit economics were sound.'
  ),
  (
    6, 'PLAYBOOK', 'Pricing & Monetization Pivot', 90,
    '{"brief":"Conversion from free tier to paid is lagging. Choose your monetization lever.","options":[{"id":"USAGE_TIERS","label":"Usage-Based Tiers","summary":"Align pricing with customer value."},{"id":"HARD_PAYWALL","label":"Hard Paywall","summary":"Require card upfront for all users."},{"id":"ANNUAL_DISCOUNT","label":"Annual Prepay","summary":"Offer 20% discount for upfront cash."},{"id":"KEEP_FREE","label":"Keep Free Tier","summary":"Delay monetization for reach."}]}'::jsonb,
    '{"clue":"Usage metering requires minor telemetry work (-5% stability) but scales cleanly."}'::jsonb,
    '{"clue":"Annual Prepay generates +180 EC immediate cash; Hard Paywall adds +90 EC; Keep Free burns -80 EC."}'::jsonb,
    '{"clue":"Hard Paywall triggers -180 user churn; Usage-Based Tiers grows +100 users."}'::jsonb,
    '{"options":{"USAGE_TIERS":{"runway":120,"users":100,"stability":-5,"equity":0},"HARD_PAYWALL":{"runway":90,"users":-180,"stability":0,"equity":0},"ANNUAL_DISCOUNT":{"runway":180,"users":40,"stability":0,"equity":0},"KEEP_FREE":{"runway":-80,"users":140,"stability":0,"equity":0}}}'::jsonb,
    'Value-aligned pricing and annual prepay strengthened runway without triggering paywall churn.'
  ),
  (
    7, 'SLIDER', 'Pre-Scale Resilience Budget', 90,
    '{"brief":"Allocate exactly 250 EC across Infrastructure, Compliance, Growth, and Reserve ahead of the Market Shock.","budget":250,"categories":["infra","compliance","growth","reserve"]}'::jsonb,
    '{"clue":"Infrastructure floor is 90 EC to survive upcoming Market Shock traffic."}'::jsonb,
    '{"clue":"Compliance floor is 60 EC (fine: -100 EC). Keep at least 50 EC in Reserve."}'::jsonb,
    '{"clue":"Growth spend >= 50 EC adds +150 users ahead of the final auction."}'::jsonb,
    '{"budget":250,"categories":["infra","compliance","growth","reserve"],"floors":{"infra":90,"compliance":60,"growth":50,"reserve":50},"penalties":{"infra":{"runway":-50,"stability":-15},"compliance":{"runway":-100,"stability":-10},"reserve":{"runway":-30,"stability":-5}},"bonuses":{"growth":{"users":150}}}'::jsonb,
    'Disciplined resilience budgeting prepared the startup for the final Market Shock.'
  ),
  (
    8, 'AUCTION', 'Multiplayer Market Shock Auction', 90,
    '{"brief":"Submit a secret EC bid (0 to 500 EC). Top 15 bidders pay their bid and earn a 1.5x Active Users multiplier; non-winners pay a 10% bid fee.","max_bid_ec":500}'::jsonb,
    '{"clue":"Platform stability is ready to absorb a 1.5x user surge if your bid wins."}'::jsonb,
    '{"clue":"Do not overbid your remaining runway: winning deducts 100% of bid_ec; losing still deducts 10%."}'::jsonb,
    '{"clue":"Winning the Top-15 distribution slot multiplies your Active Users by 1.5x right before Round 1 valuation."}'::jsonb,
    '{"max_bid_ec":500,"top_k":15,"winner_user_multiplier":1.5,"loser_fee_pct":0.10}'::jsonb,
    'Strategic auction bidding balanced user-multiplier upside against Round 1 runway preservation.'
  )
ON CONFLICT (turn_number) DO NOTHING;

-- 3. Role-Filtered Turn View RPC
CREATE OR REPLACE FUNCTION public.get_my_turn_view(p_turn INTEGER)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_state public.event_state%ROWTYPE;
  v_scenario public.r1_scenarios%ROWTYPE;
  v_sub public.r1_submissions%ROWTYPE;
  v_intel JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id, p.team_role
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_profile.id IS NULL OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL OR v_profile.team_role IS NULL THEN
    RAISE EXCEPTION 'NOT_ONBOARDED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  IF NOT FOUND OR v_state.phase <> 'R1_ACTIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF p_turn IS NULL OR p_turn < 1 OR p_turn > 8 OR p_turn <> v_state.r1_current_turn THEN
    RAISE EXCEPTION 'INVALID_TURN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SCENARIO_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  v_intel := CASE v_profile.team_role
    WHEN 'CEO' THEN v_scenario.ceo_payload
    WHEN 'CTO' THEN v_scenario.cto_payload
    WHEN 'CFO' THEN v_scenario.cfo_payload
    WHEN 'CMO' THEN v_scenario.cmo_payload
    ELSE NULL
  END;

  SELECT *
  INTO v_sub
  FROM public.r1_submissions s
  WHERE s.team_id = v_profile.team_id AND s.turn_number = p_turn;

  RETURN jsonb_build_object(
    'turnNumber', v_scenario.turn_number,
    'scenarioType', v_scenario.scenario_type,
    'title', v_scenario.title,
    'durationSec', v_scenario.duration_sec,
    'teamRole', v_profile.team_role,
    'intel', v_intel,
    'turnEndsAt', v_state.turn_ends_at,
    'serverNow', NOW(),
    'submission', jsonb_build_object(
      'locked', (v_sub.ceo_locked_at IS NOT NULL),
      'cosigned', (v_sub.cosigned_at IS NOT NULL),
      'ceoLockedAt', v_sub.ceo_locked_at,
      'cosignedAt', v_sub.cosigned_at,
      'resolved', (v_sub.resolved_at IS NOT NULL)
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_turn_view(INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_turn_view(INTEGER) TO authenticated;

-- 4. Own-Team Round 1 Vitals Snapshot RPC
CREATE OR REPLACE FUNCTION public.get_r1_team_vitals()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_team public.teams%ROWTYPE;
  v_state public.event_state%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_profile.id IS NULL OR v_profile.system_role <> 'PARTICIPANT' OR v_profile.team_id IS NULL THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_team FROM public.teams WHERE id = v_profile.team_id;
  SELECT * INTO v_state FROM public.event_state WHERE id = 1;

  RETURN jsonb_build_object(
    'runway', v_team.r1_runway,
    'users', v_team.r1_users,
    'stability', v_team.r1_stability,
    'equity', v_team.r1_equity,
    'teamStatus', v_team.status,
    'currentTurn', v_state.r1_current_turn,
    'turnEndsAt', v_state.turn_ends_at,
    'phase', v_state.phase,
    'serverNow', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_r1_team_vitals() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_r1_team_vitals() TO authenticated;

-- 5. CEO-Only Decision Submission RPC
CREATE OR REPLACE FUNCTION public.submit_r1_decision(
  p_turn INTEGER,
  p_decision JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_team public.teams%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_scenario public.r1_scenarios%ROWTYPE;
  v_existing public.r1_submissions%ROWTYPE;
  v_time_rem_ms INTEGER;
  v_option_id TEXT;
  v_choice TEXT;
  v_bid NUMERIC;
  v_max_bid NUMERIC;
  v_alloc JSONB;
  v_cat TEXT;
  v_val NUMERIC;
  v_sum NUMERIC := 0;
  v_budget NUMERIC;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id, p.team_role
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_profile.id IS NULL OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_role <> 'CEO' THEN
    RAISE EXCEPTION 'NOT_CEO' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  IF NOT FOUND OR v_state.phase <> 'R1_ACTIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF p_turn IS NULL OR p_turn < 1 OR p_turn > 8 OR p_turn <> v_state.r1_current_turn THEN
    RAISE EXCEPTION 'INVALID_TURN' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.turn_ends_at IS NULL OR NOW() > v_state.turn_ends_at THEN
    RAISE EXCEPTION 'DEADLINE_EXPIRED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_team FROM public.teams WHERE id = v_profile.team_id FOR UPDATE;
  IF NOT FOUND OR v_team.status <> 'ACTIVE_R1' THEN
    RAISE EXCEPTION 'TEAM_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_existing
  FROM public.r1_submissions s
  WHERE s.team_id = v_team.id AND s.turn_number = p_turn
  FOR UPDATE;

  IF FOUND AND v_existing.ceo_locked_at IS NOT NULL THEN
    RAISE EXCEPTION 'ALREADY_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND OR p_decision IS NULL OR jsonb_typeof(p_decision) <> 'object' THEN
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
  END IF;

  -- Validate decision strictly against scenario type
  IF v_scenario.scenario_type = 'PLAYBOOK' THEN
    v_option_id := p_decision ->> 'option_id';
    IF v_option_id IS NULL OR NOT ((v_scenario.resolution_rules -> 'options') ? v_option_id) THEN
      RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
    END IF;
  ELSIF v_scenario.scenario_type = 'TERM_SHEET' THEN
    v_choice := UPPER(BTRIM(COALESCE(p_decision ->> 'choice', '')));
    IF v_choice NOT IN ('ACCEPT', 'REJECT') THEN
      RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
    END IF;
  ELSIF v_scenario.scenario_type = 'SLIDER' THEN
    v_alloc := p_decision -> 'allocations';
    v_budget := (v_scenario.resolution_rules ->> 'budget')::NUMERIC;
    IF v_alloc IS NULL OR jsonb_typeof(v_alloc) <> 'object' THEN
      RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
    END IF;
    FOR v_cat IN SELECT jsonb_array_elements_text(v_scenario.resolution_rules -> 'categories')
    LOOP
      IF NOT (v_alloc ? v_cat) THEN
        RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
      END IF;
      BEGIN
        v_val := (v_alloc ->> v_cat)::NUMERIC;
      EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
      END;
      IF v_val IS NULL OR v_val < 0 THEN
        RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
      END IF;
      v_sum := v_sum + v_val;
    END LOOP;
    IF v_sum <> v_budget THEN
      RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
    END IF;
  ELSIF v_scenario.scenario_type = 'AUCTION' THEN
    v_max_bid := (v_scenario.resolution_rules ->> 'max_bid_ec')::NUMERIC;
    BEGIN
      v_bid := (p_decision ->> 'bid_ec')::NUMERIC;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
    END;
    IF v_bid IS NULL OR v_bid < 0 OR v_bid > v_max_bid THEN
      RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
    END IF;
  ELSE
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = 'P0001';
  END IF;

  v_time_rem_ms := GREATEST(
    0,
    FLOOR(EXTRACT(EPOCH FROM (v_state.turn_ends_at - NOW())) * 1000)
  )::INTEGER;

  BEGIN
    INSERT INTO public.r1_submissions (
      team_id, turn_number, decision_payload, ceo_locked_at, time_remaining_ms
    )
    VALUES (
      v_team.id, p_turn, p_decision, NOW(), v_time_rem_ms
    );
  EXCEPTION
    WHEN unique_violation THEN
      RAISE EXCEPTION 'ALREADY_LOCKED' USING ERRCODE = 'P0001';
  END;

  RETURN jsonb_build_object(
    'turnNumber', p_turn,
    'locked', TRUE,
    'cosigned', FALSE,
    'timeRemainingMs', v_time_rem_ms
  );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_r1_decision(INTEGER, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_r1_decision(INTEGER, JSONB) TO authenticated;

-- 6. Teammate Co-Sign RPC (CTO, CFO, CMO only; idempotent)
CREATE OR REPLACE FUNCTION public.cosign_r1_decision(p_turn INTEGER)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_team public.teams%ROWTYPE;
  v_state public.event_state%ROWTYPE;
  v_sub public.r1_submissions%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id, p.team_role
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_profile.id IS NULL OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_role = 'CEO' THEN
    RAISE EXCEPTION 'CANNOT_COSIGN_OWN' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_role NOT IN ('CTO', 'CFO', 'CMO') THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1;
  IF NOT FOUND OR v_state.phase <> 'R1_ACTIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF p_turn IS NULL OR p_turn < 1 OR p_turn > 8 OR p_turn <> v_state.r1_current_turn THEN
    RAISE EXCEPTION 'INVALID_TURN' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.turn_ends_at IS NULL OR NOW() > v_state.turn_ends_at THEN
    RAISE EXCEPTION 'DEADLINE_EXPIRED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_team FROM public.teams WHERE id = v_profile.team_id;
  IF NOT FOUND OR v_team.status <> 'ACTIVE_R1' THEN
    RAISE EXCEPTION 'TEAM_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_sub
  FROM public.r1_submissions s
  WHERE s.team_id = v_team.id AND s.turn_number = p_turn
  FOR UPDATE;

  IF NOT FOUND OR v_sub.ceo_locked_at IS NULL THEN
    RAISE EXCEPTION 'NOT_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  IF v_sub.cosigned_at IS NOT NULL THEN
    RETURN jsonb_build_object(
      'turnNumber', p_turn,
      'locked', TRUE,
      'cosigned', TRUE,
      'alreadyCosigned', TRUE,
      'cosignedAt', v_sub.cosigned_at
    );
  END IF;

  UPDATE public.r1_submissions
  SET
    cosigned_by = v_user_id,
    cosigned_at = NOW()
  WHERE id = v_sub.id
  RETURNING * INTO v_sub;

  RETURN jsonb_build_object(
    'turnNumber', p_turn,
    'locked', TRUE,
    'cosigned', TRUE,
    'alreadyCosigned', FALSE,
    'cosignedAt', v_sub.cosigned_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.cosign_r1_decision(INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cosign_r1_decision(INTEGER) TO authenticated;

-- 7. Admin-Only Idempotent Turn Resolution RPC
CREATE OR REPLACE FUNCTION public.resolve_r1_turn(p_turn INTEGER)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_scenario public.r1_scenarios%ROWTYPE;
  v_team public.teams%ROWTYPE;
  v_sub public.r1_submissions%ROWTYPE;
  v_dr NUMERIC(12, 2);
  v_du INTEGER;
  v_ds INTEGER;
  v_de INTEGER;
  v_rule JSONB;
  v_deltas JSONB;
  v_resolved_count INTEGER := 0;
  v_skipped_count INTEGER := 0;
  v_winner_ids UUID[] := ARRAY[]::UUID[];
  v_bid NUMERIC;
  v_top_k INTEGER;
  v_mult NUMERIC;
  v_loser_fee NUMERIC;
  v_cat TEXT;
  v_alloc_val NUMERIC;
  v_floor_val NUMERIC;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1 FOR UPDATE;
  IF NOT FOUND OR v_state.phase <> 'R1_ACTIVE' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  IF p_turn IS NULL OR p_turn < 1 OR p_turn > 8 OR p_turn <> v_state.r1_current_turn THEN
    RAISE EXCEPTION 'INVALID_TURN' USING ERRCODE = 'P0001';
  END IF;

  IF v_state.turn_ends_at IS NULL OR NOW() < v_state.turn_ends_at THEN
    RAISE EXCEPTION 'DEADLINE_NOT_REACHED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND OR v_scenario.resolution_rules IS NULL THEN
    RAISE EXCEPTION 'SCENARIO_MISCONFIGURED' USING ERRCODE = 'P0001';
  END IF;

  -- Pre-compute Top-K auction winners if Turn is AUCTION
  IF v_scenario.scenario_type = 'AUCTION' THEN
    v_top_k := COALESCE((v_scenario.resolution_rules ->> 'top_k')::INTEGER, 15);
    v_mult := COALESCE((v_scenario.resolution_rules ->> 'winner_user_multiplier')::NUMERIC, 1.5);
    v_loser_fee := COALESCE((v_scenario.resolution_rules ->> 'loser_fee_pct')::NUMERIC, 0.10);

    SELECT COALESCE(ARRAY_AGG(ranked.team_id), ARRAY[]::UUID[])
    INTO v_winner_ids
    FROM (
      SELECT s.team_id
      FROM public.r1_submissions s
      JOIN public.teams t ON t.id = s.team_id
      WHERE s.turn_number = p_turn
        AND t.status = 'ACTIVE_R1'
        AND s.ceo_locked_at IS NOT NULL
        AND s.cosigned_at IS NOT NULL
      ORDER BY (s.decision_payload ->> 'bid_ec')::NUMERIC DESC,
               s.time_remaining_ms DESC,
               s.team_id ASC
      LIMIT v_top_k
    ) ranked;
  END IF;

  -- Deterministic team loop (UUID order)
  FOR v_team IN
    SELECT * FROM public.teams WHERE status = 'ACTIVE_R1' ORDER BY id ASC FOR UPDATE
  LOOP
    INSERT INTO public.r1_submissions (team_id, turn_number, decision_payload)
    VALUES (v_team.id, p_turn, '{}'::jsonb)
    ON CONFLICT (team_id, turn_number) DO NOTHING;

    SELECT * INTO v_sub
    FROM public.r1_submissions s
    WHERE s.team_id = v_team.id AND s.turn_number = p_turn
    FOR UPDATE;

    -- Idempotency guard: never re-apply resolved turn
    IF v_sub.resolved_at IS NOT NULL THEN
      v_skipped_count := v_skipped_count + 1;
      CONTINUE;
    END IF;

    v_dr := 0;
    v_du := 0;
    v_ds := 0;
    v_de := 0;

    IF v_sub.ceo_locked_at IS NULL OR v_sub.cosigned_at IS NULL THEN
      -- PRD Indecision Penalty
      v_dr := -150.00;
      v_ds := -15;
    ELSIF v_scenario.scenario_type = 'PLAYBOOK' THEN
      v_rule := v_scenario.resolution_rules -> 'options' -> (v_sub.decision_payload ->> 'option_id');
      IF v_rule IS NULL THEN
        RAISE EXCEPTION 'SCENARIO_MISCONFIGURED' USING ERRCODE = 'P0001';
      END IF;
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, 0);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
    ELSIF v_scenario.scenario_type = 'TERM_SHEET' THEN
      v_rule := v_scenario.resolution_rules -> 'choices' -> UPPER(v_sub.decision_payload ->> 'choice');
      IF v_rule IS NULL THEN
        RAISE EXCEPTION 'SCENARIO_MISCONFIGURED' USING ERRCODE = 'P0001';
      END IF;
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, 0);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
    ELSIF v_scenario.scenario_type = 'SLIDER' THEN
      FOR v_cat IN SELECT jsonb_object_keys(v_scenario.resolution_rules -> 'floors')
      LOOP
        v_alloc_val := COALESCE((v_sub.decision_payload -> 'allocations' ->> v_cat)::NUMERIC, 0);
        v_floor_val := (v_scenario.resolution_rules -> 'floors' ->> v_cat)::NUMERIC;

        IF v_alloc_val < v_floor_val AND ((v_scenario.resolution_rules -> 'penalties') ? v_cat) THEN
          v_rule := v_scenario.resolution_rules -> 'penalties' -> v_cat;
          v_dr := v_dr + COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
          v_du := v_du + COALESCE((v_rule ->> 'users')::INTEGER, 0);
          v_ds := v_ds + COALESCE((v_rule ->> 'stability')::INTEGER, 0);
        ELSIF v_alloc_val >= v_floor_val AND ((v_scenario.resolution_rules -> 'bonuses') ? v_cat) THEN
          v_rule := v_scenario.resolution_rules -> 'bonuses' -> v_cat;
          v_dr := v_dr + COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
          v_du := v_du + COALESCE((v_rule ->> 'users')::INTEGER, 0);
          v_ds := v_ds + COALESCE((v_rule ->> 'stability')::INTEGER, 0);
        END IF;
      END LOOP;
    ELSIF v_scenario.scenario_type = 'AUCTION' THEN
      v_bid := COALESCE((v_sub.decision_payload ->> 'bid_ec')::NUMERIC, 0);
      IF v_team.id = ANY(v_winner_ids) THEN
        v_dr := -ROUND(v_bid, 2);
        v_du := ROUND(v_team.r1_users * (v_mult - 1.0))::INTEGER;
      ELSE
        v_dr := -ROUND(v_bid * v_loser_fee, 2);
      END IF;
    END IF;

    v_deltas := jsonb_build_object(
      'runway', v_dr,
      'users', v_du,
      'stability', v_ds,
      'equity', v_de
    );

    UPDATE public.teams
    SET
      r1_runway = r1_runway + v_dr,
      r1_users = GREATEST(0, r1_users + v_du),
      r1_stability = LEAST(100, GREATEST(0, r1_stability + v_ds)),
      r1_equity = LEAST(100, GREATEST(0, r1_equity + v_de))
    WHERE id = v_team.id;

    UPDATE public.r1_submissions
    SET
      outcome_deltas = v_deltas,
      resolved_at = NOW()
    WHERE id = v_sub.id;

    v_resolved_count := v_resolved_count + 1;
  END LOOP;

  RETURN jsonb_build_object(
    'turnNumber', p_turn,
    'resolvedCount', v_resolved_count,
    'skippedCount', v_skipped_count
  );
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_r1_turn(INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_r1_turn(INTEGER) TO authenticated;

-- 8. Post-Resolution Participant Debrief RPC
CREATE OR REPLACE FUNCTION public.get_r1_turn_debrief(p_turn INTEGER)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_scenario public.r1_scenarios%ROWTYPE;
  v_sub public.r1_submissions%ROWTYPE;
  v_team public.teams%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_profile.id IS NULL OR v_profile.system_role <> 'PARTICIPANT' OR v_profile.team_id IS NULL THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_sub
  FROM public.r1_submissions s
  WHERE s.team_id = v_profile.team_id AND s.turn_number = p_turn;

  IF NOT FOUND OR v_sub.resolved_at IS NULL THEN
    RAISE EXCEPTION 'TURN_NOT_RESOLVED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  SELECT * INTO v_team FROM public.teams WHERE id = v_profile.team_id;

  RETURN jsonb_build_object(
    'turnNumber', p_turn,
    'title', v_scenario.title,
    'scenarioType', v_scenario.scenario_type,
    'decisionPayload', v_sub.decision_payload,
    'outcomeDeltas', v_sub.outcome_deltas,
    'debriefSummary', v_scenario.debrief_summary,
    'resolvedAt', v_sub.resolved_at,
    'vitals', jsonb_build_object(
      'runway', v_team.r1_runway,
      'users', v_team.r1_users,
      'stability', v_team.r1_stability,
      'equity', v_team.r1_equity
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_r1_turn_debrief(INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_r1_turn_debrief(INTEGER) TO authenticated;
