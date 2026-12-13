-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261213100000_r1_advanced_case_simulation.sql
-- Phase: EWE-021 (Founder's Gauntlet Advanced Case & Market Simulation)
--
-- Scope:
--   - Add r1_archetype & r1_modifiers to public.teams
--   - Add applied_modifiers & new_modifier to public.r1_submissions
--   - Upgrade _generate_r1_team_scenario_payload() to R1_CASE_V2 with:
--       * 6 deterministic Startup Archetypes
--       * 250-600 word structured business cases per turn
--       * 60-180 word role-specific intelligence + 3-5 quantified signals
--       * Non-obvious 3-4 option trade-offs & compounding modifiers
--   - Upgrade resolve_r1_turn() to apply & persist cross-turn modifiers
--   - Add admin_get_r1_simulation_overview() for Admin visibility
-- =============================================================================

ALTER TABLE public.teams
  ADD COLUMN IF NOT EXISTS r1_archetype TEXT,
  ADD COLUMN IF NOT EXISTS r1_modifiers TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[];

ALTER TABLE public.r1_submissions
  ADD COLUMN IF NOT EXISTS applied_modifiers TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  ADD COLUMN IF NOT EXISTS new_modifier TEXT;

-- Helper: deterministic startup archetype assignment
CREATE OR REPLACE FUNCTION public._resolve_r1_startup_archetype(p_team_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_hash BIGINT;
  v_idx INTEGER;
BEGIN
  v_hash := ABS(('x' || substr(md5(p_team_id::TEXT || ':archetype'), 1, 8))::bit(32)::INTEGER)::BIGINT;
  v_idx := (v_hash % 6)::INTEGER;

  RETURN CASE v_idx
    WHEN 0 THEN jsonb_build_object(
      'archetype', 'SaaS',
      'unit_label', 'enterprise seat activations',
      'market_model', 'B2B recurring subscriptions (82% gross margin, 45-day sales cycle)',
      'key_risk', 'enterprise churn and SOC2 compliance delays'
    )
    WHEN 1 THEN jsonb_build_object(
      'archetype', 'FinTech',
      'unit_label', 'verified transaction accounts',
      'market_model', 'interchange + ledger API fees (74% gross margin, high regulatory scrutiny)',
      'key_risk', 'settlement SLA penalties and compliance audits'
    )
    WHEN 2 THEN jsonb_build_object(
      'archetype', 'HealthTech',
      'unit_label', 'clinical provider seats',
      'market_model', 'hospital SaaS + workflow fees (78% gross margin, strict privacy mandates)',
      'key_risk', 'HIPAA/privacy breach exposure and clinical downtime'
    )
    WHEN 3 THEN jsonb_build_object(
      'archetype', 'Marketplace',
      'unit_label', 'active buyer-seller pairs',
      'market_model', 'take-rate commission (68% gross margin, two-sided liquidity sensitivity)',
      'key_risk', 'supply-demand imbalance and CAC inflation'
    )
    WHEN 4 THEN jsonb_build_object(
      'archetype', 'Consumer',
      'unit_label', 'daily active consumer accounts',
      'market_model', 'freemium + pro tier conversion (76% gross margin, viral growth elasticity)',
      'key_risk', 'paywall churn and viral traffic spikes'
    )
    ELSE jsonb_build_object(
      'archetype', 'Developer Tools',
      'unit_label', 'production API workspaces',
      'market_model', 'usage-metered cloud seats (84% gross margin, zero-tolerance latency)',
      'key_risk', 'CI/CD outage contagion and developer trust erosion'
    )
  END;
END;
$$;

-- Upgraded deterministic R1_CASE_V2 generator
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
  v_base public.r1_scenarios%ROWTYPE;
  v_arch JSONB;
  v_arch_name TEXT;
  v_unit_label TEXT;
  v_market_model TEXT;
  v_key_risk TEXT;
  v_seed TEXT;
  v_b1 BIGINT;
  v_b2 BIGINT;
  v_b3 BIGINT;
  v_b4 BIGINT;
  v_params JSONB := '{}'::JSONB;
  v_shared_case JSONB;
  v_brief TEXT;
  v_ceo JSONB;
  v_cto JSONB;
  v_cfo JSONB;
  v_cmo JSONB;
  v_rules JSONB;

  -- Parameterized numbers
  v_mult NUMERIC;
  v_cost1 INTEGER;
  v_cost2 INTEGER;
  v_cost3 INTEGER;
  v_u1 INTEGER;
  v_u2 INTEGER;
  v_u3 INTEGER;
  v_cac INTEGER;
  v_arpu INTEGER;
  v_exploit_pct INTEGER;
  v_churn_pct INTEGER;
BEGIN
  SELECT * INTO v_base FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SCENARIO_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  v_arch := public._resolve_r1_startup_archetype(p_team_id);
  v_arch_name := v_arch ->> 'archetype';
  v_unit_label := v_arch ->> 'unit_label';
  v_market_model := v_arch ->> 'market_model';
  v_key_risk := v_arch ->> 'key_risk';

  v_seed := md5(p_version || ':' || p_team_id::TEXT || ':' || p_turn::TEXT);
  v_b1 := ABS(('x' || substr(v_seed, 1, 8))::bit(32)::INTEGER)::BIGINT;
  v_b2 := ABS(('x' || substr(v_seed, 9, 8))::bit(32)::INTEGER)::BIGINT;
  v_b3 := ABS(('x' || substr(v_seed, 17, 8))::bit(32)::INTEGER)::BIGINT;
  v_b4 := ABS(('x' || substr(v_seed, 25, 8))::bit(32)::INTEGER)::BIGINT;

  v_cac := 18 + (v_b1 % 11)::INTEGER;
  v_arpu := 42 + (v_b2 % 19)::INTEGER;

  IF p_turn = 1 THEN
    v_mult := ROUND((2.1 + ((v_b2 % 8) * 0.1))::NUMERIC, 1);
    v_cost1 := 155 + (v_b1 % 31)::INTEGER; -- 155..185
    v_cost2 := 90 + (v_b2 % 21)::INTEGER;  -- 90..110
    v_cost3 := 45 + (v_b3 % 21)::INTEGER;  -- 45..65
    v_u1 := 280 + (v_b2 % 51)::INTEGER;    -- 280..330
    v_u2 := 180 + (v_b3 % 41)::INTEGER;    -- 180..220
    v_u3 := 110 + (v_b4 % 31)::INTEGER;    -- 110..140

    v_params := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'traffic_multiplier', v_mult,
      'auto_scale_cost', v_cost1,
      'edge_cache_cost', v_cost2,
      'quick_patch_cost', v_cost3,
      'auto_scale_users', v_u1,
      'edge_cache_users', v_u2,
      'quick_patch_users', v_u3
    );

    v_brief := format(
      'COMPANY & ARCHETYPE CONTEXT: Your %s venture (%s) just crossed public beta with 500 %s. Over the last 6 hours, an unexpected industry mention triggered a %sx traffic surge across your primary onboarding funnel. Support queues have tripled, and your founding team has 90 seconds to commit an operational response before peak North American traffic hits.

MARKET & COMPETITIVE PRESSURE: Two well-funded incumbents are running aggressive counter-campaigns this week, driving paid CAC up 18%% to %s EC across the sector. Because your organic waitlist is converting at %s EC ARPU without paid ad spend, losing this wave means handing high-intent %s directly to competitors. However, investors have warned that reckless cloud burn without unit-economics discipline will hurt your Series A narrative.

OPERATIONAL & FINANCIAL CONSTRAINTS: Your cluster is running near single-region saturation. Cloud spot-instance pricing spiked 22%% overnight, while enterprise prospects in your pipeline are watching your status page closely. A full multi-region auto-scale protects uptime and builds long-term infrastructure headroom, whereas an edge-cache degradation tier trims cloud spend at the cost of slower onboarding. A quick hotfix preserves short-term cash but leaves technical debt that will compound security and scaling costs in future turns. Holding steady without intervention risks a cascading outage and severe SLA penalties. Every executive must share their role-specific telemetry before locking a binding decision, because no single perspective captures both unit economics and infrastructure risk.',
      v_arch_name, v_market_model, v_unit_label, v_mult, v_cac, v_arpu, v_unit_label
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', format('Sector CAC rose 18%% to %s EC; organic ARPU averages %s EC.', v_cac, v_arpu),
      'company_context', format('Operating %s with %s.', v_arch_name, v_market_model),
      'external_pressure', 'Incumbent counter-campaigns + 22% overnight spot-cloud spike.',
      'timeline', '90-second executive lock before peak traffic wave.',
      'key_metrics', jsonb_build_array(
        format('Traffic Surge: %sx baseline', v_mult),
        format('Sector CAC: %s EC (+18%%)', v_cac),
        format('Target ARPU: %s EC', v_arpu),
        format('Primary Risk: %s', v_key_risk)
      )
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', format('BOARD & STRATEGY BRIEF: Your lead angel expects decisive execution that balances growth against survival. Key risk for %s is %s. Coordinate with CTO on cluster saturation, CFO on immediate EC burn vs SLA penalty exposure, and CMO on how many %s will actually convert versus churn under degraded latency.', v_arch_name, v_key_risk, v_unit_label),
      'options', jsonb_build_array(
        jsonb_build_object('id', 'AUTO_SCALE', 'label', 'Multi-Region Auto-Scale', 'summary', 'Provision elastic capacity and lock in INFRA_HEADROOM.'),
        jsonb_build_object('id', 'EDGE_CACHE', 'label', 'Edge-Cache Degradation', 'summary', 'Throttle non-critical jobs and serve cached onboarding.'),
        jsonb_build_object('id', 'QUICK_PATCH', 'label', 'Emergency Rate-Limit Patch', 'summary', 'Minimal cash spend; leaves TECH_DEBT_HIGH.'),
        jsonb_build_object('id', 'DO_NOTHING', 'label', 'Hold Steady', 'summary', 'Avoid spend and absorb full surge risk.')
      )
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CTO TELEMETRY (%s): Primary database connections are at 91%% saturation under %sx load. Multi-Region Auto-Scale (+4%% stability) eliminates queueing and creates INFRA_HEADROOM (-20 EC cloud savings and +4%% stability in later turns). Edge-Cache Degradation (-6%% stability) caps queue depth via async workers. Quick Patch (-18%% stability) bypasses connection pooling and injects TECH_DEBT_HIGH (+45 EC remediation surcharge in Turn 2). Holding steady carries an 88%% outage probability (-42%% stability).', v_arch_name, v_mult),
      'role_facts', jsonb_build_array(
        format('DB Connection Saturation: 91%% at %sx load', v_mult),
        'Auto-Scale: +4% stability + INFRA_HEADROOM modifier',
        'Quick Patch: -18% stability + TECH_DEBT_HIGH (+45 EC Turn 2 cost)',
        'Hold Steady: 88% cascading crash risk (-42% stability)'
      )
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CFO TREASURY MEMO: Multi-Region Auto-Scale requires %s EC upfront, while Edge-Cache Degradation costs %s EC and Quick Patch costs %s EC. However, a cascading outage under Hold Steady triggers 240 EC in SLA credits and emergency recovery fees. At %s EC ARPU, capturing high-intent %s offsets the Auto-Scale outlay within two quarters if runway stays above 700 EC.', v_arch_name, v_cost1, v_cost2, v_cost3, v_arpu, v_unit_label),
      'role_facts', jsonb_build_array(
        format('Auto-Scale Cost: %s EC', v_cost1),
        format('Edge-Cache Cost: %s EC', v_cost2),
        format('Quick Patch Cost: %s EC', v_cost3),
        'Unmitigated Outage Penalty: -240 EC SLA & recovery'
      )
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO DEMAND SIGNAL: Organic waitlist conversion is surging for %s. Full uptime under Auto-Scale captures +%s %s at zero paid CAC. Edge-Cache latency drops funnel conversion by 35%%, yielding +%s %s. Quick Patch causes visible checkout/auth errors, capping net additions at +%s %s. An outage destroys launch momentum (-120 %s).', v_arch_name, v_u1, v_unit_label, v_u2, v_unit_label, v_u3, v_unit_label, v_unit_label),
      'role_facts', jsonb_build_array(
        format('Auto-Scale Net Growth: +%s %s', v_u1, v_unit_label),
        format('Edge-Cache Net Growth: +%s %s', v_u2, v_unit_label),
        format('Quick Patch Net Growth: +%s %s', v_u3, v_unit_label),
        'Outage Churn Impact: -120 active accounts'
      )
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'AUTO_SCALE', jsonb_build_object('runway', -v_cost1, 'users', v_u1, 'stability', 4, 'equity', 0, 'new_modifier', 'INFRA_HEADROOM'),
        'EDGE_CACHE', jsonb_build_object('runway', -v_cost2, 'users', v_u2, 'stability', -6, 'equity', 0),
        'QUICK_PATCH', jsonb_build_object('runway', -v_cost3, 'users', v_u3, 'stability', -18, 'equity', 0, 'new_modifier', 'TECH_DEBT_HIGH'),
        'DO_NOTHING', jsonb_build_object('runway', -240, 'users', -120, 'stability', -42, 'equity', 0, 'new_modifier', 'TECH_DEBT_HIGH')
      )
    );

  ELSIF p_turn = 2 THEN
    v_exploit_pct := 62 + (v_b1 % 23)::INTEGER; -- 62..84%
    v_cost1 := 130 + (v_b1 % 26)::INTEGER;      -- 130..155 (+45 if TECH_DEBT_HIGH)
    v_cost2 := 70 + (v_b2 % 21)::INTEGER;       -- 70..90

    v_params := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'exploit_probability_pct', v_exploit_pct,
      'sprint_base_cost', v_cost1,
      'waf_cost', v_cost2
    );

    v_brief := format(
      'COMPANY & INCIDENT CONTEXT: Security researchers privately disclosed a zero-day authentication-token flaw affecting your %s stack (%s). Telemetry shows automated scanners probing your endpoints, with an estimated %s%% exploit probability within 24 hours. Your enterprise buyers and compliance advisors demand an immediate response, yet halting feature delivery threatens Q2 milestones.

MARKET & COMPETITIVE PRESSURE: A rival in the %s category suffered a publicized data leak last month and lost 38%% of its pipeline overnight. Industry analysts are scrutinizing %s vendors for %s. Meanwhile, your sales team has three mid-market renewals scheduled this week that could stall if customers see unscheduled maintenance windows.

OPERATIONAL & FINANCIAL CONSTRAINTS: A full Emergency Security Sprint resolves the root dependency and earns CUSTOMER_TRUST, but costs more if your team carries unresolved technical debt from Turn 1. Deploying a WAF perimeter rule buys time at lower cost, yet leaves core token-signing exposed and degrades stability. Attempting a silent patch without customer disclosure risks severe BRAND_DAMAGE if researchers publish the advisory first. Deferring remediation invites regulatory fines, forensic audit costs, and heavy customer churn. Meanwhile, your board expects transparent incident governance without unnecessarily stalling revenue-critical renewals. Review your CTO exploitability telemetry, CFO penalty exposure, and CMO trust forecast together before committing your binding incident response.',
      v_arch_name, v_market_model, v_exploit_pct, v_arch_name, v_arch_name, v_key_risk
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', format('Rival %s vendor lost 38%% pipeline after recent breach; sector scrutiny elevated.', v_arch_name),
      'company_context', format('Zero-day auth flaw with %s%% 24h exploit probability.', v_exploit_pct),
      'external_pressure', 'Researcher disclosure clock + 3 pending renewals.',
      'timeline', '90-second incident command decision.',
      'key_metrics', jsonb_build_array(
        format('24h Exploit Probability: %s%%', v_exploit_pct),
        'Rival Breach Pipeline Loss: -38%',
        format('Primary Risk: %s', v_key_risk)
      )
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: Transparency versus speed is the core tension. Check with CTO on whether prior technical debt inflates the full sprint, CFO on breach fine exposure vs sprint cost, and CMO on how disclosure vs silent patching affects retention.',
      'options', jsonb_build_array(
        jsonb_build_object('id', 'SECURITY_SPRINT', 'label', 'Emergency Security Sprint', 'summary', 'Transparent root-cause fix; builds CUSTOMER_TRUST.'),
        jsonb_build_object('id', 'WAF_RULE', 'label', 'Deploy WAF Mitigation', 'summary', 'Perimeter filtering while keeping roadmap active.'),
        jsonb_build_object('id', 'SILENT_PATCH', 'label', 'Silent Rollout', 'summary', 'Patch quietly without customer advisory.'),
        jsonb_build_object('id', 'DEFER', 'label', 'Defer to Next Sprint', 'summary', 'Prioritize feature velocity over patching.')
      )
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CTO SECURITY AUDIT: Exploitability is %s%%. Emergency Security Sprint (+8%% stability) eliminates the CVE cleanly and unlocks CUSTOMER_TRUST (+35 users in Turns 4 & 6), but if TECH_DEBT_HIGH is active from Turn 1, refactoring legacy auth adds +45 EC and delays regression tests. WAF Mitigation (-14%% stability) blocks 70%% of payloads but leaves internal service-to-service tokens exposed. Silent Rollout (-12%% stability) skips staged canary checks. Deferring triggers -38%% stability collapse.', v_exploit_pct),
      'role_facts', jsonb_build_array(
        format('Exploitability: %s%%', v_exploit_pct),
        'Security Sprint: +8% stability + CUSTOMER_TRUST',
        'TECH_DEBT_HIGH Penalty: +45 EC surcharge on full sprint',
        'WAF Mitigation: -14% stability (30% residual exposure)'
      )
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CFO RISK ESTIMATE: Emergency Security Sprint costs %s EC base (or %s EC if TECH_DEBT_HIGH is active). WAF Mitigation costs %s EC and Silent Rollout costs 80 EC. An unmitigated breach under Defer triggers 310 EC in regulatory fines, forensic audits, and mandatory customer credits, plus REGULATORY_SCRUTINY.', v_cost1, v_cost1 + 45, v_cost2),
      'role_facts', jsonb_build_array(
        format('Sprint Base Cost: %s EC (+45 EC if TECH_DEBT_HIGH)', v_cost1),
        format('WAF Cost: %s EC | Silent Cost: 80 EC', v_cost2),
        'Defer Breach Fine: -310 EC + REGULATORY_SCRUTINY'
      )
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO TRUST ASSESSMENT: Transparently shipping the Security Sprint turns crisis into credibility (+60 %s). WAF Mitigation leaves cautious enterprise buyers stalled (-10 %s). Silent Rollout carries a high leak risk—researchers will publish the CVE anyway, causing -160 %s churn and BRAND_DAMAGE (-40 users in later turns). Deferring causes -220 %s.', v_unit_label, v_unit_label, v_unit_label, v_unit_label),
      'role_facts', jsonb_build_array(
        format('Transparent Sprint: +60 %s', v_unit_label),
        'Silent Rollout Leak Risk: -160 users + BRAND_DAMAGE',
        'Defer Impact: -220 users + BRAND_DAMAGE'
      )
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'SECURITY_SPRINT', jsonb_build_object('runway', -v_cost1, 'users', 60, 'stability', 8, 'equity', 0, 'new_modifier', 'CUSTOMER_TRUST', 'tech_debt_extra_cost', -45),
        'WAF_RULE', jsonb_build_object('runway', -v_cost2, 'users', -10, 'stability', -14, 'equity', 0),
        'SILENT_PATCH', jsonb_build_object('runway', -80, 'users', -160, 'stability', -12, 'equity', 0, 'new_modifier', 'BRAND_DAMAGE'),
        'DEFER', jsonb_build_object('runway', -310, 'users', -220, 'stability', -38, 'equity', 0, 'new_modifier', 'REGULATORY_SCRUTINY')
      )
    );

  ELSIF p_turn = 3 THEN
    v_params := jsonb_build_object('startup_archetype', v_arch_name, 'budget', 300);
    v_brief := format(
      'BOARD BUDGETING CASE: Your %s board has approved a strict 300 EC Q2 operating envelope across four competing departments: Infrastructure, Compliance, Growth, and Cash Reserve. Every EC allocated to one pillar reduces headroom in the others, and non-linear failure thresholds apply if critical floors are missed.

MARKET & COMPETITIVE PRESSURE: Sector cloud egress rates remain elevated, while enterprise procurement teams in %s now require verified compliance controls before signing annual contracts. At the same time, paid acquisition channels have softened slightly, creating an opportunity to capture %s—provided you do not over-extend past operational capacity.

OPERATIONAL & FINANCIAL CONSTRAINTS: Underfunding Infrastructure causes database saturation, degrades customer SLA compliance, and injects TECH_DEBT_HIGH into future quarters. Underfunding Compliance triggers regulatory penalties and REGULATORY_SCRUTINY that weigh down enterprise closing velocity. Failing to keep an adequate Cash Reserve triggers emergency working-capital fees, whereas disciplined Reserve allocation unlocks CASH_DISCIPLINE and lowers operating burn later. Over-allocating above 160 EC to Growth creates unscalable burn, onboarding bottlenecks, and stability drag across engineering support. Because each executive holds a different departmental floor or ceiling, locking a budget without cross-functional alignment almost guarantees avoidable penalties or missed acquisition upside.',
      v_arch_name, v_arch_name, v_unit_label
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', format('300 EC fixed Q2 budget for %s; compliance gates enterprise deals.', v_arch_name),
      'company_context', 'Non-linear penalties apply below Infra, Compliance, and Reserve floors.',
      'external_pressure', 'Over-allocating Growth (>160 EC) triggers burn & stability drag.',
      'timeline', '90-second board budget allocation (sum must equal 300 EC).',
      'key_metrics', jsonb_build_array(
        'Total Envelope: 300 EC',
        'Over-Growth Threshold: >160 EC incurs -50 EC / -10% stability',
        format('Target Metric: %s', v_unit_label)
      )
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: Combine CTO infra floor, CFO compliance and reserve floors, and CMO growth threshold to allocate 300 EC without triggering hidden non-linear penalties or over-expansion burn.',
      'budget', 300,
      'categories', jsonb_build_array('infra', 'compliance', 'growth', 'reserve')
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CTO CAPACITY PLAN: %s database shards require at least 100 EC in Infrastructure this quarter; below 100 EC causes saturation (-85 EC, -26%% stability, TECH_DEBT_HIGH). Allocating >= 120 EC builds INFRA_HEADROOM (+4%% stability).', v_arch_name),
      'role_facts', jsonb_build_array('Infra Floor: 100 EC (penalty: -85 EC, -26% stability)', 'Infra >= 120 EC: +4% stability + INFRA_HEADROOM')
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CFO COMPLIANCE & RESERVE MEMO: Compliance audit requires at least 80 EC (missing triggers -140 EC fine, -15% stability, and REGULATORY_SCRUTINY). Cash Reserve requires >= 40 EC (-55 EC, -8% stability if missed); >= 60 EC unlocks CASH_DISCIPLINE (+25 EC savings in Turn 6).',
      'role_facts', jsonb_build_array('Compliance Floor: 80 EC (fine: -140 EC, -15% stability)', 'Reserve Floor: 40 EC (>= 60 EC unlocks CASH_DISCIPLINE)')
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO GROWTH MODEL: Allocating >= 80 EC to Growth captures +210 %s, while < 40 EC stalls pipeline (-60 %s). Warning: dumping > 160 EC into Growth outpaces onboarding capacity, burning -50 EC and -10%% stability.', v_unit_label, v_unit_label),
      'role_facts', jsonb_build_array(format('Growth >= 80 EC: +210 %s', v_unit_label), 'Growth < 40 EC: -60 users | Growth > 160 EC: -50 EC, -10% stability')
    );

    v_rules := jsonb_build_object(
      'budget', 300,
      'categories', jsonb_build_array('infra', 'compliance', 'growth', 'reserve'),
      'floors', jsonb_build_object('infra', 100, 'compliance', 80, 'growth', 80, 'reserve', 40),
      'penalties', jsonb_build_object(
        'infra', jsonb_build_object('runway', -85, 'stability', -26, 'new_modifier', 'TECH_DEBT_HIGH'),
        'compliance', jsonb_build_object('runway', -140, 'stability', -15, 'new_modifier', 'REGULATORY_SCRUTINY'),
        'reserve', jsonb_build_object('runway', -55, 'stability', -8)
      ),
      'bonuses', jsonb_build_object('growth', jsonb_build_object('users', 210))
    );

  ELSIF p_turn = 4 THEN
    v_cost1 := 170 + (v_b1 % 31)::INTEGER; -- Partner net runway 170..200
    v_cost2 := 230 + (v_b2 % 31)::INTEGER; -- Dedicated pod net runway 230..260
    v_u1 := 125 + (v_b3 % 26)::INTEGER;
    v_u2 := 155 + (v_b4 % 26)::INTEGER;

    v_params := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'partner_runway', v_cost1,
      'pod_runway', v_cost2,
      'partner_users', v_u1,
      'pod_users', v_u2
    );

    v_brief := format(
      'ENTERPRISE NEGOTIATION CASE: A marquee enterprise buyer in %s wants to deploy your platform across its regional divisions, but demands custom %s integrations and a 99.95%% SLA within 48 hours. Closing this anchor logo would validate your %s model ahead of institutional fundraising.

MARKET & COMPETITIVE PRESSURE: Two competing startups are pitching the same buyer with discounted annual pilots. However, enterprise concentration cuts both ways: dedicating your core engineering pod to bespoke features risks starving your self-serve roadmap and creating ENTERPRISE_DEPENDENCY that drains support bandwidth in later turns.

OPERATIONAL & FINANCIAL CONSTRAINTS: Any active REGULATORY_SCRUTINY from earlier turns triggers a -50 EC compliance remediation fee during enterprise onboarding, while prior CUSTOMER_TRUST accelerates buyer sign-off and BRAND_DAMAGE slows conversion. Partnering via a third-party connector yields slightly lower upfront cash than a Dedicated Pod, but shields core stability and preserves roadmap agility. Offering a Standard SLA or declining entirely avoids technical distraction but forfeits anchor logo credibility and leaves presales costs unrecovered. Your CTO, CFO, and CMO each hold critical pieces of how prior modifiers alter this contract''s net return.',
      v_arch_name, v_arch_name, v_market_model
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', format('Marquee %s buyer evaluating 3 vendors; 48h SLA deadline.', v_arch_name),
      'company_context', 'Prior CUSTOMER_TRUST, BRAND_DAMAGE, TECH_DEBT_HIGH, and REGULATORY_SCRUTINY modify this deal.',
      'external_pressure', 'Bespoke engineering risks ENTERPRISE_DEPENDENCY.',
      'timeline', '90-second commercial negotiation decision.',
      'key_metrics', jsonb_build_array(
        format('Partner Integration Net: +%s EC', v_cost1),
        format('Dedicated Pod Net: +%s EC', v_cost2),
        'SLA Requirement: 99.95% uptime'
      )
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: Weigh immediate cash from Dedicated Pod against long-term ENTERPRISE_DEPENDENCY and stability drag, factoring in any active modifiers from Turns 1–3.',
      'options', jsonb_build_array(
        jsonb_build_object('id', 'DEDICATED_POD', 'label', 'Assign Dedicated Pod', 'summary', 'Max immediate cash; creates ENTERPRISE_DEPENDENCY.'),
        jsonb_build_object('id', 'PARTNER_INTEGRATION', 'label', 'Partner Integration', 'summary', 'Co-build via connector; protects core stability.'),
        jsonb_build_object('id', 'STANDARD_SLA', 'label', 'Offer Standard SLA', 'summary', 'Hold firm on standard terms; risk losing buyer.'),
        jsonb_build_object('id', 'DECLINE', 'label', 'Decline Deal', 'summary', 'Stay pure self-serve and avoid bespoke scope.')
      )
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CTO ARCHITECTURE NOTE: Assigning a Dedicated Pod pulls 60% of core reliability engineers off platform maintenance (-18% stability, plus -6% extra if TECH_DEBT_HIGH is active) and locks in ENTERPRISE_DEPENDENCY (-35 EC and -5% stability in Turns 6–7). Partner Integration (+2% stability, +4% extra if INFRA_HEADROOM is active) isolates custom logic in an external adapter.',
      'role_facts', jsonb_build_array('Dedicated Pod: -18% stability + ENTERPRISE_DEPENDENCY', 'Partner Integration: +2% stability (+4% with INFRA_HEADROOM)', 'TECH_DEBT_HIGH adds -6% stability penalty on Pod')
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CFO DEAL ECONOMICS: Dedicated Pod nets +%s EC this turn versus +%s EC for Partner Integration; Standard SLA loses -20 EC in legal review and Decline costs -60 EC in wasted presales. Note: if REGULATORY_SCRUTINY is active, enterprise due diligence deducts -50 EC regardless of path.', v_cost2, v_cost1),
      'role_facts', jsonb_build_array(format('Dedicated Pod: +%s EC', v_cost2), format('Partner Integration: +%s EC', v_cost1), 'REGULATORY_SCRUTINY penalty: -50 EC')
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO PIPELINE IMPACT: Dedicated Pod adds +%s %s and Partner Integration adds +%s %s. Standard SLA loses the deal (-50 %s). Prior CUSTOMER_TRUST adds +35 %s to closed deals, while BRAND_DAMAGE imposes a -40 %s drag.', v_u2, v_unit_label, v_u1, v_unit_label, v_unit_label, v_unit_label, v_unit_label),
      'role_facts', jsonb_build_array(format('Pod Growth: +%s | Partner Growth: +%s', v_u2, v_u1), 'CUSTOMER_TRUST: +35 users | BRAND_DAMAGE: -40 users')
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'DEDICATED_POD', jsonb_build_object('runway', v_cost2, 'users', v_u2, 'stability', -18, 'equity', 0, 'new_modifier', 'ENTERPRISE_DEPENDENCY'),
        'PARTNER_INTEGRATION', jsonb_build_object('runway', v_cost1, 'users', v_u1, 'stability', 2, 'equity', 0),
        'STANDARD_SLA', jsonb_build_object('runway', -20, 'users', -50, 'stability', 0, 'equity', 0),
        'DECLINE', jsonb_build_object('runway', -60, 'users', -30, 'stability', 4, 'equity', 0)
      )
    );

  ELSIF p_turn = 5 THEN
    v_cost1 := 75 + (v_b1 % 26)::INTEGER; -- Reject operating burn 75..100
    v_params := jsonb_build_object('startup_archetype', v_arch_name, 'reject_burn', v_cost1);

    v_brief := format(
      'FINANCING PRESSURE CASE: Venture capital markets have tightened sharply for %s startups this quarter. An opportunistic turnaround fund just delivered a 48-hour exploding term sheet: +340 EC emergency bridge cash, in exchange for 25%% founder equity, a 2x participating liquidation preference, and quarterly board veto rights.

MARKET & COMPETITIVE PRESSURE: Two peers in your cohort accepted predatory bridges last month and survived short-term, but their founders lost cap-table control and faced aggressive board-mandated cost cuts (INVESTOR_PRESSURE). Meanwhile, rejecting the bridge preserves 100%% of your current founder equity and signals capital discipline—provided your remaining runway can absorb this quarter''s operating burn without hitting zero.

OPERATIONAL & FINANCIAL CONSTRAINTS: Inspect your current Runway and Stability carefully with your CFO before deciding. Accepting guarantees immediate liquidity (+340 EC, +5%% stability) at severe equity dilution (-25%%) and future governance drag that increases operating overhead in Turn 6. Rejecting burns -%s EC this turn but earns +65 %s and unlocks CASH_DISCIPLINE (+25 EC savings in Turn 6). Remember that Round 1 Survival Valuation (VR1) weights both Runway and Founder Equity heavily, while hitting Runway <= 0 before Turn 8 causes immediate bankruptcy. Align on whether your current cash buffer can safely absorb rejection.',
      v_arch_name, v_cost1, v_unit_label
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', format('Tight VC climate for %s; exploding 48h bridge offer.', v_arch_name),
      'company_context', 'Compare current Runway against burn vs -25% equity dilution.',
      'external_pressure', '2x participating preference + INVESTOR_PRESSURE modifier.',
      'timeline', '90-second binding financing vote.',
      'key_metrics', jsonb_build_array(
        'Bridge Offer: +340 EC for -25% Founder Equity',
        format('Reject Operating Burn: -%s EC', v_cost1),
        'VR1 Weight: Founder Equity & Runway both impact final score'
      )
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: If Runway is dangerously low (< 250 EC), rejecting risks bankruptcy before Turn 8. If Runway is healthy, accepting destroys 25% equity and triggers INVESTOR_PRESSURE.',
      'choices', jsonb_build_array('ACCEPT', 'REJECT')
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CTO ASSESSMENT: Core platform architecture does not require an emergency hardware rewrite this turn. Accepting adds +5% minor operational cushion, while rejecting keeps engineering roadmap autonomy free of investor veto interference.',
      'role_facts', jsonb_build_array('No emergency infra rewrite needed', 'Accepting triggers INVESTOR_PRESSURE (-30 EC Turn 6 overhead)')
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CFO VALUATION IMPACT: Accepting injects +340 EC runway but slashes Founder Equity by 25 percentage points and adds INVESTOR_PRESSURE (-30 EC in Turn 6). Rejecting burns -%s EC now, but unlocks CASH_DISCIPLINE (+25 EC in Turn 6) and preserves full cap-table equity.', v_cost1),
      'role_facts', jsonb_build_array('Accept: +340 EC, -25% equity, INVESTOR_PRESSURE', format('Reject: -%s EC burn, 0%% dilution, CASH_DISCIPLINE', v_cost1))
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO MARKET SIGNAL: Rejecting predatory terms signals strong unit-economic confidence to enterprise prospects (+65 %s). Accepting carries neutral user impact but triggers board pressure to cut brand spend next turn.', v_unit_label),
      'role_facts', jsonb_build_array(format('Reject Signal: +65 %s', v_unit_label), 'Accept Signal: 0 users, governance drag')
    );

    v_rules := jsonb_build_object(
      'choices', jsonb_build_object(
        'ACCEPT', jsonb_build_object('runway', 340, 'users', 0, 'stability', 5, 'equity', -25, 'new_modifier', 'INVESTOR_PRESSURE'),
        'REJECT', jsonb_build_object('runway', -v_cost1, 'users', 65, 'stability', 0, 'equity', 0, 'new_modifier', 'CASH_DISCIPLINE')
      )
    );

  ELSIF p_turn = 6 THEN
    v_churn_pct := 14 + (v_b1 % 9)::INTEGER;
    v_params := jsonb_build_object('startup_archetype', v_arch_name, 'free_tier_churn_pct', v_churn_pct);

    v_brief := format(
      'MONETIZATION PIVOT CASE: Free-tier usage in your %s platform has grown rapidly, but free-to-paid conversion is stalling at %s%% while cloud compute costs rise. You must select a monetization architecture ahead of Round 1 finalization.

MARKET & COMPETITIVE PRESSURE: Competitors in %s are experimenting with hybrid usage-based pricing. Enterprise buyers favor predictable Usage-Based Tiers or Annual Prepay discounts, whereas a Hard Paywall risks immediate user backlash and BRAND_DAMAGE. Keeping the Free Tier indefinitely maximizes top-of-funnel reach but drains cash runway.

OPERATIONAL & FINANCIAL CONSTRAINTS: Active modifiers from earlier turns directly affect this quarter: CASH_DISCIPLINE reduces operating burn (+25 EC), while INVESTOR_PRESSURE (-30 EC) and ENTERPRISE_DEPENDENCY (-35 EC) increase overhead. BRAND_DAMAGE reduces organic user expansion by -40. Usage-Based Tiers align revenue with consumption and build CUSTOMER_TRUST at a modest -5%% telemetry stability cost. Annual Prepay maximizes immediate upfront cash (+195 EC) with zero stability drag, whereas Hard Paywall generates moderate cash at the cost of -210 user churn and BRAND_DAMAGE. Keeping the Free Tier drives top-of-funnel growth but burns -135 EC when runway preservation is critical.',
      v_arch_name, v_churn_pct, v_arch_name
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', format('Free-to-paid conversion at %s%%; compute costs climbing.', v_churn_pct),
      'company_context', 'Modifiers (CASH_DISCIPLINE, INVESTOR_PRESSURE, ENTERPRISE_DEPENDENCY, BRAND_DAMAGE) apply.',
      'external_pressure', 'Balance cash generation against user churn before Turn 8.',
      'timeline', '90-second monetization decision.',
      'key_metrics', jsonb_build_array(
        format('Conversion Rate: %s%%', v_churn_pct),
        'Usage Tiers: +135 EC, +110 users',
        'Annual Prepay: +195 EC, +40 users'
      )
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: Choose between maximum cash (Annual Prepay), balanced growth + monetization (Usage-Based Tiers), aggressive gating (Hard Paywall), or pure reach (Keep Free Tier).',
      'options', jsonb_build_array(
        jsonb_build_object('id', 'USAGE_TIERS', 'label', 'Usage-Based Tiers', 'summary', 'Align pricing with consumption; builds CUSTOMER_TRUST.'),
        jsonb_build_object('id', 'ANNUAL_DISCOUNT', 'label', 'Annual Prepay', 'summary', '20% discount for immediate upfront cash.'),
        jsonb_build_object('id', 'HARD_PAYWALL', 'label', 'Hard Paywall', 'summary', 'Require payment upfront; high churn risk.'),
        jsonb_build_object('id', 'KEEP_FREE', 'label', 'Keep Free Tier', 'summary', 'Maximize reach at heavy runway burn.')
      )
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CTO TELEMETRY NOTE: Usage-Based Tiers require live metering (-5% stability). Annual Prepay and Hard Paywall require minimal billing changes (0% and -6% stability). Note: ENTERPRISE_DEPENDENCY from Turn 4 adds -35 EC support cost this turn.',
      'role_facts', jsonb_build_array('Usage Tiers: -5% stability', 'Annual Prepay: 0% stability impact', 'ENTERPRISE_DEPENDENCY drag: -35 EC')
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CFO CASH PROJECTION: Annual Prepay generates +195 EC upfront; Usage-Based Tiers generate +135 EC; Hard Paywall yields +80 EC; Keep Free Tier burns -135 EC. Modifiers: CASH_DISCIPLINE adds +25 EC, INVESTOR_PRESSURE deducts -30 EC, ENTERPRISE_DEPENDENCY deducts -35 EC.',
      'role_facts', jsonb_build_array('Annual Prepay: +195 EC | Usage Tiers: +135 EC', 'Keep Free Tier: -135 EC burn', 'Modifiers: +25 EC (CASH_DISCIPLINE) / -30 EC (INVESTOR) / -35 EC (ENTERPRISE)')
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO CHURN FORECAST: Usage-Based Tiers grow +%s (+110) and unlock CUSTOMER_TRUST. Hard Paywall triggers severe backlash (-210 %s) and BRAND_DAMAGE. Annual Prepay adds +40 %s. Keep Free adds +120 %s. BRAND_DAMAGE deducts -40 %s.', v_unit_label, v_unit_label, v_unit_label, v_unit_label, v_unit_label),
      'role_facts', jsonb_build_array(format('Usage Tiers: +110 %s', v_unit_label), 'Hard Paywall: -210 users + BRAND_DAMAGE')
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'USAGE_TIERS', jsonb_build_object('runway', 135, 'users', 110, 'stability', -5, 'equity', 0, 'new_modifier', 'CUSTOMER_TRUST'),
        'ANNUAL_DISCOUNT', jsonb_build_object('runway', 195, 'users', 40, 'stability', 0, 'equity', 0),
        'HARD_PAYWALL', jsonb_build_object('runway', 80, 'users', -210, 'stability', -6, 'equity', 0, 'new_modifier', 'BRAND_DAMAGE'),
        'KEEP_FREE', jsonb_build_object('runway', -135, 'users', 120, 'stability', -5, 'equity', 0)
      )
    );

  ELSIF p_turn = 7 THEN
    v_params := jsonb_build_object('startup_archetype', v_arch_name, 'budget', 250);
    v_brief := format(
      'PRE-SCALE RESILIENCE CASE: Ahead of Turn 8''s Multiplayer Market Shock Auction, your %s venture must allocate exactly 250 EC across Infrastructure, Compliance, Growth, and Cash Reserve. This is your final operational preparation before the market shock hits.

MARKET & COMPETITIVE PRESSURE: Every finalist is preparing for the Top-15 distribution auction. Entering Turn 8 with weakened Stability or unresolved compliance exposure will limit your ability to absorb a 1.5x user surge, while entering with depleted Runway will cap your maximum auction bid.

OPERATIONAL & FINANCIAL CONSTRAINTS: Missing the Infrastructure floor causes -80 EC and -22%% stability; missing Compliance triggers -130 EC and -15%% stability; missing Reserve triggers -50 EC and -8%% stability. Active REGULATORY_SCRUTINY deducts -45 EC and ENTERPRISE_DEPENDENCY adds -5%% stability strain automatically this turn. Meanwhile, adequate Growth funding adds +160 active accounts right before Turn 8''s 1.5x auction multiplier, whereas underfunding Growth costs -40 accounts. Every single EC in your 250 EC envelope must be reconciled against your CTO, CFO, and CMO thresholds to avoid pre-auction fragility.',
      v_arch_name
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', '250 EC pre-auction resilience allocation.',
      'company_context', 'Protects Stability & Runway entering Turn 8 Auction.',
      'external_pressure', 'REGULATORY_SCRUTINY (-45 EC) and ENTERPRISE_DEPENDENCY (-5% stability) apply if active.',
      'timeline', '90-second allocation (sum must equal 250 EC).',
      'key_metrics', jsonb_build_array('Total Budget: 250 EC', 'Growth >= 50 EC: +160 users', 'Floors: Infra 90 | Compliance 60 | Reserve 50')
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: Combine CTO, CFO, and CMO floors to hit 250 EC cleanly without incurring pre-auction fines or stability collapse.',
      'budget', 250,
      'categories', jsonb_build_array('infra', 'compliance', 'growth', 'reserve')
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CTO READINESS FLOOR: Infrastructure needs at least 90 EC to absorb a 1.5x auction user surge; below 90 EC triggers -80 EC and -22% stability.',
      'role_facts', jsonb_build_array('Infra Floor: 90 EC (penalty: -80 EC, -22% stability)')
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CFO AUDIT & RESERVE FLOOR: Compliance requires >= 60 EC (missing triggers -130 EC fine, -15% stability). Reserve requires >= 50 EC (missing triggers -50 EC, -8% stability).',
      'role_facts', jsonb_build_array('Compliance Floor: 60 EC (-130 EC fine)', 'Reserve Floor: 50 EC (-50 EC fee)')
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO PRE-AUCTION LIFT: Growth spend >= 50 EC adds +160 %s ahead of Turn 8, amplifying the 1.5x auction multiplier; < 50 EC loses -40 %s.', v_unit_label, v_unit_label),
      'role_facts', jsonb_build_array(format('Growth >= 50 EC: +160 %s', v_unit_label), 'Growth < 50 EC: -40 users')
    );

    v_rules := jsonb_build_object(
      'budget', 250,
      'categories', jsonb_build_array('infra', 'compliance', 'growth', 'reserve'),
      'floors', jsonb_build_object('infra', 90, 'compliance', 60, 'growth', 50, 'reserve', 50),
      'penalties', jsonb_build_object(
        'infra', jsonb_build_object('runway', -80, 'stability', -22),
        'compliance', jsonb_build_object('runway', -130, 'stability', -15),
        'reserve', jsonb_build_object('runway', -50, 'stability', -8)
      ),
      'bonuses', jsonb_build_object('growth', jsonb_build_object('users', 160))
    );

  ELSE
    -- Turn 8: Multiplayer Market Shock Auction (DEC-018 preserved)
    v_params := jsonb_build_object('startup_archetype', v_arch_name, 'max_bid_ec', 500, 'top_k', 15);
    v_brief := format(
      'MARKET SHOCK AUCTION CASE: A major distribution partner in %s just exited the market, putting 15 exclusive enterprise/consumer distribution slots up for sealed-bid auction (0 to 500 EC). This is the final turn of The Founder''s Gauntlet before Round 1 Survival Valuation (VR1) and Top-L qualification are computed.

MARKET & COMPETITIVE PRESSURE: Every surviving team is bidding simultaneously with imperfect visibility into rivals'' remaining Runway. Top 15 bidders (broken by earliest submission timestamp on equal bids per DEC-018) pay 100%% of their bid and receive a 1.5x Active Users multiplier. Non-winners pay a 10%% bid commitment fee.

OPERATIONAL & FINANCIAL CONSTRAINTS: Overbidding your Runway risks post-auction insolvency (Runway <= 0 triggers bankruptcy and automatic elimination!). Underbidding forfeits the 1.5x user multiplier to competing ventures. Coordinate your exact bid ceiling with your CFO and CMO, keeping in mind that VR1 = (Runway * 0.4) + (Users * 0.6) + (Stability * 2.0) + (Equity * 3.0) and equal bids break ties by earliest lock timestamp (time_remaining_ms DESC). A disciplined, early-locked bid within your safe Runway margin maximizes your qualification odds without risking insolvency.',
      v_arch_name
    );

    v_shared_case := jsonb_build_object(
      'startup_archetype', v_arch_name,
      'case_summary', v_brief,
      'market_context', 'Sealed-bid Top-15 distribution auction (DEC-018: bid DESC, time_remaining_ms DESC).',
      'company_context', 'Winners pay 100% bid for 1.5x Active Users; non-winners pay 10% fee.',
      'external_pressure', 'Bankruptcy check runs immediately after Turn 8.',
      'timeline', '90-second sealed bid lock.',
      'key_metrics', jsonb_build_array('Bid Range: 0–500 EC', 'Winning Slots: Top 15', 'Winner Multiplier: 1.5x Active Users', 'Non-Winner Fee: 10% of bid')
    );

    v_ceo := jsonb_build_object(
      'brief', v_brief,
      'shared_case', v_shared_case,
      'role_intel', 'BOARD & STRATEGY BRIEF: Lock your bid early on equal amounts (time_remaining_ms breaks ties!) without risking Runway <= 0.',
      'max_bid_ec', 500
    );

    v_cto := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CTO CAPACITY CHECK: Platform stability is ready to absorb a 1.5x surge in %s if your bid wins Top 15, provided current stability stays above 0%%.', v_unit_label),
      'role_facts', jsonb_build_array('1.5x surge capacity verified')
    );

    v_cfo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', 'CFO BID CEILING: Winning deducts 100% of bid_ec; losing deducts 10%. Never bid >= your remaining Runway, as Runway <= 0 triggers immediate bankruptcy.',
      'role_facts', jsonb_build_array('Winner deduction: 100% of bid_ec', 'Loser deduction: 10% of bid_ec', 'Bankruptcy floor: Runway <= 0')
    );

    v_cmo := jsonb_build_object(
      'shared_case', v_shared_case,
      'clue', format('CMO VALUATION LEVERAGE: Winning Top 15 multiplies your Active %s by 1.5x right before VR1 = (Runway * 0.4) + (Users * 0.6) + (Stability * 2.0) + (Equity * 3.0).', v_unit_label),
      'role_facts', jsonb_build_array('Top-15 Reward: 1.5x Active Users', 'VR1 Users Weight: 0.6x per user')
    );

    v_rules := jsonb_build_object('max_bid_ec', 500, 'top_k', 15, 'winner_user_multiplier', 1.5, 'loser_fee_pct', 0.10);
  END IF;

  RETURN jsonb_build_object(
    'generation_version', p_version,
    'seed_reference', v_seed,
    'startup_archetype', v_arch_name,
    'resolved_parameters', v_params,
    'ceo_payload', v_ceo,
    'cto_payload', v_cto,
    'cfo_payload', v_cfo,
    'cmo_payload', v_cmo,
    'resolution_rules', v_rules
  );
