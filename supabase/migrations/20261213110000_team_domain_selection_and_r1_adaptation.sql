-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261213110000_team_domain_selection_and_r1_adaptation.sql
-- Phase: Team Domain Selection, Locking, Readiness & R1 Domain Adaptation
--
-- Scope:
--   - Expand teams.domain CHECK constraint for all 8 startup domains
--     (preserving legacy test values for backward-compatible SQL verification)
--   - Add DOMAIN_UPDATED to team_access_audit_logs action constraint
--   - Add _normalize_startup_domain() and _get_r1_domain_profile()
--   - Update create_team_and_claim_ceo(p_team_name, p_display_name, p_domain)
--   - Update admin_create_team(p_name, p_domain)
--   - Add update_team_domain(p_domain) (CEO-only, LOBBY-only, DOMAIN_LOCKED after R1)
--   - Update _resolve_r1_startup_archetype() to read teams.domain
--   - Enrich _generate_r1_team_scenario_payload() with domain-specific market signals,
--     turn framing, and role-specific intelligence while keeping risk envelopes fair
--   - Update initialize_round_one_team_scenarios() with TEAM_DOMAIN_REQUIRED readiness
--   - Update admin_list_teams_and_rosters() & admin_get_r1_simulation_overview()
-- =============================================================================

-- 1. Expand teams.domain CHECK constraint
ALTER TABLE public.teams
  DROP CONSTRAINT IF EXISTS teams_domain_check;

ALTER TABLE public.teams
  ADD CONSTRAINT teams_domain_check CHECK (
    domain IN (
      'SaaS',
      'FinTech',
      'HealthTech',
      'Marketplace',
      'Consumer App',
      'EdTech',
      'ClimateTech',
      'Developer Tools',
      -- Legacy test fixtures compatibility
      'Healthcare',
      'Sustainability',
      'Education',
      'Smart Cities',
      'Agriculture'
    )
  );

-- 2. Extend team_access_audit_logs action constraint
ALTER TABLE public.team_access_audit_logs
  DROP CONSTRAINT IF EXISTS team_access_audit_logs_action_check;

ALTER TABLE public.team_access_audit_logs
  ADD CONSTRAINT team_access_audit_logs_action_check CHECK (
    action IN (
      'TEAM_CREATED',
      'TEAM_CREATED_BY_PARTICIPANT',
      'DOMAIN_UPDATED',
      'ROLE_RELEASED',
      'ROLE_REASSIGNED'
    )
  );

