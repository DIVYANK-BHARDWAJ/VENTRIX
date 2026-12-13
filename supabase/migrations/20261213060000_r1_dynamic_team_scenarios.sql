-- EWE-018: Dynamic Round 1 Team-Specific Scenario Engine (R1_DYNAMIC_V1)
-- - Immutable public.r1_team_scenarios table (UNIQUE(team_id, turn_number))
-- - Deterministic PostgreSQL generator using md5(version || ':' || team_id || ':' || turn_number)
-- - ADMIN-only idempotent initialize_round_one_team_scenarios()
-- - Role-filtered get_my_turn_view(), submit_r1_decision(), resolve_r1_turn() using persisted team scenarios
-- - Updated get_pre_event_readiness() & get_admin_control_tower_snapshot()

-- 1. Immutable Persisted Team Scenarios Table
CREATE TABLE public.r1_team_scenarios (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  turn_number INTEGER NOT NULL REFERENCES public.r1_scenarios (turn_number) ON DELETE RESTRICT,
  scenario_id INTEGER NOT NULL REFERENCES public.r1_scenarios (turn_number) ON DELETE RESTRICT,
  generation_version TEXT NOT NULL DEFAULT 'R1_DYNAMIC_V1',
  seed_reference TEXT NOT NULL,
  resolved_parameters JSONB NOT NULL,
  ceo_payload JSONB NOT NULL,
  cto_payload JSONB NOT NULL,
  cfo_payload JSONB NOT NULL,
  cmo_payload JSONB NOT NULL,
  resolution_rules JSONB NOT NULL,
  generated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (team_id, turn_number)
);

ALTER TABLE public.r1_team_scenarios ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.r1_team_scenarios FROM anon, authenticated;