END;
$$;

-- Update initialize_round_one_team_scenarios() to use R1_CASE_V2 and set r1_archetype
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

  SELECT COUNT(*)::INTEGER INTO v_before_count FROM public.r1_team_scenarios;

  FOR v_team IN
    SELECT id FROM public.teams WHERE status = 'ACTIVE_R1' ORDER BY id ASC
  LOOP
    v_teams_total := v_teams_total + 1;
    UPDATE public.teams
    SET r1_archetype = COALESCE(r1_archetype, public._resolve_r1_startup_archetype(id) ->> 'archetype')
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

-- Upgrade resolve_r1_turn() to apply compounding modifiers & produce rich debriefs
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
  v_mods TEXT[];
  v_applied TEXT[];
  v_new_mod TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT p.system_role INTO v_role FROM public.profiles p WHERE p.id = v_user_id AND p.is_active = TRUE;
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
      VALUES (v_team.id, p_turn, '{}'::jsonb, 0)
      RETURNING * INTO v_sub;
    END IF;

    SELECT ts.resolution_rules INTO v_team_rules
    FROM public.r1_team_scenarios ts
    WHERE ts.team_id = v_team.id AND ts.turn_number = p_turn;

    IF v_team_rules IS NULL THEN
      v_team_rules := v_scenario.resolution_rules;
    END IF;

    v_mods := COALESCE(v_team.r1_modifiers, ARRAY[]::TEXT[]);
    v_applied := ARRAY[]::TEXT[];
    v_new_mod := NULL;
    v_dr := 0; v_du := 0; v_ds := 0; v_de := 0;

    IF v_sub.ceo_locked_at IS NULL OR v_sub.cosigned_at IS NULL THEN
      v_dr := -150;
      v_du := 0;
      v_ds := -15;
      v_de := 0;
    ELSIF v_scenario.scenario_type = 'PLAYBOOK' THEN
      v_rule := v_team_rules -> 'options' -> (v_sub.decision_payload ->> 'option_id');
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, -150);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, -15);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
      v_new_mod := NULLIF(v_rule ->> 'new_modifier', '');

      IF p_turn = 2 AND (v_sub.decision_payload ->> 'option_id') = 'SECURITY_SPRINT' AND 'TECH_DEBT_HIGH' = ANY(v_mods) THEN
        v_dr := v_dr + COALESCE((v_rule ->> 'tech_debt_extra_cost')::NUMERIC, -45);
        v_applied := array_append(v_applied, 'TECH_DEBT_HIGH');
      END IF;

      IF p_turn = 4 THEN
        IF 'CUSTOMER_TRUST' = ANY(v_mods) AND v_du > 0 THEN
          v_du := v_du + 35;
          v_applied := array_append(v_applied, 'CUSTOMER_TRUST');
        END IF;
        IF 'BRAND_DAMAGE' = ANY(v_mods) THEN
          v_du := v_du - 40;
          v_applied := array_append(v_applied, 'BRAND_DAMAGE');
        END IF;
        IF 'REGULATORY_SCRUTINY' = ANY(v_mods) THEN
          v_dr := v_dr - 50;
          v_applied := array_append(v_applied, 'REGULATORY_SCRUTINY');
        END IF;
        IF 'TECH_DEBT_HIGH' = ANY(v_mods) AND (v_sub.decision_payload ->> 'option_id') = 'DEDICATED_POD' THEN
          v_ds := v_ds - 6;
          v_applied := array_append(v_applied, 'TECH_DEBT_HIGH');
        END IF;
        IF 'INFRA_HEADROOM' = ANY(v_mods) AND (v_sub.decision_payload ->> 'option_id') IN ('PARTNER_INTEGRATION', 'DEDICATED_POD') THEN
          v_ds := v_ds + 4;
          v_applied := array_append(v_applied, 'INFRA_HEADROOM');
        END IF;
      END IF;

      IF p_turn = 6 THEN
        IF 'CASH_DISCIPLINE' = ANY(v_mods) THEN
          v_dr := v_dr + 25;
          v_applied := array_append(v_applied, 'CASH_DISCIPLINE');
        END IF;
        IF 'INVESTOR_PRESSURE' = ANY(v_mods) THEN
          v_dr := v_dr - 30;
          v_applied := array_append(v_applied, 'INVESTOR_PRESSURE');
        END IF;
        IF 'ENTERPRISE_DEPENDENCY' = ANY(v_mods) THEN
          v_dr := v_dr - 35;
          v_applied := array_append(v_applied, 'ENTERPRISE_DEPENDENCY');
        END IF;
        IF 'BRAND_DAMAGE' = ANY(v_mods) THEN
          v_du := v_du - 40;
          v_applied := array_append(v_applied, 'BRAND_DAMAGE');
        END IF;
      END IF;

    ELSIF v_scenario.scenario_type = 'TERM_SHEET' THEN
      v_rule := v_team_rules -> 'choices' -> (v_sub.decision_payload ->> 'choice');
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, -150);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, -15);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
      v_new_mod := NULLIF(v_rule ->> 'new_modifier', '');

    ELSIF v_scenario.scenario_type = 'SLIDER' THEN
      FOR v_cat IN SELECT jsonb_array_elements_text(v_team_rules -> 'categories')
      LOOP
        v_alloc_val := COALESCE((v_sub.decision_payload -> 'allocations' ->> v_cat)::NUMERIC, 0);
        v_floor_val := COALESCE((v_team_rules -> 'floors' ->> v_cat)::NUMERIC, 0);
        IF v_cat = 'growth' THEN
          IF v_alloc_val >= v_floor_val THEN
            v_du := v_du + COALESCE((v_team_rules -> 'bonuses' -> 'growth' ->> 'users')::INTEGER, 0);
          ELSIF v_alloc_val < 40 THEN
            v_du := v_du - 60;
          END IF;
          IF p_turn = 3 AND v_alloc_val > 160 THEN
            v_dr := v_dr - 50;
            v_ds := v_ds - 10;
          END IF;
        ELSE
          IF v_alloc_val < v_floor_val THEN
            v_dr := v_dr + COALESCE((v_team_rules -> 'penalties' -> v_cat ->> 'runway')::NUMERIC, 0);
            v_ds := v_ds + COALESCE((v_team_rules -> 'penalties' -> v_cat ->> 'stability')::INTEGER, 0);
            IF v_new_mod IS NULL THEN
              v_new_mod := NULLIF(v_team_rules -> 'penalties' -> v_cat ->> 'new_modifier', '');
            END IF;
          ELSIF p_turn = 3 AND v_cat = 'infra' AND v_alloc_val >= 120 THEN
            v_ds := v_ds + 4;
            v_new_mod := COALESCE(v_new_mod, 'INFRA_HEADROOM');
          ELSIF p_turn = 3 AND v_cat = 'reserve' AND v_alloc_val >= 60 THEN
            v_new_mod := COALESCE(v_new_mod, 'CASH_DISCIPLINE');
          END IF;
        END IF;
      END LOOP;

      IF p_turn = 7 THEN
        IF 'REGULATORY_SCRUTINY' = ANY(v_mods) THEN
          v_dr := v_dr - 45;
          v_applied := array_append(v_applied, 'REGULATORY_SCRUTINY');
        END IF;
        IF 'ENTERPRISE_DEPENDENCY' = ANY(v_mods) THEN
          v_ds := v_ds - 5;
          v_applied := array_append(v_applied, 'ENTERPRISE_DEPENDENCY');
        END IF;
      END IF;

    ELSIF v_scenario.scenario_type = 'AUCTION' THEN
      v_bid := GREATEST(0, LEAST(COALESCE((v_sub.decision_payload ->> 'bid_ec')::NUMERIC, 0), v_team.r1_runway));
      IF v_team.id = ANY(v_winner_ids) THEN
        v_dr := -v_bid;
        v_du := ROUND(v_team.r1_users * (v_mult - 1.0))::INTEGER;
      ELSE
        v_dr := -ROUND(v_bid * v_loser_fee, 2);
        v_du := 0;
      END IF;
    END IF;

    IF v_new_mod IS NOT NULL AND NOT (v_new_mod = ANY(v_mods)) THEN
      v_mods := array_append(v_mods, v_new_mod);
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
      r1_stability = LEAST(100, r1_stability + v_ds),
      r1_equity = GREATEST(0, r1_equity + v_de),
      r1_modifiers = v_mods
    WHERE id = v_team.id;

    UPDATE public.r1_submissions
    SET
      outcome_deltas = v_deltas,
      applied_modifiers = v_applied,
      new_modifier = v_new_mod,
      resolved_at = NOW()
    WHERE id = v_sub.id;

    v_resolved_count := v_resolved_count + 1;
  END LOOP;

  RETURN jsonb_build_object(
    'turn', p_turn,
    'resolved_count', v_resolved_count,
    'skipped_count', v_skipped_count,
    'winner_count', COALESCE(array_length(v_winner_ids, 1), 0)
  );