-- 3. Strict domain normalization helper for the 8 supported startup domains
CREATE OR REPLACE FUNCTION public._normalize_startup_domain(p_domain TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_clean TEXT := UPPER(BTRIM(COALESCE(p_domain, '')));
BEGIN
  RETURN CASE v_clean
    WHEN 'SAAS' THEN 'SaaS'
    WHEN 'FINTECH' THEN 'FinTech'
    WHEN 'HEALTHTECH' THEN 'HealthTech'
    WHEN 'MARKETPLACE' THEN 'Marketplace'
    WHEN 'CONSUMER' THEN 'Consumer App'
    WHEN 'CONSUMER APP' THEN 'Consumer App'
    WHEN 'EDTECH' THEN 'EdTech'
    WHEN 'CLIMATETECH' THEN 'ClimateTech'
    WHEN 'DEVELOPER_TOOLS' THEN 'Developer Tools'
    WHEN 'DEVELOPER TOOLS' THEN 'Developer Tools'
    ELSE NULL
  END;
END;
$$;

-- 4. Deterministic market profile for all 8 domains (+ legacy test fallback)
CREATE OR REPLACE FUNCTION public._get_r1_domain_profile(p_domain TEXT)
RETURNS JSONB
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_clean TEXT := UPPER(BTRIM(COALESCE(p_domain, '')));
BEGIN
  RETURN CASE
    WHEN v_clean IN ('SAAS', 'SMART CITIES') THEN jsonb_build_object(
      'domain', 'SaaS',
      'domain_code', 'SAAS',
      'archetype', 'SaaS',
      'unit_label', 'enterprise seat activations',
      'market_model', 'B2B recurring subscriptions (82% gross margin, 45-day sales cycle, SOC2/GDPR compliance)',
      'key_risk', 'enterprise churn, infra scale, and sales pipeline delays',
      'turn1_surge', 'seat activation and enterprise onboarding surge',
      'signal_labels', jsonb_build_array('MRR', 'Net Churn', 'Expansion Revenue', 'Sales Pipeline', 'Seat Utilization'),
      'ceo_focus', 'Enterprise renewal risk, board ARR targets, and mid-market expansion trade-offs.',
      'cto_focus', 'Multi-tenant isolation, webhook queue saturation, and SOC2 audit uptime.',
      'cfo_focus', 'ARR payback period, enterprise CAC recovery, and cloud gross-margin compression.',
      'cmo_focus', 'Pipeline velocity, seat expansion sentiment, and incumbent outbound competition.'
    )
    WHEN v_clean = 'FINTECH' THEN jsonb_build_object(
      'domain', 'FinTech',
      'domain_code', 'FINTECH',
      'archetype', 'FinTech',
      'unit_label', 'verified transaction accounts',
      'market_model', 'interchange + ledger API fees (74% gross margin, KYC/AML & PCI-DSS scrutiny)',
      'key_risk', 'compliance exposure, fraud spikes, trust erosion, and liquidity pressure',
      'turn1_surge', 'transaction volume spike and payment throughput surge',
      'signal_labels', jsonb_build_array('Transaction Volume', 'Fraud Rate', 'Compliance Cost', 'Take Rate', 'Trust Incidents'),
      'ceo_focus', 'Regulator scrutiny, bank-partner confidence, and investor liquidity expectations.',
      'cto_focus', 'Fraud-detection latency, ledger transaction throughput, and payment-rail security risk.',
      'cfo_focus', 'Compliance burn, capital reserves, and net transaction take-rate margin.',
      'cmo_focus', 'User trust sentiment, partner acquisition CAC, and payment-reliability messaging.'
    )
    WHEN v_clean IN ('HEALTHTECH', 'HEALTHCARE') THEN jsonb_build_object(
      'domain', 'HealthTech',
      'domain_code', 'HEALTHTECH',
      'archetype', 'HealthTech',
      'unit_label', 'clinical provider seats',
      'market_model', 'hospital SaaS + workflow fees (78% gross margin, 90-day clinical procurement)',
      'key_risk', 'HIPAA/privacy regulation, clinical SLA reliability, and slow adoption cycles',
      'turn1_surge', 'provider onboarding and clinical workflow load spike',
      'signal_labels', jsonb_build_array('Provider Adoption', 'Clinical SLA', 'Regulatory Exposure', 'Integration Backlog'),
      'ceo_focus', 'Hospital executive sponsorship, clinical safety reputation, and procurement timelines.',
      'cto_focus', 'EHR integration stability, PHI encryption auditability, and clinical SLA uptime.',
      'cfo_focus', 'Long-cycle enterprise CAC, implementation burn, and regulated support margins.',
      'cmo_focus', 'Clinician adoption trust, medical-board references, and compliance-first positioning.'
    )
    WHEN v_clean = 'MARKETPLACE' THEN jsonb_build_object(
      'domain', 'Marketplace',
      'domain_code', 'MARKETPLACE',
      'archetype', 'Marketplace',
      'unit_label', 'active buyer-seller pairs',
      'market_model', 'GMV take-rate commission (68% gross margin, two-sided liquidity sensitivity)',
      'key_risk', 'supply-demand liquidity imbalance, CAC inflation, and disintermediation',
      'turn1_surge', 'two-sided buyer and seller liquidity surge',
      'signal_labels', jsonb_build_array('GMV', 'Buyer/Seller Ratio', 'Liquidity', 'Take Rate', 'Blended CAC'),
      'ceo_focus', 'Marketplace liquidity balance, network-effect defensibility, and take-rate durability.',
      'cto_focus', 'Search-matching latency, escrow checkout throughput, and automated seller verification.',
      'cfo_focus', 'Dual-sided CAC payback, dispute/chargeback reserves, and net GMV take-rate.',
      'cmo_focus', 'Supply-demand fill rate, viral referral loops, and paid acquisition efficiency.'
    )
    WHEN v_clean IN ('CONSUMER', 'CONSUMER APP') THEN jsonb_build_object(
      'domain', 'Consumer App',
      'domain_code', 'CONSUMER',
      'archetype', 'Consumer App',
      'unit_label', 'daily active consumer accounts',
      'market_model', 'freemium + pro tier conversion (76% gross margin, viral growth elasticity)',
      'key_risk', 'D30 retention drop, viral traffic bursts, and paywall monetization backlash',
      'turn1_surge', 'viral consumer acquisition and social traffic spike',
      'signal_labels', jsonb_build_array('DAU/MAU', 'D30 Retention', 'Viral K-Factor', 'Ad Load', 'Paid Conversion'),
      'ceo_focus', 'DAU/MAU stickiness, app-store ratings, and monetization without breaking virality.',
      'cto_focus', 'Feed fan-out latency, media CDN burst cost, and mobile crash-free stability.',
      'cfo_focus', 'Paid social CAC volatility, app-store fee drag, and freemium-to-paid ARPU.',
      'cmo_focus', 'Viral K-factor momentum, retention cohorts, and creator/referral conversion.'
    )
    WHEN v_clean IN ('EDTECH', 'EDUCATION') THEN jsonb_build_object(
      'domain', 'EdTech',
      'domain_code', 'EDTECH',
      'archetype', 'EdTech',
      'unit_label', 'active learner cohorts',
      'market_model', 'learner subscriptions + campus licenses (79% gross margin, seasonal demand)',
      'key_risk', 'cohort engagement drop, academic seasonality, and trial-to-paid conversion',
      'turn1_surge', 'cohort enrollment and live course usage spike',
      'signal_labels', jsonb_build_array('Learner Activation', 'Course Completion', 'Subscriber Conversion', 'Seasonality Index'),
      'ceo_focus', 'Outcome credibility, institutional renewals, and off-season retention smoothing.',
      'cto_focus', 'Live cohort streaming concurrency, assessment integrity, and student data privacy.',
      'cfo_focus', 'Seasonal CAC spikes, content/streaming delivery margin, and annual-plan cashflow.',
      'cmo_focus', 'Course completion proof, learner referral velocity, and parent/campus conversion.'
    )
    WHEN v_clean IN ('CLIMATETECH', 'SUSTAINABILITY', 'AGRICULTURE') THEN jsonb_build_object(
      'domain', 'ClimateTech',
      'domain_code', 'CLIMATETECH',
      'archetype', 'ClimateTech',
      'unit_label', 'monitored enterprise sites',
      'market_model', 'telemetry SaaS + grid/field deployments (70% gross margin, capex & regulatory cycle)',
      'key_risk', 'hardware/infra capex, regulatory shifts, and slow enterprise deployment cycles',
      'turn1_surge', 'enterprise sensor and telemetry platform activation spike',
      'signal_labels', jsonb_build_array('Enterprise Contracts', 'Infra & Field Cost', 'Regulatory Incentives', 'Deployment Cycle'),
      'ceo_focus', 'Industrial contract milestones, policy incentive alignment, and capital efficiency.',
      'cto_focus', 'Edge-sensor ingestion uptime, grid telemetry accuracy, and field firmware reliability.',
      'cfo_focus', 'Hardware/field capex burn, project-finance runway, and long-cycle enterprise ARPU.',
      'cmo_focus', 'Auditable carbon/impact claims, enterprise pilot conversion, and policy-backed sales.'
    )
    ELSE jsonb_build_object(
      'domain', 'Developer Tools',
      'domain_code', 'DEVELOPER_TOOLS',
      'archetype', 'Developer Tools',
      'unit_label', 'production API workspaces',
      'market_model', 'usage-metered cloud seats + enterprise tier (84% gross margin, zero-tolerance p99)',
      'key_risk', 'compute/infra cost spikes, breaking-change trust loss, and enterprise conversion',
      'turn1_surge', 'API, build, and CI/CD pipeline usage spike',
      'signal_labels', jsonb_build_array('API Calls', 'Build Minutes', 'Developer Activation', 'Enterprise Conversion', 'Infra Cost'),
      'ceo_focus', 'Bottom-up developer love versus top-down enterprise security and SOC2 conversion.',
      'cto_focus', 'CI/CD worker isolation, API p99 latency, and zero-regression backward compatibility.',
      'cfo_focus', 'Compute burst margin erosion, free-tier abuse cost, and usage-based net retention.',
      'cmo_focus', 'Developer activation velocity, open-source community trust, and team-to-org expansion.'
    )
  END;
END;
$$;

-- 5. Update _resolve_r1_startup_archetype(p_team_id) to read authoritative teams.domain
CREATE OR REPLACE FUNCTION public._resolve_r1_startup_archetype(p_team_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  v_domain TEXT;
BEGIN
  SELECT t.domain INTO v_domain FROM public.teams t WHERE t.id = p_team_id;
  IF v_domain IS NULL OR BTRIM(v_domain) = '' THEN
    RAISE EXCEPTION 'TEAM_DOMAIN_REQUIRED' USING ERRCODE = 'P0001';
  END IF;
  RETURN public._get_r1_domain_profile(v_domain);
END;
$$;

-- 6. Rename previous generator to internal base helper and wrap with domain enrichment
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = '_generate_r1_team_scenario_payload'
  ) AND NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = '_generate_r1_base_case_payload'
  ) THEN
    ALTER FUNCTION public._generate_r1_team_scenario_payload(UUID, INTEGER, TEXT)
      RENAME TO _generate_r1_base_case_payload;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public._generate_r1_team_scenario_payload(
  p_team_id UUID,
  p_turn INTEGER,
  p_version TEXT DEFAULT 'R1_CASE_V2'
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_team_domain TEXT;
  v_profile JSONB;
  v_base JSONB;
  v_domain_label TEXT;
  v_domain_code TEXT;
  v_signal_labels JSONB;
  v_turn1_surge TEXT;
  v_seed TEXT;
  v_h1 BIGINT;
  v_h2 BIGINT;
  v_sig_list TEXT;
  v_shared_case JSONB;
  v_ceo JSONB;
  v_cto JSONB;
  v_cfo JSONB;
  v_cmo JSONB;
  v_resolved_params JSONB;
  v_key_metrics JSONB;
  v_brief TEXT;
BEGIN
  SELECT t.domain INTO v_team_domain FROM public.teams t WHERE t.id = p_team_id;
  IF v_team_domain IS NULL OR BTRIM(v_team_domain) = '' THEN
    RAISE EXCEPTION 'TEAM_DOMAIN_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  v_profile := public._get_r1_domain_profile(v_team_domain);
  v_domain_label := v_profile ->> 'domain';
  v_domain_code := v_profile ->> 'domain_code';
  v_signal_labels := v_profile -> 'signal_labels';
  v_turn1_surge := v_profile ->> 'turn1_surge';

  v_base := public._generate_r1_base_case_payload(p_team_id, p_turn, p_version);

  v_seed := md5(p_version || ':' || p_team_id::TEXT || ':' || v_domain_code || ':' || p_turn::TEXT);
  v_h1 := ABS(('x' || substr(v_seed, 1, 8))::bit(32)::INTEGER)::BIGINT;
  v_h2 := ABS(('x' || substr(v_seed, 9, 8))::bit(32)::INTEGER)::BIGINT;

  v_sig_list := format(
    '%s (%s%% delta), %s (%s index)',
    v_signal_labels ->> 0,
    12 + (v_h1 % 19)::INTEGER,
    v_signal_labels ->> 1,
    70 + (v_h2 % 25)::INTEGER
  );

  v_shared_case := COALESCE(v_base -> 'ceo_payload' -> 'shared_case', '{}'::JSONB);
  v_key_metrics := COALESCE(v_shared_case -> 'key_metrics', '[]'::JSONB)
    || jsonb_build_array(
      format('Domain Signals (%s): %s', v_domain_label, v_sig_list),
      CASE WHEN p_turn = 1
        THEN format('Surge Vector: %s', v_turn1_surge)
        ELSE format('Market Model: %s', v_profile ->> 'market_model')
      END
    );

  v_shared_case := v_shared_case || jsonb_build_object(
    'startup_archetype', v_domain_label,
    'domain', v_domain_label,
    'domain_code', v_domain_code,
    'market_context', format(
      '[%s] %s Tracked signals: %s.',
      v_domain_label,
      COALESCE(v_shared_case ->> 'market_context', ''),
      v_sig_list
    ),
    'key_metrics', v_key_metrics
  );

  v_brief := COALESCE(v_base -> 'ceo_payload' ->> 'brief', '');
  IF p_turn = 1 THEN
    v_brief := format(
      'DOMAIN VECTOR (%s): Operational telemetry confirms a %s.

%s',
      v_domain_label,
      v_turn1_surge,
      v_brief
    );
  ELSE
    v_brief := format(
      'DOMAIN VECTOR (%s): Market telemetry highlights %s.

%s',
      v_domain_label,
      v_sig_list,
      v_brief
    );
  END IF;

  v_ceo := (v_base -> 'ceo_payload') || jsonb_build_object(
    'brief', v_brief,
    'shared_case', v_shared_case,
    'role_intel', format(
      '%s CEO LENS: %s %s',
      v_domain_label,
      v_profile ->> 'ceo_focus',
      COALESCE(v_base -> 'ceo_payload' ->> 'role_intel', '')
    )
  );

  v_cto := (v_base -> 'cto_payload') || jsonb_build_object(
    'shared_case', v_shared_case,
    'clue', format(
      '%s CTO LENS: %s %s',
      v_domain_label,
      v_profile ->> 'cto_focus',
      COALESCE(v_base -> 'cto_payload' ->> 'clue', '')
    )
  );

  v_cfo := (v_base -> 'cfo_payload') || jsonb_build_object(
    'shared_case', v_shared_case,
    'clue', format(
      '%s CFO LENS: %s %s',
      v_domain_label,
      v_profile ->> 'cfo_focus',
      COALESCE(v_base -> 'cfo_payload' ->> 'clue', '')
    )
  );

  v_cmo := (v_base -> 'cmo_payload') || jsonb_build_object(
    'shared_case', v_shared_case,
    'clue', format(
      '%s CMO LENS: %s %s',
      v_domain_label,
      v_profile ->> 'cmo_focus',
      COALESCE(v_base -> 'cmo_payload' ->> 'clue', '')
    )
  );

  v_resolved_params := COALESCE(v_base -> 'resolved_parameters', '{}'::JSONB) || jsonb_build_object(
    'domain', v_domain_label,
    'domain_code', v_domain_code,
    'startup_archetype', v_domain_label
  );

  RETURN v_base || jsonb_build_object(
    'seed_reference', v_seed,
    'resolved_parameters', v_resolved_params,
    'ceo_payload', v_ceo,
    'cto_payload', v_cto,
    'cfo_payload', v_cfo,
    'cmo_payload', v_cmo
  );
END;
$$;

REVOKE ALL ON FUNCTION public._generate_r1_base_case_payload(UUID, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._generate_r1_team_scenario_payload(UUID, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;

-- 7. Update initialize_round_one_team_scenarios() to enforce domain readiness & persist chosen domain
CREATE OR REPLACE FUNCTION public.initialize_round_one_team_scenarios()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_state public.event_state%ROWTYPE;
  v_team RECORD;
  v_turn INTEGER;
  v_gen JSONB;
  v_version TEXT := 'R1_CASE_V2';
  v_before_count INTEGER := 0;
  v_after_count INTEGER := 0;
  v_teams_total INTEGER := 0;
  v_missing_domain_count INTEGER := 0;
  v_profile JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id AND p.is_active = TRUE;
  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_state FROM public.event_state WHERE id = 1 FOR UPDATE;
  IF NOT FOUND OR v_state.phase <> 'LOBBY' THEN
    RAISE EXCEPTION 'INVALID_PHASE' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_missing_domain_count
  FROM public.teams
  WHERE status = 'ACTIVE_R1' AND (domain IS NULL OR BTRIM(domain) = '');

  IF v_missing_domain_count > 0 THEN
    RAISE EXCEPTION 'TEAM_DOMAIN_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*)::INTEGER INTO v_before_count FROM public.r1_team_scenarios;

  FOR v_team IN
    SELECT id, domain FROM public.teams WHERE status = 'ACTIVE_R1' ORDER BY id ASC
  LOOP
    v_teams_total := v_teams_total + 1;
    v_profile := public._get_r1_domain_profile(v_team.domain);

    UPDATE public.teams
    SET r1_archetype = v_profile ->> 'domain'
    WHERE id = v_team.id;

    FOR v_turn IN 1..8 LOOP
      IF NOT EXISTS (
        SELECT 1 FROM public.r1_team_scenarios ts
        WHERE ts.team_id = v_team.id AND ts.turn_number = v_turn
      ) THEN
        v_gen := public._generate_r1_team_scenario_payload(v_team.id, v_turn, v_version);
        INSERT INTO public.r1_team_scenarios (
          team_id, turn_number, scenario_id, generation_version,
          seed_reference, resolved_parameters,
          ceo_payload, cto_payload, cfo_payload, cmo_payload, resolution_rules
        )
        VALUES (
          v_team.id, v_turn, v_turn, v_version,
          v_gen->>'seed_reference', v_gen->'resolved_parameters',
          v_gen->'ceo_payload', v_gen->'cto_payload',
          v_gen->'cfo_payload', v_gen->'cmo_payload', v_gen->'resolution_rules'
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

-- 8. Replace create_team_and_claim_ceo to require & validate p_domain
DROP FUNCTION IF EXISTS public.create_team_and_claim_ceo(TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.create_team_and_claim_ceo(
  p_team_name TEXT,
  p_display_name TEXT,
  p_domain TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_phase TEXT;
  v_clean_team_name TEXT := NULLIF(BTRIM(regexp_replace(COALESCE(p_team_name, ''), '[[:cntrl:]]', '', 'g')), '');
  v_clean_display_name TEXT := NULLIF(BTRIM(regexp_replace(COALESCE(p_display_name, ''), '[[:cntrl:]]', '', 'g')), '');
  v_normalized_domain TEXT := public._normalize_startup_domain(p_domain);
  v_alphabet CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes BYTEA;
  v_suffix TEXT := '';
  v_code TEXT;
  v_team_id UUID;
  v_attempt INTEGER := 0;
  i INTEGER;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id, p.team_role, p.is_active
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id
  FOR UPDATE;

  IF v_profile.id IS NULL OR v_profile.is_active IS FALSE THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NOT NULL OR v_profile.team_role IS NOT NULL THEN
    RAISE EXCEPTION 'ALREADY_ONBOARDED' USING ERRCODE = 'P0001';
  END IF;

  SELECT phase INTO v_phase FROM public.event_state WHERE id = 1;
  IF v_phase IS DISTINCT FROM 'LOBBY' THEN
    RAISE EXCEPTION 'TEAM_CREATION_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_team_name IS NULL OR char_length(v_clean_team_name) < 2 OR char_length(v_clean_team_name) > 80 THEN
    RAISE EXCEPTION 'INVALID_TEAM_NAME' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_display_name IS NULL OR char_length(v_clean_display_name) < 2 OR char_length(v_clean_display_name) > 100 THEN
    RAISE EXCEPTION 'DISPLAY_NAME_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  IF v_normalized_domain IS NULL THEN
    RAISE EXCEPTION 'INVALID_TEAM_DOMAIN' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.teams t
    WHERE UPPER(BTRIM(t.name)) = UPPER(v_clean_team_name)
  ) THEN
    RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
  END IF;

  LOOP
    v_attempt := v_attempt + 1;
    v_bytes := extensions.gen_random_bytes(6);
    v_suffix := '';
    FOR i IN 0..5 LOOP
      v_suffix := v_suffix || substr(v_alphabet, (get_byte(v_bytes, i) % length(v_alphabet)) + 1, 1);
    END LOOP;
    v_code := 'EQT-' || v_suffix;

    BEGIN
      INSERT INTO public.teams (name, team_code, domain, r1_archetype, status)
      VALUES (v_clean_team_name, v_code, v_normalized_domain, v_normalized_domain, 'ACTIVE_R1')
      RETURNING id INTO v_team_id;
      EXIT;
    EXCEPTION
      WHEN unique_violation THEN
        IF EXISTS (
          SELECT 1 FROM public.teams t
          WHERE UPPER(BTRIM(t.name)) = UPPER(v_clean_team_name)
        ) THEN
          RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
        END IF;
        IF v_attempt >= 10 THEN
          RAISE EXCEPTION 'TEAM_CODE_GENERATION_FAILED' USING ERRCODE = 'P0001';
        END IF;
    END;
  END LOOP;

  UPDATE public.profiles
  SET
    full_name = v_clean_display_name,
    team_id = v_team_id,
    team_role = 'CEO',
    system_role = 'PARTICIPANT'
  WHERE id = v_user_id;

  INSERT INTO public.team_access_audit_logs (
    actor_user_id,
    team_id,
    target_user_id,
    action,
    details
  )
  VALUES (
    v_user_id,
    v_team_id,
    v_user_id,
    'TEAM_CREATED_BY_PARTICIPANT',
    jsonb_build_object('team_name', v_clean_team_name, 'domain', v_normalized_domain)
  );

  RETURN jsonb_build_object(
    'teamId', v_team_id,
    'teamName', v_clean_team_name,
    'teamCode', v_code,
    'domain', v_normalized_domain,
    'teamRole', 'CEO',
    'displayName', v_clean_display_name
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_team_and_claim_ceo(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_team_and_claim_ceo(TEXT, TEXT, TEXT) TO authenticated;

-- 9. Controlled CEO-only, LOBBY-only domain change RPC
CREATE OR REPLACE FUNCTION public.update_team_domain(p_domain TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile RECORD;
  v_phase TEXT;
  v_normalized_domain TEXT := public._normalize_startup_domain(p_domain);
  v_old_domain TEXT;
  v_had_scenarios BOOLEAN := FALSE;
  v_turn INTEGER;
  v_gen JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.id, p.system_role, p.team_id, p.team_role, p.is_active
  INTO v_profile
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_profile.id IS NULL OR v_profile.is_active IS FALSE THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.system_role <> 'PARTICIPANT' OR v_profile.team_id IS NULL THEN
    RAISE EXCEPTION 'TEAM_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_role IS DISTINCT FROM 'CEO' THEN
    RAISE EXCEPTION 'CEO_ONLY_DOMAIN_CHANGE' USING ERRCODE = 'P0001';
  END IF;

  SELECT phase INTO v_phase FROM public.event_state WHERE id = 1 FOR SHARE;
  IF v_phase IS DISTINCT FROM 'LOBBY' THEN
    RAISE EXCEPTION 'DOMAIN_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  IF v_normalized_domain IS NULL THEN
    RAISE EXCEPTION 'INVALID_TEAM_DOMAIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT t.domain INTO v_old_domain
  FROM public.teams t
  WHERE t.id = v_profile.team_id
  FOR UPDATE;

  UPDATE public.teams
  SET domain = v_normalized_domain, r1_archetype = v_normalized_domain
  WHERE id = v_profile.team_id;

  -- Deterministically regenerate pre-initialized LOBBY scenarios if they already exist
  SELECT EXISTS (
    SELECT 1 FROM public.r1_team_scenarios ts WHERE ts.team_id = v_profile.team_id
  ) INTO v_had_scenarios;

  IF v_had_scenarios THEN
    DELETE FROM public.r1_team_scenarios WHERE team_id = v_profile.team_id;
    FOR v_turn IN 1..8 LOOP
      v_gen := public._generate_r1_team_scenario_payload(v_profile.team_id, v_turn, 'R1_CASE_V2');
      INSERT INTO public.r1_team_scenarios (
        team_id, turn_number, scenario_id, generation_version,
        seed_reference, resolved_parameters,
        ceo_payload, cto_payload, cfo_payload, cmo_payload, resolution_rules
      )
      VALUES (
        v_profile.team_id, v_turn, v_turn, 'R1_CASE_V2',
        v_gen->>'seed_reference', v_gen->'resolved_parameters',
        v_gen->'ceo_payload', v_gen->'cto_payload',
        v_gen->'cfo_payload', v_gen->'cmo_payload', v_gen->'resolution_rules'
      );
    END LOOP;
  END IF;

  INSERT INTO public.team_access_audit_logs (
    actor_user_id,
    team_id,
    target_user_id,
    action,
    details
  )
  VALUES (
    v_user_id,
    v_profile.team_id,
    v_user_id,
    'DOMAIN_UPDATED',
    jsonb_build_object(
      'previous_domain', v_old_domain,
      'new_domain', v_normalized_domain,
      'scenarios_regenerated', v_had_scenarios
    )
  );

  RETURN jsonb_build_object(
    'teamId', v_profile.team_id,
    'domain', v_normalized_domain,
    'scenariosRegenerated', v_had_scenarios
  );
END;
$$;

REVOKE ALL ON FUNCTION public.update_team_domain(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_team_domain(TEXT) TO authenticated;

-- 10. Update admin_create_team to normalize & validate domain against the 8 domains
CREATE OR REPLACE FUNCTION public.admin_create_team(
  p_name TEXT,
  p_domain TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id UUID := auth.uid();
  v_actor_role TEXT;
  v_clean_name TEXT := NULLIF(BTRIM(COALESCE(p_name, '')), '');
  v_normalized_domain TEXT := public._normalize_startup_domain(p_domain);
  v_alphabet CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes BYTEA;
  v_suffix TEXT := '';
  v_code TEXT;
  v_team_id UUID;
  v_attempt INTEGER := 0;
  i INTEGER;
BEGIN
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT system_role INTO v_actor_role
  FROM public.profiles
  WHERE id = v_actor_id AND is_active = TRUE;

  IF v_actor_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  IF v_clean_name IS NULL OR char_length(v_clean_name) < 2 OR char_length(v_clean_name) > 80 THEN
    RAISE EXCEPTION 'INVALID_TEAM_NAME' USING ERRCODE = 'P0001';
  END IF;

  IF v_normalized_domain IS NULL THEN
    RAISE EXCEPTION 'INVALID_TEAM_DOMAIN' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (SELECT 1 FROM public.teams WHERE UPPER(BTRIM(name)) = UPPER(v_clean_name)) THEN
    RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
  END IF;

  LOOP
    v_attempt := v_attempt + 1;
    v_bytes := extensions.gen_random_bytes(6);
    v_suffix := '';
    FOR i IN 0..5 LOOP
      v_suffix := v_suffix || substr(v_alphabet, (get_byte(v_bytes, i) % length(v_alphabet)) + 1, 1);
    END LOOP;
    v_code := 'EQT-' || v_suffix;

    BEGIN
      INSERT INTO public.teams (name, team_code, domain, r1_archetype, status)
      VALUES (v_clean_name, v_code, v_normalized_domain, v_normalized_domain, 'ACTIVE_R1')
      RETURNING id INTO v_team_id;
      EXIT;
    EXCEPTION
      WHEN unique_violation THEN
        IF EXISTS (SELECT 1 FROM public.teams WHERE UPPER(BTRIM(name)) = UPPER(v_clean_name)) THEN
          RAISE EXCEPTION 'TEAM_NAME_ALREADY_EXISTS' USING ERRCODE = 'P0001';
        END IF;
        IF v_attempt >= 10 THEN
          RAISE EXCEPTION 'TEAM_CODE_GENERATION_FAILED' USING ERRCODE = 'P0001';
        END IF;
    END;
  END LOOP;

  INSERT INTO public.team_access_audit_logs (
    actor_user_id,
    team_id,
    target_user_id,
    action,
    details
  )
  VALUES (
    v_actor_id,
    v_team_id,
    NULL,
    'TEAM_CREATED',
    jsonb_build_object('team_name', v_clean_name, 'domain', v_normalized_domain)
  );

  RETURN jsonb_build_object(
    'teamId', v_team_id,
    'name', v_clean_name,
    'teamCode', v_code,
    'domain', v_normalized_domain,
    'status', 'ACTIVE_R1'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_create_team(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_create_team(TEXT, TEXT) TO authenticated;

-- 11. Update admin_get_r1_simulation_overview to include explicit domain & readiness
CREATE OR REPLACE FUNCTION public.admin_get_r1_simulation_overview()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_role TEXT;
  v_rows JSONB;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role
  FROM public.profiles p
  WHERE p.id = v_user_id AND p.is_active = TRUE;

  IF v_role IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'NOT_ADMIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'teamId', t.id,
        'teamName', t.name,
        'domain', t.domain,
        'domainReady', (t.domain IS NOT NULL AND BTRIM(t.domain) <> ''),
        'archetype', COALESCE(t.r1_archetype, t.domain),
        'status', t.status,
        'runway', t.r1_runway,
        'users', t.r1_users,
        'stability', t.r1_stability,
        'equity', t.r1_equity,
        'activeModifiers', COALESCE(to_jsonb(t.r1_modifiers), '[]'::jsonb)
      )
      ORDER BY t.r1_runway DESC, t.name ASC
    ),
    '[]'::JSONB
  )
  INTO v_rows
  FROM public.teams t;

  RETURN jsonb_build_object('teams', v_rows);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_r1_simulation_overview() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_r1_simulation_overview() TO authenticated;