-- 2. Pure Deterministic Parameter Generator (No external APIs, no random())
CREATE OR REPLACE FUNCTION public._generate_r1_team_scenario_payload(
  p_team_id UUID,
  p_turn INTEGER,
  p_version TEXT DEFAULT 'R1_DYNAMIC_V1'
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_base public.r1_scenarios%ROWTYPE;
  v_seed TEXT;
  v_b1 BIGINT;
  v_b2 BIGINT;
  v_b3 BIGINT;
  v_b4 BIGINT;
  v_params JSONB := '{}'::JSONB;
  v_ceo JSONB;
  v_cto JSONB;
  v_cfo JSONB;
  v_cmo JSONB;
  v_rules JSONB;

  -- Bounded variation helpers
  v_cost1 INTEGER;
  v_cost2 INTEGER;
  v_u1 INTEGER;
  v_u2 INTEGER;
  v_s1 INTEGER;
  v_e1 INTEGER;
  v_f1 INTEGER;
  v_f2 INTEGER;
  v_f3 INTEGER;
  v_f4 INTEGER;
  v_signal TEXT;
BEGIN
  SELECT * INTO v_base FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SCENARIO_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  v_seed := md5(p_version || ':' || p_team_id::TEXT || ':' || p_turn::TEXT);
  v_b1 := ABS(('x' || substr(v_seed, 1, 8))::bit(32)::INTEGER)::BIGINT;
  v_b2 := ABS(('x' || substr(v_seed, 9, 8))::bit(32)::INTEGER)::BIGINT;
  v_b3 := ABS(('x' || substr(v_seed, 17, 8))::bit(32)::INTEGER)::BIGINT;
  v_b4 := ABS(('x' || substr(v_seed, 25, 8))::bit(32)::INTEGER)::BIGINT;

  IF p_turn = 1 THEN
    -- Turn 1: Launch Day Traffic Surge (bounded around base)
    v_cost1 := 125 + (v_b1 % 31)::INTEGER;         -- 125..155 (base 140)
    v_u1 := 270 + (v_b2 % 61)::INTEGER;            -- 270..330 (base 300)
    v_cost2 := 30 + (v_b3 % 21)::INTEGER;          -- 30..50 (base 40)
    v_u2 := 100 + (v_b4 % 41)::INTEGER;            -- 100..140 (base 120)
    v_s1 := -38 + (v_b1 % 7)::INTEGER;             -- -38..-32 (base -35)

    v_params := jsonb_build_object(
      'traffic_multiplier', ROUND((1.8 + ((v_b2 % 9) * 0.1))::NUMERIC, 1),
      'auto_scale_cost', v_cost1,
      'auto_scale_users', v_u1,
      'quick_patch_cost', v_cost2,
      'quick_patch_users', v_u2,
      'do_nothing_stability_hit', v_s1
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object(
      'role', 'CTO',
      'summary', 'Infrastructure telemetry for your team traffic surge.',
      'traffic_multiplier', ROUND((1.8 + ((v_b2 % 9) * 0.1))::NUMERIC, 1),
      'stability_impact', jsonb_build_object('AUTO_SCALE', 0, 'QUICK_PATCH', -10, 'PAUSE_SIGNUPS', 5, 'DO_NOTHING', v_s1)
    );
    v_cfo := jsonb_build_object(
      'role', 'CFO',
      'summary', 'Cloud billing and runway projection for surge responses.',
      'runway_impact', jsonb_build_object('AUTO_SCALE', -v_cost1, 'QUICK_PATCH', -v_cost2, 'PAUSE_SIGNUPS', 0, 'DO_NOTHING', -200)
    );
    v_cmo := jsonb_build_object(
      'role', 'CMO',
      'summary', 'Acquisition and churn forecast for your launch cohort.',
      'users_impact', jsonb_build_object('AUTO_SCALE', v_u1, 'QUICK_PATCH', v_u2, 'PAUSE_SIGNUPS', -50, 'DO_NOTHING', -100)
    );
    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'AUTO_SCALE', jsonb_build_object('runway', -v_cost1, 'users', v_u1, 'stability', 0, 'equity', 0),
        'QUICK_PATCH', jsonb_build_object('runway', -v_cost2, 'users', v_u2, 'stability', -10, 'equity', 0),
        'PAUSE_SIGNUPS', jsonb_build_object('runway', 0, 'users', -50, 'stability', 5, 'equity', 0),
        'DO_NOTHING', jsonb_build_object('runway', -200, 'users', -100, 'stability', v_s1, 'equity', 0)
      )
    );

  ELSIF p_turn = 2 THEN
    -- Turn 2: Zero-Day Dependency Vulnerability
    v_cost1 := 95 + (v_b1 % 31)::INTEGER;          -- 95..125 (base 110)
    v_u1 := 40 + (v_b2 % 21)::INTEGER;             -- 40..60 (base 50)
    v_cost2 := 40 + (v_b3 % 21)::INTEGER;          -- 40..60 (base 50)
    v_u2 := -220 + (v_b4 % 41)::INTEGER;           -- -220..-180 (base -200)

    v_params := jsonb_build_object(
      'sprint_cost', v_cost1,
      'sprint_users', v_u1,
      'waf_cost', v_cost2,
      'defer_users_hit', v_u2
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object(
      'role', 'CTO',
      'summary', 'Exploit blast radius and patch effort estimate.',
      'stability_impact', jsonb_build_object('SECURITY_SPRINT', 5, 'WAF_RULE', -10, 'SILENT_PATCH', -5, 'DEFER', -30)
    );
    v_cfo := jsonb_build_object(
      'role', 'CFO',
      'summary', 'Incident response budget and breach liability.',
      'runway_impact', jsonb_build_object('SECURITY_SPRINT', -v_cost1, 'WAF_RULE', -v_cost2, 'SILENT_PATCH', -60, 'DEFER', -250)
    );
    v_cmo := jsonb_build_object(
      'role', 'CMO',
      'summary', 'Customer trust and churn sensitivity.',
      'users_impact', jsonb_build_object('SECURITY_SPRINT', v_u1, 'WAF_RULE', 0, 'SILENT_PATCH', -150, 'DEFER', v_u2)
    );
    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'SECURITY_SPRINT', jsonb_build_object('runway', -v_cost1, 'users', v_u1, 'stability', 5, 'equity', 0),
        'WAF_RULE', jsonb_build_object('runway', -v_cost2, 'users', 0, 'stability', -10, 'equity', 0),
        'SILENT_PATCH', jsonb_build_object('runway', -60, 'users', -150, 'stability', -5, 'equity', 0),
        'DEFER', jsonb_build_object('runway', -250, 'users', v_u2, 'stability', -30, 'equity', 0)
      )
    );

  ELSIF p_turn = 3 THEN
    -- Turn 3: Q2 Capital Allocation (budget = 300, floors sum = 300)
    v_f1 := 85 + (v_b1 % 31)::INTEGER;             -- infra 85..115
    v_f2 := 65 + (v_b2 % 31)::INTEGER;             -- compliance 65..95
    v_f3 := 65 + (v_b3 % 31)::INTEGER;             -- growth 65..95
    v_f4 := 300 - v_f1 - v_f2 - v_f3;              -- reserve >= 0 (guaranteed: max 115+95+95=305 -> clamp)
    IF v_f4 < 10 THEN
      v_f3 := v_f3 - (10 - v_f4);
      v_f4 := 10;
    END IF;
    v_u1 := 180 + (v_b4 % 41)::INTEGER;            -- growth bonus 180..220

    v_params := jsonb_build_object(
      'budget', 300,
      'infra_floor', v_f1,
      'compliance_floor', v_f2,
      'growth_floor', v_f3,
      'reserve_floor', v_f4,
      'growth_bonus_users', v_u1
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object('role', 'CTO', 'summary', 'Minimum infra allocation required for uptime.', 'infra_floor', v_f1);
    v_cfo := jsonb_build_object('role', 'CFO', 'summary', 'Compliance and reserve thresholds.', 'compliance_floor', v_f2, 'reserve_floor', v_f4);
    v_cmo := jsonb_build_object('role', 'CMO', 'summary', 'Growth budget floor and user upside.', 'growth_floor', v_f3, 'growth_bonus_users', v_u1);
    v_rules := jsonb_build_object(
      'budget', 300,
      'categories', jsonb_build_array('infra', 'compliance', 'growth', 'reserve'),
      'floors', jsonb_build_object('infra', v_f1, 'compliance', v_f2, 'growth', v_f3, 'reserve', v_f4),
      'bonuses', jsonb_build_object('growth', jsonb_build_object('users', v_u1)),
      'penalties', v_base.resolution_rules->'penalties'
    );

  ELSIF p_turn = 4 THEN
    -- Turn 4: Enterprise Anchor Customer Demand
    v_cost1 := 200 + (v_b1 % 41)::INTEGER;         -- pod runway +200..+240
    v_u1 := 130 + (v_b2 % 41)::INTEGER;            -- pod users +130..+170
    v_cost2 := 145 + (v_b3 % 31)::INTEGER;         -- partner runway +145..+175
    v_u2 := 105 + (v_b4 % 31)::INTEGER;            -- partner users +105..+135

    v_params := jsonb_build_object(
      'pod_contract_ec', v_cost1,
      'pod_users', v_u1,
      'partner_contract_ec', v_cost2,
      'partner_users', v_u2
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object('role', 'CTO', 'summary', 'Engineering strain for SOC2 sprint.', 'stability_impact', jsonb_build_object('DEDICATED_POD', -12, 'STANDARD_SLA', 0, 'PARTNER_INTEGRATION', 0, 'DECLINE', 5));
    v_cfo := jsonb_build_object('role', 'CFO', 'summary', 'Enterprise ARR contract values.', 'runway_impact', jsonb_build_object('DEDICATED_POD', v_cost1, 'STANDARD_SLA', 0, 'PARTNER_INTEGRATION', v_cost2, 'DECLINE', 0));
    v_cmo := jsonb_build_object('role', 'CMO', 'summary', 'Logo credibility and pipeline pull.', 'users_impact', jsonb_build_object('DEDICATED_POD', v_u1, 'STANDARD_SLA', -40, 'PARTNER_INTEGRATION', v_u2, 'DECLINE', 20));
    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'DEDICATED_POD', jsonb_build_object('runway', v_cost1, 'users', v_u1, 'stability', -12, 'equity', 0),
        'STANDARD_SLA', jsonb_build_object('runway', 0, 'users', -40, 'stability', 0, 'equity', 0),
        'PARTNER_INTEGRATION', jsonb_build_object('runway', v_cost2, 'users', v_u2, 'stability', 0, 'equity', 0),
        'DECLINE', jsonb_build_object('runway', 0, 'users', 20, 'stability', 5, 'equity', 0)
      )
    );

  ELSIF p_turn = 5 THEN
    -- Turn 5: Predatory Emergency Term-Sheet
    v_cost1 := 320 + (v_b1 % 61)::INTEGER;         -- bridge cash 320..380
    v_e1 := 22 + (v_b2 % 7)::INTEGER;              -- dilution 22..28%
    v_u1 := 50 + (v_b3 % 21)::INTEGER;             -- reject users 50..70
    v_cost2 := -70 + (v_b4 % 21)::INTEGER;         -- reject burn -70..-50

    v_params := jsonb_build_object(
      'bridge_cash_ec', v_cost1,
      'equity_dilution_pct', v_e1,
      'reject_users', v_u1,
      'reject_runway', v_cost2
    );
    v_ceo := jsonb_build_object(
      'brief', 'An opportunistic fund offers an emergency ' || v_cost1 || ' EC bridge, demanding ' || v_e1 || '% founder equity and liquidation preference.',
      'choices', jsonb_build_array('ACCEPT', 'REJECT')
    );
    v_cto := jsonb_build_object('role', 'CTO', 'summary', 'Team morale and uptime stability impact.', 'stability_impact', jsonb_build_object('ACCEPT', 5, 'REJECT', 0));
    v_cfo := jsonb_build_object('role', 'CFO', 'summary', 'Cap-table dilution vs bridge liquidity.', 'bridge_cash_ec', v_cost1, 'equity_dilution_pct', v_e1, 'reject_runway', v_cost2);
    v_cmo := jsonb_build_object('role', 'CMO', 'summary', 'Market signal of rejecting predatory terms.', 'reject_users', v_u1);
    v_rules := jsonb_build_object(
      'choices', jsonb_build_object(
        'ACCEPT', jsonb_build_object('runway', v_cost1, 'users', 0, 'stability', 5, 'equity', -v_e1),
        'REJECT', jsonb_build_object('runway', v_cost2, 'users', v_u1, 'stability', 0, 'equity', 0)
      )
    );

  ELSIF p_turn = 6 THEN
    -- Turn 6: Pricing & Monetization Pivot
    v_cost1 := 105 + (v_b1 % 31)::INTEGER;         -- usage runway 105..135
    v_u1 := 85 + (v_b2 % 31)::INTEGER;             -- usage users 85..115
    v_cost2 := 165 + (v_b3 % 31)::INTEGER;         -- annual runway 165..195
    v_u2 := 125 + (v_b4 % 31)::INTEGER;            -- keep_free users 125..155

    v_params := jsonb_build_object(
      'usage_runway', v_cost1,
      'usage_users', v_u1,
      'annual_runway', v_cost2,
      'keep_free_users', v_u2
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object('role', 'CTO', 'summary', 'Metering billing complexity.', 'stability_impact', jsonb_build_object('USAGE_TIERS', -5, 'HARD_PAYWALL', 0, 'ANNUAL_DISCOUNT', 0, 'KEEP_FREE', 0));
    v_cfo := jsonb_build_object('role', 'CFO', 'summary', 'Cash collection profile by pricing tier.', 'runway_impact', jsonb_build_object('USAGE_TIERS', v_cost1, 'HARD_PAYWALL', 90, 'ANNUAL_DISCOUNT', v_cost2, 'KEEP_FREE', -80));
    v_cmo := jsonb_build_object('role', 'CMO', 'summary', 'Conversion vs top-of-funnel growth.', 'users_impact', jsonb_build_object('USAGE_TIERS', v_u1, 'HARD_PAYWALL', -180, 'ANNUAL_DISCOUNT', 40, 'KEEP_FREE', v_u2));
    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'USAGE_TIERS', jsonb_build_object('runway', v_cost1, 'users', v_u1, 'stability', -5, 'equity', 0),
        'HARD_PAYWALL', jsonb_build_object('runway', 90, 'users', -180, 'stability', 0, 'equity', 0),
        'ANNUAL_DISCOUNT', jsonb_build_object('runway', v_cost2, 'users', 40, 'stability', 0, 'equity', 0),
        'KEEP_FREE', jsonb_build_object('runway', -80, 'users', v_u2, 'stability', 0, 'equity', 0)
      )
    );

  ELSIF p_turn = 7 THEN
    -- Turn 7: Pre-Scale Resilience Budget (budget = 250, floors sum = 250)
    v_f1 := 75 + (v_b1 % 31)::INTEGER;             -- infra 75..105
    v_f2 := 45 + (v_b2 % 31)::INTEGER;             -- compliance 45..75
    v_f3 := 40 + (v_b3 % 21)::INTEGER;             -- growth 40..60
    v_f4 := 250 - v_f1 - v_f2 - v_f3;
    IF v_f4 < 10 THEN
      v_f3 := v_f3 - (10 - v_f4);
      v_f4 := 10;
    END IF;
    v_u1 := 130 + (v_b4 % 41)::INTEGER;            -- growth bonus 130..170

    v_params := jsonb_build_object(
      'budget', 250,
      'infra_floor', v_f1,
      'compliance_floor', v_f2,
      'growth_floor', v_f3,
      'reserve_floor', v_f4,
      'growth_bonus_users', v_u1
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object('role', 'CTO', 'summary', 'Pre-shock infra floor.', 'infra_floor', v_f1);
    v_cfo := jsonb_build_object('role', 'CFO', 'summary', 'Compliance and reserve minimums.', 'compliance_floor', v_f2, 'reserve_floor', v_f4);
    v_cmo := jsonb_build_object('role', 'CMO', 'summary', 'Growth floor and user multiplier.', 'growth_floor', v_f3, 'growth_bonus_users', v_u1);
    v_rules := jsonb_build_object(
      'budget', 250,
      'categories', jsonb_build_array('infra', 'compliance', 'growth', 'reserve'),
      'floors', jsonb_build_object('infra', v_f1, 'compliance', v_f2, 'growth', v_f3, 'reserve', v_f4),
      'bonuses', jsonb_build_object('growth', jsonb_build_object('users', v_u1)),
      'penalties', v_base.resolution_rules->'penalties'
    );

  ELSE
    -- Turn 8: Multiplayer Market Shock Auction (DEC-018 mechanics strictly preserved)
    v_cost1 := 220 + (v_b1 % 91)::INTEGER;         -- clearing hint 220..310
    v_signal := CASE (v_b2 % 3)
      WHEN 0 THEN 'HIGH_VOLATILITY'
      WHEN 1 THEN 'LIQUIDITY_CRUNCH'
      ELSE 'VIRAL_WINDOW'
    END;

    v_params := jsonb_build_object(
      'market_shock_signal', v_signal,
      'estimated_clearing_hint', v_cost1,
      'top_k', 15,
      'max_bid_ec', 500
    );
    v_ceo := v_base.ceo_payload;
    v_cto := jsonb_build_object('role', 'CTO', 'summary', 'System readiness for 1.5x user shock.', 'market_shock_signal', v_signal);
    v_cfo := jsonb_build_object('role', 'CFO', 'summary', 'Estimated Top-15 clearing bid band.', 'estimated_clearing_hint', v_cost1, 'loser_fee_pct', 0.10);
    v_cmo := jsonb_build_object('role', 'CMO', 'summary', 'Audience surge forecast for auction winners.', 'winner_user_multiplier', 1.5, 'market_shock_signal', v_signal);
    v_rules := v_base.resolution_rules;
  END IF;

  RETURN jsonb_build_object(
    'seed_reference', v_seed,
    'resolved_parameters', v_params,
    'ceo_payload', v_ceo,
    'cto_payload', v_cto,
    'cfo_payload', v_cfo,
    'cmo_payload', v_cmo,
    'resolution_rules', v_rules
  );
END;
$$;

REVOKE ALL ON FUNCTION public._generate_r1_team_scenario_payload(UUID, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;

-- 3. One-Time Idempotent Admin Initializer
CREATE OR REPLACE FUNCTION public.initialize_round_one_team_scenarios()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_version CONSTANT TEXT := 'R1_DYNAMIC_V1';
  v_teams_total INTEGER := 0;
  v_before_count INTEGER := 0;
  v_after_count INTEGER := 0;
  v_team RECORD;
  v_turn INTEGER;
  v_gen JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1 FOR UPDATE;
  IF NOT FOUND OR v_state.phase <> 'LOBBY' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_teams_total FROM public.teams WHERE status = 'ACTIVE_R1';
  SELECT COUNT(*)::INTEGER INTO v_before_count FROM public.r1_team_scenarios;

  FOR v_team IN
    SELECT t.id
    FROM public.teams t
    WHERE t.status = 'ACTIVE_R1'
    ORDER BY t.id ASC
  LOOP
    FOR v_turn IN 1..8 LOOP
      IF NOT EXISTS (
        SELECT 1 FROM public.r1_team_scenarios ts
        WHERE ts.team_id = v_team.id AND ts.turn_number = v_turn
      ) THEN
        v_gen := public._generate_r1_team_scenario_payload(v_team.id, v_turn, v_version);
        INSERT INTO public.r1_team_scenarios (
          team_id,
          turn_number,
          scenario_id,
          generation_version,
          seed_reference,
          resolved_parameters,
          ceo_payload,
          cto_payload,
          cfo_payload,
          cmo_payload,
          resolution_rules
        )
        VALUES (
          v_team.id,
          v_turn,
          v_turn,
          v_version,
          v_gen->>'seed_reference',
          v_gen->'resolved_parameters',
          v_gen->'ceo_payload',
          v_gen->'cto_payload',
          v_gen->'cfo_payload',
          v_gen->'cmo_payload',
          v_gen->'resolution_rules'
        )
        ON CONFLICT (team_id, turn_number) DO NOTHING;
      END IF;
    END LOOP;
  END LOOP;

  SELECT COUNT(*)::INTEGER INTO v_after_count FROM public.r1_team_scenarios;

  RETURN jsonb_build_object(
    'already_initialized', (v_after_count = v_before_count AND v_teams_total > 0),
    'generation_version', v_version,
    'teams_total', v_teams_total,
    'scenarios_total', v_after_count,
    'newly_generated', (v_after_count - v_before_count)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.initialize_round_one_team_scenarios() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.initialize_round_one_team_scenarios() TO authenticated;

-- 4. Update get_my_turn_view() to serve persisted team-specific role slices
CREATE OR REPLACE FUNCTION public.get_my_turn_view(p_turn integer)
RETURNS jsonb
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
  v_team_sc public.r1_team_scenarios%ROWTYPE;
  v_has_team_sc BOOLEAN := FALSE;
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

  SELECT * INTO v_team_sc
  FROM public.r1_team_scenarios ts
  WHERE ts.team_id = v_profile.team_id AND ts.turn_number = p_turn;
  v_has_team_sc := FOUND;

  v_intel := CASE v_profile.team_role
    WHEN 'CEO' THEN CASE WHEN v_has_team_sc THEN v_team_sc.ceo_payload ELSE v_scenario.ceo_payload END
    WHEN 'CTO' THEN CASE WHEN v_has_team_sc THEN v_team_sc.cto_payload ELSE v_scenario.cto_payload END
    WHEN 'CFO' THEN CASE WHEN v_has_team_sc THEN v_team_sc.cfo_payload ELSE v_scenario.cfo_payload END
    WHEN 'CMO' THEN CASE WHEN v_has_team_sc THEN v_team_sc.cmo_payload ELSE v_scenario.cmo_payload END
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

-- 5. Update resolve_r1_turn() to resolve against persisted r1_team_scenarios.resolution_rules
CREATE OR REPLACE FUNCTION public.resolve_r1_turn(p_turn integer)
RETURNS jsonb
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
  v_team_rules JSONB;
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
    RAISE EXCEPTION 'TURN_STILL_OPEN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SCENARIO_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_scenario.scenario_type = 'AUCTION' THEN
    v_top_k := COALESCE((v_scenario.resolution_rules ->> 'top_k')::INTEGER, 15);
    v_mult := COALESCE((v_scenario.resolution_rules ->> 'winner_user_multiplier')::NUMERIC, 1.5);
    v_loser_fee := COALESCE((v_scenario.resolution_rules ->> 'loser_fee_pct')::NUMERIC, 0.10);

    SELECT COALESCE(ARRAY_AGG(w.team_id), ARRAY[]::UUID[])
    INTO v_winner_ids
    FROM (
      SELECT s.team_id
      FROM public.r1_submissions s
      JOIN public.teams t ON t.id = s.team_id
      WHERE s.turn_number = p_turn
        AND t.status = 'ACTIVE_R1'
        AND s.ceo_locked_at IS NOT NULL
        AND s.cosigned_at IS NOT NULL
        AND s.resolved_at IS NULL
        AND COALESCE((s.decision_payload ->> 'bid_ec')::NUMERIC, 0) > 0
      ORDER BY
        COALESCE((s.decision_payload ->> 'bid_ec')::NUMERIC, 0) DESC,
        s.time_remaining_ms DESC,
        s.team_id ASC
      LIMIT v_top_k
    ) w;
  END IF;

  FOR v_team IN
    SELECT * FROM public.teams
    WHERE status = 'ACTIVE_R1'
    ORDER BY id ASC
    FOR UPDATE
  LOOP
    SELECT * INTO v_sub
    FROM public.r1_submissions s
    WHERE s.team_id = v_team.id AND s.turn_number = p_turn
    FOR UPDATE;

    IF FOUND AND v_sub.resolved_at IS NOT NULL THEN
      v_skipped_count := v_skipped_count + 1;
      CONTINUE;
    END IF;

    IF NOT FOUND THEN
      INSERT INTO public.r1_submissions (
        team_id, turn_number, decision_payload, time_remaining_ms
      )
      VALUES (
        v_team.id, p_turn, '{"indecision": true}'::jsonb, 0
      )
      RETURNING * INTO v_sub;
    END IF;

    -- Use persisted team-specific resolution rules if initialized, else base rules
    SELECT ts.resolution_rules INTO v_team_rules
    FROM public.r1_team_scenarios ts
    WHERE ts.team_id = v_team.id AND ts.turn_number = p_turn;
    IF NOT FOUND THEN
      v_team_rules := v_scenario.resolution_rules;
    END IF;

    v_dr := 0;
    v_du := 0;
    v_ds := 0;
    v_de := 0;

    IF v_sub.ceo_locked_at IS NULL OR v_sub.cosigned_at IS NULL THEN
      v_dr := -150;
      v_ds := -15;
    ELSIF v_scenario.scenario_type = 'PLAYBOOK' THEN
      v_rule := v_team_rules -> 'options' -> (v_sub.decision_payload ->> 'option_id');
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, 0);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
    ELSIF v_scenario.scenario_type = 'TERM_SHEET' THEN
      v_rule := v_team_rules -> 'choices' -> (v_sub.decision_payload ->> 'choice');
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, 0);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
    ELSIF v_scenario.scenario_type = 'SLIDER' THEN
      FOR v_cat IN SELECT jsonb_array_elements_text(v_team_rules -> 'categories') LOOP
        v_alloc_val := COALESCE((v_sub.decision_payload -> 'allocations' ->> v_cat)::NUMERIC, 0);
        v_floor_val := COALESCE((v_team_rules -> 'floors' ->> v_cat)::NUMERIC, 0);
        IF v_alloc_val < v_floor_val AND (v_team_rules -> 'penalties' ? v_cat) THEN
          v_rule := v_team_rules -> 'penalties' -> v_cat;
          v_dr := v_dr + COALESCE((v_rule ->> 'runway')::NUMERIC, 0);
          v_du := v_du + COALESCE((v_rule ->> 'users')::INTEGER, 0);
          v_ds := v_ds + COALESCE((v_rule ->> 'stability')::INTEGER, 0);
        ELSIF v_alloc_val >= v_floor_val AND (v_team_rules -> 'bonuses' ? v_cat) THEN
          v_rule := v_team_rules -> 'bonuses' -> v_cat;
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
      r1_equity = LEAST(100, GREATEST(0, r1_equity + v_de)),
      status = CASE
        WHEN (r1_runway + v_dr) <= 0 OR LEAST(100, GREATEST(0, r1_stability + v_ds)) <= 0
          THEN 'ELIMINATED_R1'
        ELSE status
      END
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

-- 6. Extend get_pre_event_readiness() to require 8/8 dynamic R1 scenarios per ACTIVE_R1 team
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
  v_active_r1_count INTEGER := 0;
  v_r1_dyn_complete INTEGER := 0;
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
  SELECT COUNT(*)::INTEGER INTO v_active_r1_count FROM public.teams WHERE status = 'ACTIVE_R1';
  SELECT COUNT(*)::INTEGER INTO v_r1_dyn_complete
  FROM (
    SELECT t.id
    FROM public.teams t
    JOIN public.r1_team_scenarios ts ON ts.team_id = t.id
    WHERE t.status = 'ACTIVE_R1'
    GROUP BY t.id
    HAVING COUNT(*) = 8
  ) dyn;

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
    AND v_r1_dyn_complete = v_active_r1_count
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
    jsonb_build_object('check', 'r1_dynamic_scenarios_complete', 'status', CASE WHEN v_active_r1_count > 0 AND v_r1_dyn_complete = v_active_r1_count THEN 'PASS' ELSE 'FAIL' END),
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
      'r1_dynamic_teams', v_r1_dyn_complete,
      'admins', v_admin_count,
      'judges', v_judge_count
    ),
    'checks', v_checks
  );
END;
$$;