END;
$$;

-- Update get_r1_turn_debrief() to include appliedModifiers & newModifier
CREATE OR REPLACE FUNCTION public.get_r1_turn_debrief(p_turn integer)
RETURNS jsonb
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

  IF v_profile.id IS NULL OR v_profile.system_role <> 'PARTICIPANT' THEN
    RAISE EXCEPTION 'NOT_PARTICIPANT' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.team_id IS NULL THEN
    RAISE EXCEPTION 'NOT_ONBOARDED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_sub
  FROM public.r1_submissions s
  WHERE s.team_id = v_profile.team_id AND s.turn_number = p_turn;

  IF NOT FOUND OR v_sub.resolved_at IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_team FROM public.teams WHERE id = v_profile.team_id;

  RETURN jsonb_build_object(
    'turnNumber', p_turn,
    'title', v_scenario.title,
    'scenarioType', v_scenario.scenario_type,
    'decisionPayload', v_sub.decision_payload,
    'outcomeDeltas', v_sub.outcome_deltas,
    'debriefSummary', v_scenario.debrief_summary,
    'appliedModifiers', COALESCE(to_jsonb(v_sub.applied_modifiers), '[]'::jsonb),
    'newModifier', v_sub.new_modifier,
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

-- Admin visibility into Round 1 team states, archetypes, and active modifiers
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
        'archetype', COALESCE(t.r1_archetype, public._resolve_r1_startup_archetype(t.id) ->> 'archetype'),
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
