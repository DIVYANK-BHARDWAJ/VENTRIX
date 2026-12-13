-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261213120000_r1_case_depth_and_bankruptcy_balance.sql
-- Phase: EWE-021R1 (Founder's Gauntlet Case Depth & Bankruptcy Balance)
--
-- Scope:
--   - Upgrade _generate_r1_team_scenario_payload() to produce 300-650 word
--     structured 6-section business cases across all 8 turns & 8 domains
--   - Upgrade CEO, CTO, CFO, CMO private payloads to 80-180 meaningful words
--     and 4 private facts per role per turn (including CEO role_facts)
--   - Tune consequence envelopes & cross-turn compounding modifiers
--     (bounded 3-5 active modifiers, mutual exclusions, non-dominant options)
--   - Upgrade resolve_r1_turn() & get_r1_turn_debrief() with structured
--     explainability (whatYouChose, whatHappened, whyItMattered, stateChanges,
--     strategicConsequence) without revealing hidden formulas
-- =============================================================================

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
  v_unit_label TEXT;
  v_market_model TEXT;
  v_key_risk TEXT;
  v_signal_labels JSONB;
  v_turn1_surge TEXT;
  v_seed TEXT;
  v_h1 BIGINT;
  v_h2 BIGINT;
  v_h3 BIGINT;
  v_h4 BIGINT;
  v_sig_list TEXT;
  v_shared_case JSONB;
  v_ceo JSONB;
  v_cto JSONB;
  v_cfo JSONB;
  v_cmo JSONB;
  v_resolved_params JSONB;
  v_rules JSONB;
  v_key_metrics JSONB;
  v_market_signals JSONB;
  v_uncertainties JSONB;
  v_brief TEXT;
  v_company_sit TEXT;
  v_market_upd TEXT;
  v_op_signals TEXT;
  v_comp_press TEXT;
  v_board_press TEXT;
  v_dec_req TEXT;

  -- Parameterized numbers per team+domain+turn
  v_cac INTEGER;
  v_arpu INTEGER;
  v_burn INTEGER;
  v_churn_bps INTEGER;
  v_mult NUMERIC;
  v_spot_spike INTEGER;
  v_exploit_pct INTEGER;
  v_contract_ec INTEGER;
  v_c1 INTEGER;
  v_c2 INTEGER;
  v_c3 INTEGER;
  v_u1 INTEGER;
  v_u2 INTEGER;
  v_u3 INTEGER;

  -- Role intel strings & facts
  v_ceo_intel TEXT;
  v_cto_intel TEXT;
  v_cfo_intel TEXT;
  v_cmo_intel TEXT;
  v_ceo_facts JSONB;
  v_cto_facts JSONB;
  v_cfo_facts JSONB;
  v_cmo_facts JSONB;
BEGIN
  SELECT t.domain INTO v_team_domain FROM public.teams t WHERE t.id = p_team_id;
  IF v_team_domain IS NULL OR BTRIM(v_team_domain) = '' THEN
    RAISE EXCEPTION 'TEAM_DOMAIN_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  v_profile := public._get_r1_domain_profile(v_team_domain);
  v_domain_label := v_profile ->> 'domain';
  v_domain_code := v_profile ->> 'domain_code';
  v_unit_label := v_profile ->> 'unit_label';
  v_market_model := v_profile ->> 'market_model';
  v_key_risk := v_profile ->> 'key_risk';
  v_signal_labels := v_profile -> 'signal_labels';
  v_turn1_surge := v_profile ->> 'turn1_surge';

  v_base := public._generate_r1_base_case_payload(p_team_id, p_turn, p_version);

  v_seed := md5(p_version || ':' || p_team_id::TEXT || ':' || v_domain_code || ':' || p_turn::TEXT);
  v_h1 := ABS(('x' || substr(v_seed, 1, 8))::bit(32)::INTEGER)::BIGINT;
  v_h2 := ABS(('x' || substr(v_seed, 9, 8))::bit(32)::INTEGER)::BIGINT;
  v_h3 := ABS(('x' || substr(v_seed, 17, 8))::bit(32)::INTEGER)::BIGINT;
  v_h4 := ABS(('x' || substr(v_seed, 25, 8))::bit(32)::INTEGER)::BIGINT;

  v_cac := 19 + (v_h1 % 14)::INTEGER;
  v_arpu := 44 + (v_h2 % 21)::INTEGER;
  v_burn := 95 + (v_h3 % 36)::INTEGER;
  v_churn_bps := 32 + (v_h4 % 24)::INTEGER;
  v_mult := ROUND((2.2 + ((v_h2 % 9) * 0.1))::NUMERIC, 1);
  v_spot_spike := 18 + (v_h3 % 19)::INTEGER;
  v_exploit_pct := 58 + (v_h1 % 27)::INTEGER;
  v_contract_ec := 165 + (v_h2 % 55)::INTEGER;

  v_sig_list := format(
    '%s (+%s%%), %s (%s index), %s (%s EC)',
    v_signal_labels ->> 0,
    12 + (v_h1 % 19)::INTEGER,
    v_signal_labels ->> 1,
    72 + (v_h2 % 23)::INTEGER,
    COALESCE(v_signal_labels ->> 2, 'Net Margin'),
    v_arpu
  );

  v_market_signals := jsonb_build_array(
    format('%s sector index shifted +%s%% over 72h', v_domain_label, 9 + (v_h1 % 15)::INTEGER),
    format('Benchmark CAC: %s EC vs %s EC ARPU', v_cac, v_arpu),
    format('Cloud & compliance cost pressure: +%s%%', v_spot_spike)
  );

  v_uncertainties := jsonb_build_array(
    format('Whether %s demand persists past the next 14-day cohort cycle', v_domain_label),
    format('Whether incumbent counter-pricing compresses gross margin by %s0 bps', 3 + (v_h3 % 5)::INTEGER)
  );

  -- Build turn-specific deep 6-section cases & 80-180w role intelligence
  IF p_turn = 1 THEN
    v_c1 := 160 + (v_h1 % 36)::INTEGER; -- 160..195
    v_c2 := 95 + (v_h2 % 24)::INTEGER;  -- 95..118
    v_c3 := 48 + (v_h3 % 20)::INTEGER;  -- 48..67
    v_u1 := 275 + (v_h2 % 55)::INTEGER; -- 275..329
    v_u2 := 185 + (v_h3 % 45)::INTEGER; -- 185..229
    v_u3 := 105 + (v_h4 % 35)::INTEGER; -- 105..139

    v_company_sit := format(
      'Your %s startup operates on %s with 500 active %s and 1,000 EC in treasury. Earlier this week, your team committed 40 EC to a launch campaign, and an unexpected tier-one industry mention just triggered a %sx %s. Peak regional load arrives in 90 seconds.',
      v_domain_label, v_market_model, v_unit_label, v_mult, v_turn1_surge
    );
    v_market_upd := format(
      'Sector telemetry across %s shows %s. Paid acquisition costs jumped %s%% this week to %s EC per account, while organic waitlist signups are converting at %s EC ARPU with a %s.%s%% monthly churn baseline.',
      v_domain_label, v_sig_list, 14 + (v_h1 % 11)::INTEGER, v_cac, v_arpu, v_churn_bps / 10, v_churn_bps % 10
    );
    v_op_signals := format(
      'Primary database connection pools sit at 91%% saturation, support ticket queues tripled in 4 hours, and cloud spot-instance pricing surged %s%% overnight. Baseline monthly burn is already %s EC before emergency provisioning.',
      v_spot_spike, v_burn
    );
    v_comp_press := format(
      'Two funded %s incumbents launched targeted migration rebates overnight to capture overflowing waitlist accounts. Any visible latency or onboarding failure will hand high-intent %s directly to rivals.',
      v_domain_label, v_unit_label
    );
    v_board_press := format(
      'Your lead seed investor expects decisive %s execution: protect %s without triggering reckless cash burn that jeopardizes Series A unit economics.',
      v_domain_label, v_key_risk
    );
    v_dec_req := 'Lock your launch-day infrastructure and capacity posture within 90 seconds, balancing immediate cash burn, conversion capture, and multi-turn technical debt.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Your board memo flags two competing truths: capturing organic %s today lowers blended CAC by 28%%, but over-spending above 180 EC on Day 1 leaves minimal buffer for Turn 2 security audits and Turn 3 growth budgets. Ask CTO whether Edge-Cache actually holds p99 latency below SLA for %s, ask CFO if spot-cloud surcharges make Auto-Scale net-negative until Month 4, and ask CMO how much conversion decays under throttled onboarding. Neither blind scaling nor cheap patching is universally safe.',
      v_domain_label, v_profile ->> 'ceo_focus', v_unit_label, v_domain_label
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Live cluster profiling under %sx load shows connection pooling saturating at 91%% and worker queues backing up 4.2x. Multi-Region Auto-Scale (+4%% stability) eliminates queueing and locks in INFRA_HEADROOM, saving 25 EC in Turn 2 and 35 EC in Turn 7. Edge-Cache Degradation (-6%% stability) sheds non-critical background jobs and caps queue depth cleanly. Emergency Quick Patch (-18%% stability) bypasses pooling and injects TECH_DEBT_HIGH, adding a 45 EC surcharge in Turn 2 and -10%% stability penalty on Turn 4 enterprise pods. Holding steady carries an 88%% cascading outage risk (-42%% stability).',
      v_domain_label, v_profile ->> 'cto_focus', v_mult
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s With spot cloud up %s%%, Multi-Region Auto-Scale requires %s EC upfront, Edge-Cache Degradation costs %s EC, and Quick Patch costs %s EC. However, an unmitigated outage under Hold Steady triggers 240 EC in SLA credits and emergency recovery fees. At %s EC ARPU and %s EC baseline burn, Auto-Scale pays back in 2.4 quarters only if Turn 2–3 cash stays above 550 EC; when spot spikes exceed 28%%, Edge-Cache preserves 65+ EC of critical liquidity while still capturing meaningful %s.',
      v_domain_label, v_profile ->> 'cfo_focus', v_spot_spike, v_c1, v_c2, v_c3, v_arpu, v_burn, v_unit_label
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Waitlist sentiment for %s is at an all-time high, and organic referrals are amplifying every successful signup. Full Auto-Scale captures +%s %s at zero paid CAC. Edge-Cache introduces a 3-second onboarding delay that trims funnel conversion by 32%%, yielding +%s %s without damaging brand trust. Quick Patch causes visible checkout and auth errors for 19%% of arrivals, capping net additions at +%s %s. A full outage destroys launch momentum (-120 %s) and pushes prospects straight to incumbent rebates.',
      v_domain_label, v_profile ->> 'cmo_focus', v_domain_label, v_u1, v_unit_label, v_u2, v_unit_label, v_u3, v_unit_label, v_unit_label
    );

    v_ceo_facts := jsonb_build_array(
      format('Board runway floor target: >550 EC entering Turn 3'),
      format('Organic CAC advantage: -28%% vs paid %s channels', v_domain_label),
      format('Key risk vector: %s', v_key_risk),
      'Turn 1 choices carry forward via INFRA_HEADROOM or TECH_DEBT_HIGH'
    );
    v_cto_facts := jsonb_build_array(
      format('DB saturation: 91%% at %sx load (4.2x queue lag)', v_mult),
      'Auto-Scale: +4% stability + INFRA_HEADROOM (-25 EC Turn 2)',
      'Edge-Cache: -6% stability, zero long-term tech debt',
      'Quick Patch: -18% stability + TECH_DEBT_HIGH (+45 EC Turn 2)'
    );
    v_cfo_facts := jsonb_build_array(
      format('Auto-Scale outlay: %s EC (spot spike +%s%%)', v_c1, v_spot_spike),
      format('Edge-Cache outlay: %s EC | Quick Patch: %s EC', v_c2, v_c3),
      format('Baseline ARPU: %s EC | Monthly burn: %s EC', v_arpu, v_burn),
      'Outage SLA liability: -240 EC under Hold Steady'
    );
    v_cmo_facts := jsonb_build_array(
      format('Auto-Scale capture: +%s %s', v_u1, v_unit_label),
      format('Edge-Cache capture: +%s %s (-32%% funnel speed)', v_u2, v_unit_label),
      format('Quick Patch capture: +%s %s (19%% auth errors)', v_u3, v_unit_label),
      format('Outage churn shock: -120 %s', v_unit_label)
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'AUTO_SCALE', jsonb_build_object('runway', -v_c1, 'users', v_u1, 'stability', 4, 'equity', 0, 'new_modifier', 'INFRA_HEADROOM'),
        'EDGE_CACHE', jsonb_build_object('runway', -v_c2, 'users', v_u2, 'stability', -6, 'equity', 0),
        'QUICK_PATCH', jsonb_build_object('runway', -v_c3, 'users', v_u3, 'stability', -18, 'equity', 0, 'new_modifier', 'TECH_DEBT_HIGH'),
        'DO_NOTHING', jsonb_build_object('runway', -240, 'users', -120, 'stability', -42, 'equity', 0, 'new_modifier', 'TECH_DEBT_HIGH')
      )
    );

  ELSIF p_turn = 2 THEN
    v_c1 := 135 + (v_h1 % 31)::INTEGER; -- 135..165
    v_c2 := 75 + (v_h2 % 26)::INTEGER;  -- 75..100

    v_company_sit := format(
      'Security researchers privately disclosed a zero-day authentication-token flaw in your %s stack (%s). Automated scanners are already probing your public endpoints, and engineering estimates a %s%% exploit probability within 24 hours.',
      v_domain_label, v_market_model, v_exploit_pct
    );
    v_market_upd := format(
      'Industry telemetry for %s shows %s. Last month, a rival vendor suffered a publicized breach and lost 38%% of its active pipeline overnight, triggering mandatory buyer security reviews across the category.',
      v_domain_label, v_sig_list
    );
    v_op_signals := format(
      'Audit logs confirm 14%% of active %s connect through legacy token paths. A full Security Sprint requires %s EC and a 45-minute maintenance window (plus +45 EC if your stack carries TECH_DEBT_HIGH), while a WAF Rule costs %s EC.',
      v_unit_label, v_c1, v_c2
    );
    v_comp_press := format(
      'Three mid-market renewals worth %s EC in annual contract value are scheduled this week. Competitors are circulating security comparison sheets highlighting %s.',
      v_contract_ec, v_key_risk
    );
    v_board_press := 'Your board audit committee warns that an unpatched breach triggers regulatory scrutiny and permanent brand damage, yet halting product velocity risks losing Q2 commercial milestones.';
    v_dec_req := 'Commit your security response within 90 seconds, weighing remediation cost, zero-day exploit probability, customer disclosure trust, and engineering debt.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Enterprise buyers in %s forgive scheduled maintenance far faster than silent cover-ups, provided downtime stays under 1 hour. However, if your team already burned heavy cash in Turn 1, a full %s EC Security Sprint plus potential TECH_DEBT_HIGH surcharge could push runway dangerously low before Turn 3 capital allocation. Verify with CTO whether WAF Rule actually closes the token vector or only delays exploitation, confirm exact surcharge exposure with CFO, and check renewal churn sensitivity with CMO.',
      v_domain_label, v_profile ->> 'ceo_focus', v_domain_label, v_c1
    );
    v_cto_intel := format(
      '%s CTO LENS: %s The token parser flaw affects core session validation. Full Security Sprint (+8%% stability) eliminates the exploit vector cleanly and earns CUSTOMER_TRUST_HIGH, though TECH_DEBT_HIGH adds 45 EC in refactoring overhead (INFRA_HEADROOM saves 20 EC). WAF Rule Mitigation (-14%% stability) blocks 70%% of automated probes without halting feature delivery, but leaves edge-case bypasses exposed. Silent Patch (-12%% stability) hides the disclosure and risks BRAND_DAMAGE if researchers publish. Deferring leaves an open exploit (-38%% stability, REGULATORY_SCRUTINY).',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_facts := jsonb_build_array(
      format('Security Sprint base cost: %s EC (+45 EC if TECH_DEBT_HIGH)', v_c1),
      format('WAF Rule cost: %s EC | Silent Patch: 85 EC', v_c2),
      format('At-risk renewal pipeline: %s EC ACV', v_contract_ec),
      'Unpatched breach / Deferral liability: -310 EC fines & churn'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s Full Security Sprint costs %s EC base (or %s EC with TECH_DEBT_HIGH, %s EC with INFRA_HEADROOM). WAF Rule costs %s EC and preserves near-term cash, while Silent Patch drains 85 EC in quiet incident response. Deferring exposes the company to 310 EC in breach restitution, legal counsel, and lost %s renewals. Weigh whether your post-Turn-1 runway can absorb %s+ EC while still funding Turn 3 minimum infrastructure floors.',
      v_domain_label, v_profile ->> 'cfo_focus', v_c1, v_c1 + 45, GREATEST(80, v_c1 - 20), v_c2, v_contract_ec, v_c1
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Transparent security communication during a Security Sprint actually improves enterprise trust (+60 %s) and unlocks CUSTOMER_TRUST_HIGH for Turn 4–6 deals. WAF Rule creates minor friction (-15 %s) as legitimate power users hit false-positive blocks. Silent Patch triggers severe trust backlash (-165 %s and BRAND_DAMAGE) when enterprise security teams detect unannounced token rotations. Deferring causes -225 %s in immediate churn.',
      v_domain_label, v_profile ->> 'cmo_focus', v_unit_label, v_unit_label, v_unit_label, v_unit_label
    );

    v_ceo_facts := jsonb_build_array(
      format('Exploit probability within 24h: %s%%', v_exploit_pct),
      format('Scheduled renewals at stake: %s EC ACV', v_contract_ec),
      'Transparent Sprint builds CUSTOMER_TRUST_HIGH for Turn 4',
      'Deferral or breach risks REGULATORY_SCRUTINY'
    );
    v_cto_facts := jsonb_build_array(
      '14% of active accounts use vulnerable legacy token path',
      'Security Sprint: +8% stability, closes root cause cleanly',
      'WAF Rule: -14% stability, blocks ~70% of automated probes',
      'Defer: -38% stability + REGULATORY_SCRUTINY'
    );
    v_cmo_facts := jsonb_build_array(
      format('Security Sprint trust lift: +60 %s', v_unit_label),
      format('WAF Rule friction: -15 %s', v_unit_label),
      format('Silent Patch backlash: -165 %s + BRAND_DAMAGE', v_unit_label),
      format('Defer breach churn: -225 %s', v_unit_label)
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'SECURITY_SPRINT', jsonb_build_object('runway', -v_c1, 'users', 60, 'stability', 8, 'equity', 0, 'new_modifier', 'CUSTOMER_TRUST_HIGH', 'tech_debt_extra_cost', -45, 'infra_headroom_bonus', 20),
        'WAF_RULE', jsonb_build_object('runway', -v_c2, 'users', -15, 'stability', -14, 'equity', 0, 'new_modifier', 'CUSTOMER_TRUST_LOW'),
        'SILENT_PATCH', jsonb_build_object('runway', -85, 'users', -165, 'stability', -12, 'equity', 0, 'new_modifier', 'BRAND_DAMAGE'),
        'DEFER', jsonb_build_object('runway', -310, 'users', -225, 'stability', -38, 'equity', 0, 'new_modifier', 'REGULATORY_SCRUTINY')
      )
    );

  ELSIF p_turn = 3 THEN
    v_company_sit := format(
      'Following launch and security stabilization, your %s startup must lock Q2 capital allocation across Growth, Infrastructure, and Cash Reserve. Total discretionary budget is capped at 300 EC for the quarter.',
      v_domain_label
    );
    v_market_upd := format(
      'Sector benchmarks for %s show %s. Paid acquisition efficiency is softening (%s EC CAC vs %s EC ARPU), meaning brute-force ad spend without infrastructure readiness yields diminishing returns.',
      v_domain_label, v_sig_list, v_cac, v_arpu
    );
    v_op_signals := format(
      'Engineering flags that infrastructure under-investment below minimum reliability thresholds risks cascading latency, while zero cash reserve leaves no buffer against %s EC monthly burn or Turn 4–7 shocks.',
      v_burn
    );
    v_comp_press := format(
      'Rivals in %s are aggressively discounting annual plans to lock in market share before Q3. Starving Growth completely forfeits category mindshare.',
      v_domain_label
    );
    v_board_press := 'Your board demands non-linear capital discipline: extreme single-bucket allocations (>160 EC in Growth) or starving Infrastructure/Reserve will trigger governance penalties.';
    v_dec_req := 'Allocate up to 300 EC across Growth, Infrastructure, and Reserve within 90 seconds.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Board budgeting in %s rewards balanced resilience over reckless growth-at-all-costs. Pushing Growth above 160 EC overheats support and injects TECH_DEBT_HIGH, whereas meeting both Infrastructure and Reserve floors builds durable compounding advantages (INFRA_HEADROOM or CASH_DISCIPLINE) for Turns 4–7. Coordinate exact floor thresholds with CTO, CFO, and CMO before locking.',
      v_domain_label, v_profile ->> 'ceo_focus', v_domain_label
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Production load modeling shows Infrastructure requires at least 90 EC to avoid reliability degradation (-10%% stability, -40 EC emergency patching). Allocating 120+ EC to Infrastructure builds INFRA_HEADROOM (+4%% stability), insulating Turn 4 enterprise integrations and Turn 7 scaling.',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s Treasury covenants require at least 50 EC in Cash Reserve; dropping below 50 EC triggers -70 EC in bridge-credit fees and INVESTOR_CONFIDENCE_LOW. Allocating 70+ EC to Reserve earns CASH_DISCIPLINE (+35 EC operational efficiency in Turn 6). Overspending Growth >160 EC burns -65 EC in wasted CAC.',
      v_domain_label, v_profile ->> 'cfo_focus'
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Growth spend above 80 EC unlocks +145 %s and GROWTH_MOMENTUM, whereas starving Growth below 40 EC causes -65 %s in organic share loss. Because sector CAC is %s EC, dumping >160 EC into Growth hits severe channel saturation without improving net conversion.',
      v_domain_label, v_profile ->> 'cmo_focus', v_unit_label, v_unit_label, v_cac
    );

    v_ceo_facts := jsonb_build_array(
      'Total Q2 capital envelope: 300 EC across 3 buckets',
      'Extreme Growth (>160 EC) triggers overheating penalty',
      'Balanced allocation unlocks durable strategic modifiers',
      format('Baseline burn: %s EC/month', v_burn)
    );
    v_cto_facts := jsonb_build_array(
      'Infra floor: 90 EC (below floor: -10% stability, -40 EC)',
      'Infra >= 120 EC: +4% stability + INFRA_HEADROOM',
      'Over-growth (>160 EC): -12% stability + TECH_DEBT_HIGH',
      'Turn 4 enterprise SLAs depend on Q2 infra headroom'
    );
    v_cfo_facts := jsonb_build_array(
      'Reserve floor: 50 EC (below floor: -70 EC, INVESTOR_CONFIDENCE_LOW)',
      'Reserve >= 70 EC: earns CASH_DISCIPLINE (+35 EC Turn 6)',
      'Over-growth (>160 EC): -65 EC wasted CAC burn',
      format('Target ARPU/CAC ratio: %s / %s EC', v_arpu, v_cac)
    );
    v_cmo_facts := jsonb_build_array(
      format('Growth >= 80 EC: +145 %s + GROWTH_MOMENTUM', v_unit_label),
      format('Growth < 40 EC: -65 %s organic share loss', v_unit_label),
      format('Channel saturation ceiling: 160 EC at %s EC CAC', v_cac),
      'Competitor discounting pressures mid-funnel conversion'
    );

    v_rules := COALESCE(v_base -> 'resolution_rules', '{}'::JSONB);

  ELSIF p_turn = 4 THEN
    v_c1 := 115 + (v_h1 % 31)::INTEGER; -- Partner integration runway
    v_c2 := 175 + (v_h2 % 41)::INTEGER; -- Dedicated pod runway
    v_u1 := 145 + (v_h2 % 35)::INTEGER;
    v_u2 := 215 + (v_h3 % 45)::INTEGER;

    v_company_sit := format(
      'A marquee enterprise anchor buyer in %s offered a flagship contract worth %s EC in upfront revenue, but demands custom dedicated deployment pods, 99.95%% SLA penalties, and a 30-day implementation deadline.',
      v_domain_label, v_c2
    );
    v_market_upd := format(
      'Market signals for %s show %s. Winning a marquee logo boosts category credibility, yet bespoke enterprise commitments routinely derail product roadmaps for early-stage teams.',
      v_domain_label, v_sig_list
    );
    v_op_signals := format(
      'Dedicated Pods consume 65%% of engineering bandwidth and impose severe stability strain if your stack carries TECH_DEBT_HIGH. A scoped Partner Integration yields %s EC with lower operational drag.',
      v_c1
    );
    v_comp_press := 'Two rivals are pitching the same anchor buyer with discounted multi-year terms. Walking away preserves roadmap focus but may signal enterprise unreadiness.';
    v_board_press := format(
      'Investors warn against customer concentration (>35%% revenue from one buyer) and uncompensated %s SLA risk.',
      v_key_risk
    );
    v_dec_req := 'Choose your enterprise contract posture within 90 seconds.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Signing the full Dedicated Pod brings %s EC upfront, but locks you into ENTERPRISE_DEPENDENCY (-45 EC Turn 6 drag and -8%% Turn 7 stability). If your team already carries TECH_DEBT_HIGH, Dedicated Pod triggers SLA penalties. Partner Integration (+%s EC) preserves product focus when infra is healthy, while Standard SLA or Declining protects stability when runway is already secure.',
      v_domain_label, v_profile ->> 'ceo_focus', v_c2, v_c1
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Dedicated Pod strips 65%% of core engineering (-18%% stability, plus an extra -10%% stability and -40 EC SLA breach if TECH_DEBT_HIGH is active). Partner Integration leverages existing APIs (+2%% stability, +4%% extra if INFRA_HEADROOM is active). Declining frees sprint capacity (+4%% stability) to pay down debt.',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s Dedicated Pod pays %s EC upfront but creates ENTERPRISE_DEPENDENCY (-45 EC recurring customization cost in Turn 6) and -65 EC if REGULATORY_SCRUTINY is active. Partner Integration nets %s EC cleanly. Standard SLA loses -35 EC in sales cycles; Declining loses -65 EC in sunk pursuit costs.',
      v_domain_label, v_profile ->> 'cfo_focus', v_c2, v_c1
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Dedicated Pod adds +%s %s and Partner Integration adds +%s %s (amplified +45 if CUSTOMER_TRUST_HIGH is active, or -50 if BRAND_DAMAGE is active). Standard SLA loses -45 %s to faster rivals; Declining loses -30 %s in enterprise pipeline momentum.',
      v_domain_label, v_profile ->> 'cmo_focus', v_u2, v_unit_label, v_u1, v_unit_label, v_unit_label, v_unit_label
    );

    v_ceo_facts := jsonb_build_array(
      format('Dedicated Pod revenue: +%s EC (creates ENTERPRISE_DEPENDENCY)', v_c2),
      format('Partner Integration revenue: +%s EC (balanced risk)', v_c1),
      'CUSTOMER_TRUST_HIGH adds +45 accounts on enterprise deals',
      'REGULATORY_SCRUTINY deducts -65 EC compliance overhead'
    );
    v_cto_facts := jsonb_build_array(
      'Dedicated Pod: -18% stability (-28% & -40 EC if TECH_DEBT_HIGH)',
      'Partner Integration: +2% stability (+6% if INFRA_HEADROOM)',
      'Standard SLA: 0% stability | Decline: +4% stability',
      '65% engineering diversion under Dedicated Pod'
    );
    v_cfo_facts := jsonb_build_array(
      format('Dedicated Pod: +%s EC upfront, -45 EC Turn 6 drag', v_c2),
      format('Partner Integration: +%s EC net margin', v_c1),
      'Standard SLA: -35 EC | Decline: -65 EC sunk pursuit',
      'Customer concentration risk: >35% single-buyer exposure'
    );
    v_cmo_facts := jsonb_build_array(
      format('Dedicated Pod growth: +%s %s', v_u2, v_unit_label),
      format('Partner Integration growth: +%s %s', v_u1, v_unit_label),
      'BRAND_DAMAGE penalizes enterprise conversion by -50 accounts',
      'Standard SLA: -45 accounts | Decline: -30 accounts'
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'DEDICATED_POD', jsonb_build_object('runway', v_c2, 'users', v_u2, 'stability', -18, 'equity', 0, 'new_modifier', 'ENTERPRISE_DEPENDENCY'),
        'PARTNER_INTEGRATION', jsonb_build_object('runway', v_c1, 'users', v_u1, 'stability', 2, 'equity', 0),
        'STANDARD_SLA', jsonb_build_object('runway', -35, 'users', -45, 'stability', 0, 'equity', 0, 'new_modifier', 'CASH_DISCIPLINE'),
        'DECLINE', jsonb_build_object('runway', -65, 'users', -30, 'stability', 4, 'equity', 0)
      )
    );

  ELSIF p_turn = 5 THEN
    v_c1 := 270 + (v_h1 % 61)::INTEGER; -- Emergency bridge EC: 270..330

    v_company_sit := format(
      'Mid-simulation capital markets tightened across %s. A crossover fund offered an emergency %s EC bridge term sheet at 16%% founder dilution (20%% if INVESTOR_CONFIDENCE_LOW or BRAND_DAMAGE is active), with a 1.5x participating liquidation preference.',
      v_domain_label, v_c1
    );
    v_market_upd := format(
      'Venture funding telemetry for %s reflects %s. Down-round bridges are clearing 35%% slower than last quarter, while un-funded peers with <450 EC runway face distressed acqui-hires.',
      v_domain_label, v_sig_list
    );
    v_op_signals := format(
      'Your baseline burn is %s EC/month, and Turn 6–8 resilience + auction maneuvers will test liquidity. Accepting locks in survival capital at steep equity cost; rejecting preserves ownership but risks a liquidity crunch.',
      v_burn
    );
    v_comp_press := 'Competitors with fresh dry powder are bidding up talent and paid channels ahead of Turn 6 monetization shifts.';
    v_board_press := 'Existing angels are split: dilution-sensitive founders want to reject predatory preferences, while risk-averse directors warn against running thin into Turn 7.';
    v_dec_req := 'Choose ACCEPT or REJECT on the emergency term sheet within 90 seconds.';

    v_ceo_intel := format(
      '%s CEO LENS: %s This is a pure survival-versus-ownership dilemma. If your team enters Turn 5 with <500 EC runway or heavy negative modifiers, accepting +%s EC rescues solvency for Turns 6–8. If your runway is already strong (>=520 EC) and stability >=75%%, rejecting preserves 16–20%% founder equity (which boosts VR1 materially) and earns INVESTOR_CONFIDENCE_HIGH.',
      v_domain_label, v_profile ->> 'ceo_focus', v_c1
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Accepting the bridge funds Turn 7 resilience hardening (+4%% stability) without forced headcount freezes. Rejecting forces a lean engineering posture (-6%% stability, or -18%% if runway drops into crisis mode) and delays non-critical infra upgrades.',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s ACCEPT injects +%s EC immediately at -16%% equity (-20%% equity if INVESTOR_CONFIDENCE_LOW or BRAND_DAMAGE is active). REJECT costs 0%% equity and earns INVESTOR_CONFIDENCE_HIGH if runway >= 500 EC, but triggers -140 EC emergency credit-line drag if runway < 500 EC.',
      v_domain_label, v_profile ->> 'cfo_focus', v_c1
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Announcing fresh %s backing reassures enterprise prospects (+45 %s) and strengthens RFP win rates against funded rivals. Rejecting keeps brand independence intact (+0 %s) unless runway distress triggers visible feature freezes (-75 %s).',
      v_domain_label, v_profile ->> 'cmo_focus', v_domain_label, v_unit_label, v_unit_label, v_unit_label
    );

    v_ceo_facts := jsonb_build_array(
      format('Bridge capital: +%s EC vs -16%% equity (-20%% if impaired)', v_c1),
      'VR1 rewards both Survival Valuation and Founder Equity',
      'Healthy teams (>=500 EC) can reject and gain INVESTOR_CONFIDENCE_HIGH',
      'Distressed teams (<500 EC) face -140 EC crunch on REJECT'
    );
    v_cto_facts := jsonb_build_array(
      'ACCEPT: +4% stability, protects Turn 7 engineering capacity',
      'REJECT (healthy): -4% stability lean sprint mode',
      'REJECT (distressed <500 EC): -18% stability freeze',
      '1.5x liquidation preference does not reduce VR1 directly'
    );
    v_cfo_facts := jsonb_build_array(
      format('Cash injection: +%s EC on ACCEPT', v_c1),
      'Base dilution: -16% equity (-20% with negative confidence/brand)',
      'REJECT threshold: 500 EC runway solvency boundary',
      format('Current burn exposure: %s EC/month', v_burn)
    );
    v_cmo_facts := jsonb_build_array(
      format('ACCEPT PR lift: +45 %s enterprise confidence', v_unit_label),
      format('REJECT distressed churn: -75 %s if runway < 500 EC', v_unit_label),
      'Competitors using funding announcements to win RFPs',
      'Customer trust hinges on visible roadmap continuity'
    );

    v_rules := jsonb_build_object(
      'choices', jsonb_build_object(
        'ACCEPT', jsonb_build_object('runway', v_c1, 'users', 45, 'stability', 4, 'equity', -16, 'new_modifier', 'INVESTOR_CONFIDENCE_LOW'),
        'REJECT', jsonb_build_object('runway', 0, 'users', 0, 'stability', -4, 'equity', 0, 'new_modifier', 'INVESTOR_CONFIDENCE_HIGH', 'distressed_runway_threshold', 500, 'distressed_runway_penalty', -140, 'distressed_users_penalty', -75, 'distressed_stability_penalty', -14)
      )
    );

  ELSIF p_turn = 6 THEN
    v_company_sit := format(
      'Your %s product must transition from beta pricing to sustainable unit economics. Customers are pushing back on sudden tier changes while investors demand proof of gross-margin expansion.',
      v_domain_label
    );
    v_market_upd := format(
      'Monetization signals in %s show %s. Average revenue per account sits at %s EC against %s EC CAC, and rivals are testing usage-metered vs annual lock-in pricing.',
      v_domain_label, v_sig_list, v_arpu, v_cac
    );
    v_op_signals := format(
      'Gross margin is sensitive to %s. Prior modifiers (CASH_DISCIPLINE, ENTERPRISE_DEPENDENCY, BRAND_DAMAGE, GROWTH_MOMENTUM) will directly amplify or penalize your pricing move.',
      v_key_risk
    );
    v_comp_press := 'A low-cost challenger launched a free tier targeting your price-sensitive accounts, while enterprise buyers demand predictable annual billing.';
    v_board_press := 'Your board insists that higher prices without value alignment will spike churn, whereas keeping everything free destroys runway.';
    v_dec_req := 'Select your monetization pivot within 90 seconds.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Usage Tiers balance margin and retention when trust is intact, while Annual Discounts front-load cash (+205 EC) at lower user growth—ideal if runway is tight. Hard Paywall destroys user volume (-220 accounts) and damages brand, while Keep Free bleeds -150 EC cash.',
      v_domain_label, v_profile ->> 'ceo_focus'
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Usage Tiers require metering instrumentation (-5%% stability). Annual Discounts require minimal billing code (0%% stability). Hard Paywall triggers support & cancellation spikes (-8%% stability). Keep Free strains free-tier compute (-6%% stability).',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s Usage Tiers yield +140 EC (+35 EC if CASH_DISCIPLINE, -45 EC if ENTERPRISE_DEPENDENCY). Annual Discounts yield +205 EC upfront cash. Hard Paywall nets +75 EC short-term while shrinking LTV. Keep Free burns -150 EC.',
      v_domain_label, v_profile ->> 'cfo_focus'
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Usage Tiers add +110 %s (+45 if GROWTH_MOMENTUM, -50 if BRAND_DAMAGE) and build CUSTOMER_TRUST_HIGH. Annual Discounts add +40 %s. Hard Paywall triggers -220 %s backlash and BRAND_DAMAGE. Keep Free adds +125 %s without revenue.',
      v_domain_label, v_profile ->> 'cmo_focus', v_unit_label, v_unit_label, v_unit_label, v_unit_label
    );

    v_ceo_facts := jsonb_build_array(
      'Usage Tiers: balanced +140 EC, +110 accounts, CUSTOMER_TRUST_HIGH',
      'Annual Discount: +205 EC upfront cash, +40 accounts, 0% stability',
      'Hard Paywall: +75 EC, -220 accounts, BRAND_DAMAGE',
      'Keep Free: -150 EC burn, +125 accounts'
    );
    v_cto_facts := jsonb_build_array(
      'Usage metering rollout: -5% stability overhead',
      'Annual billing switch: 0% stability impact',
      'Hard Paywall cancellation surge: -8% stability',
      'Free-tier compute abuse: -6% stability'
    );
    v_cfo_facts := jsonb_build_array(
      'CASH_DISCIPLINE adds +35 EC pricing efficiency',
      'ENTERPRISE_DEPENDENCY deducts -45 EC custom billing drag',
      format('Current ARPU: %s EC | Sector CAC: %s EC', v_arpu, v_cac),
      'Keep Free accelerates runway depletion (-150 EC)'
    );
    v_cmo_facts := jsonb_build_array(
      'GROWTH_MOMENTUM adds +45 accounts on Usage Tiers',
      'BRAND_DAMAGE deducts -50 accounts on monetization',
      'Hard Paywall triggers -220 account churn wave',
      'Annual lock-in reduces Q3 churn volatility'
    );

    v_rules := jsonb_build_object(
      'options', jsonb_build_object(
        'USAGE_TIERS', jsonb_build_object('runway', 140, 'users', 110, 'stability', -5, 'equity', 0, 'new_modifier', 'CUSTOMER_TRUST_HIGH'),
        'ANNUAL_DISCOUNT', jsonb_build_object('runway', 205, 'users', 40, 'stability', 0, 'equity', 0),
        'HARD_PAYWALL', jsonb_build_object('runway', 75, 'users', -220, 'stability', -8, 'equity', 0, 'new_modifier', 'BRAND_DAMAGE'),
        'KEEP_FREE', jsonb_build_object('runway', -150, 'users', 125, 'stability', -6, 'equity', 0)
      )
    );

  ELSIF p_turn = 7 THEN
    v_company_sit := format(
      'Pre-scale readiness audit for %s: before entering the Turn 8 Market Shock Auction, your team must allocate 250 EC across Redundancy, Observability, and Cash Reserve to harden against accumulated operational debt.',
      v_domain_label
    );
    v_market_upd := format(
      'Market signals for %s show %s. Teams carrying unresolved TECH_DEBT_HIGH, REGULATORY_SCRUTINY, BRAND_DAMAGE, or ENTERPRISE_DEPENDENCY face compounding audit penalties in this turn.',
      v_domain_label, v_sig_list
    );
    v_op_signals := 'Under-allocating Redundancy (<90 EC) or Observability (<60 EC) triggers severe resilience failures, while keeping Reserve (>=60 EC) preserves crucial bidding ammunition for Turn 8.';
    v_comp_press := 'The Turn 8 Market Shock Auction will award a 1.5x active-user multiplier to the top 15 bidders, making Turn 7 cash preservation and stability survival both critical.';
    v_board_press := 'Your board warns that teams entering Turn 8 below 20% stability or 150 EC runway face imminent bankruptcy.';
    v_dec_req := 'Allocate up to 250 EC across Redundancy, Observability, and Reserve within 90 seconds.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Turn 7 is the compounding reckoning turn. Accumulated TECH_DEBT_HIGH, REGULATORY_SCRUTINY, and ENTERPRISE_DEPENDENCY directly tax your runway and stability here, while INFRA_HEADROOM cushions the blow. Hit minimum Redundancy and Observability floors without wasting cash you need for Turn 8.',
      v_domain_label, v_profile ->> 'ceo_focus'
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Redundancy below 90 EC triggers -16%% stability and -80 EC failover loss. Observability below 60 EC adds -10%% stability. TECH_DEBT_HIGH adds -85 EC and -12%% stability remediation drag; INFRA_HEADROOM offsets +35 EC and +6%% stability.',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s Keep at least 60 EC in Reserve so you enter the Turn 8 auction with dry powder. REGULATORY_SCRUTINY deducts -60 EC audit fees, and TECH_DEBT_HIGH deducts -85 EC emergency refactoring—avoid starving your cash buffer.',
      v_domain_label, v_profile ->> 'cfo_focus'
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s BRAND_DAMAGE or CUSTOMER_TRUST_LOW triggers -50 %s pre-auction churn, shrinking the base your Turn 8 multiplier scales. Passing Turn 7 with >70%% stability preserves full Turn 8 1.5x active-user multiplier upside and protects organic referral momentum.',
      v_domain_label, v_profile ->> 'cmo_focus', v_unit_label
    );

    v_ceo_facts := jsonb_build_array(
      'Total Turn 7 resilience budget: 250 EC',
      'TECH_DEBT_HIGH triggers -85 EC & -12% stability penalty',
      'INFRA_HEADROOM grants +35 EC & +6% stability relief',
      'Remaining runway funds Turn 8 Market Shock Auction bid'
    );
    v_cto_facts := jsonb_build_array(
      'Redundancy floor: 90 EC (-80 EC, -16% stability if missed)',
      'Observability floor: 60 EC (-10% stability if missed)',
      'ENTERPRISE_DEPENDENCY adds -8% stability drag',
      'Stability <= 0% causes immediate bankruptcy'
    );
    v_cfo_facts := jsonb_build_array(
      'Reserve target: >= 60 EC for Turn 8 bidding liquidity',
      'REGULATORY_SCRUTINY deducts -60 EC compliance fee',
      'Runway <= 0 EC causes immediate bankruptcy',
      'Over-spending Redundancy yields diminishing returns'
    );
    v_cmo_facts := jsonb_build_array(
      format('BRAND_DAMAGE / low trust churn: -50 %s', v_unit_label),
      'Turn 8 winners multiply current active accounts by 1.5x',
      'Surviving Turn 7 intact maximizes Turn 8 VR1 leverage',
      format('Sector ARPU: %s EC', v_arpu)
    );

    v_rules := COALESCE(v_base -> 'resolution_rules', '{}'::JSONB);

  ELSE
    -- TURN 8: MARKET SHOCK AUCTION (DEC-018 preserved, deep case & role intel added)
    v_company_sit := format(
      'Final Turn 8 Market Shock Auction in %s: a distressed category rival just collapsed, putting a high-intent customer distribution pool up for sealed-bid acquisition. Only the Top 15 highest bidders win the 1.5x active-user multiplier.',
      v_domain_label
    );
    v_market_upd := format(
      'Final sector telemetry for %s shows %s. Non-winning bidders forfeit 10%% of their bid as advisory/escrow fees, while winners pay 100%% of their bid.',
      v_domain_label, v_sig_list
    );
    v_op_signals := 'Final Survival Valuation (VR1) weights Runway (0.4), Active Users (0.3), Stability (2.0), and Founder Equity (5.0). Over-bidding into zero runway causes immediate bankruptcy.';
    v_comp_press := 'Equal bids are broken by earliest CEO lock timestamp (time_remaining_ms DESC). Every rival team is sizing their bid against remaining treasury.';
    v_board_press := 'Your board reminds you: a team with 250 EC remaining cannot bid like a team with 800 EC—never bid yourself into bankruptcy.';
    v_dec_req := 'Submit your sealed EC bid within 90 seconds, balancing VR1 user-multiplier upside against ending runway and bankruptcy risk.';

    v_ceo_intel := format(
      '%s CEO LENS: %s Weigh your exact remaining runway and active user base. A 1.5x user lift is worth far more when you already hold 1,400+ %s and 500+ EC runway than when you hold 250 EC and risk insolvency. Lock early if bidding near consensus tiers to win time_remaining_ms tie-breaks.',
      v_domain_label, v_profile ->> 'ceo_focus', v_unit_label
    );
    v_cto_intel := format(
      '%s CTO LENS: %s Onboarding a 1.5x user surge requires intact stability (>25%%) and clean failover capacity. Confirm with CFO how much runway headroom remains above zero so integration does not push the company into insolvency.',
      v_domain_label, v_profile ->> 'cto_focus'
    );
    v_cfo_intel := format(
      '%s CFO LENS: %s Winners pay 100%% of bid_ec; non-winners pay 10%% fee. In VR1, each EC of runway is worth 0.40 points while each gained user is worth 0.30 points—so bidding above (0.375 * current_users) EC is only net-positive if it secures Top-15 cutoff.',
      v_domain_label, v_profile ->> 'cfo_focus'
    );
    v_cmo_intel := format(
      '%s CMO LENS: %s Capturing the 1.5x multiplier on %s immediately boosts VR1 scale rank. Estimate peer liquidity across %s teams: conservative bids (<100 EC) rarely clear Top 15, while bids over 45%% of runway jeopardize survival.',
      v_domain_label, v_profile ->> 'cmo_focus', v_unit_label, v_domain_label
    );

    v_ceo_facts := jsonb_build_array(
      'Top 15 bids win 1.5x active-user multiplier (DEC-018)',
      'Tie-break: bid_ec DESC, time_remaining_ms DESC',
      'Never bid >= remaining runway (bankruptcy at <= 0 EC)',
      'Early lock improves tie-break position'
    );
    v_cto_facts := jsonb_build_array(
      '1.5x user migration assumes stability > 0%',
      'No extra stability penalty on auction settlement',
      'Check Turn 7 ending stability before aggressive bidding',
      'Platform capacity scales with surviving infra posture'
    );
    v_cfo_facts := jsonb_build_array(
      'Winner pays: 100% of bid_ec | Loser pays: 10% fee',
      'VR1 weights: 0.4*Runway + 0.3*Users + 2*Stability + 5*Equity',
      'Break-even bid ceiling scales with current active users',
      'Keep >= 120 EC post-bid buffer for safety'
    );
    v_cmo_facts := jsonb_build_array(
      format('Target pool: 1.5x %s lift', v_unit_label),
      'Distressed rival accounts convert immediately on win',
      'Healthy teams typically bid 20–35% of remaining EC',
      'Low-runway teams should bid conservatively (<15%)'
    );

    v_rules := COALESCE(v_base -> 'resolution_rules', '{}'::JSONB);
  END IF;

  v_market_upd := format(
    '%s External Signals: %s; %s; %s. Uncertainties: %s; %s.',
    v_market_upd,
    v_market_signals ->> 0,
    v_market_signals ->> 1,
    v_market_signals ->> 2,
    v_uncertainties ->> 0,
    v_uncertainties ->> 1
  );

  v_op_signals := format(
    '%s Operating baseline: %s model with %s EC monthly burn, %s EC sector CAC, %s EC ARPU, and %s.%s%% baseline churn. Primary domain risk: %s.',
    v_op_signals,
    v_market_model,
    v_burn,
    v_cac,
    v_arpu,
    v_churn_bps / 10,
    v_churn_bps % 10,
    v_key_risk
  );

  v_board_press := format(
    '%s Cross-functional alignment is mandatory: your CEO, CTO, CFO, and CMO each hold private quantitative constraints that alter whether an aggressive, balanced, or defensive posture is optimal for your current runway and modifier state.',
    v_board_press
  );

  v_ceo_intel := format(
    '%s Governance context: %s operates under %s, where primary strategic risk is %s. Reconcile CTO technical capacity, CFO runway/burn tolerances, and CMO demand/churn signals before locking your binding team posture.',
    v_ceo_intel, v_domain_label, v_market_model, v_key_risk
  );
  v_cto_intel := format(
    '%s Architecture note: %s workloads require balancing immediate reliability against multi-turn engineering debt (%s). Evaluate both Turn 7 resilience exposure, SLA penalties, and Turn 4 enterprise integration strain before co-signing.',
    v_cto_intel, v_domain_label, v_key_risk
  );
  v_cfo_intel := format(
    '%s Treasury note: With %s EC baseline burn, %s EC CAC, and %s EC ARPU under %s, evaluate both immediate cash impact, runway floors, and downstream Turn 7–8 solvency buffers before co-signing.',
    v_cfo_intel, v_burn, v_cac, v_arpu, v_market_model
  );
  v_cmo_intel := format(
    '%s Growth note: For %s (%s), %s.%s%% baseline churn means brand-trust or paywall shocks compound across Turns 4–7. Coordinate conversion velocity, CAC payback, competitor positioning, and pipeline trust trade-offs with your team before co-signing.',
    v_cmo_intel, v_domain_label, v_unit_label, v_churn_bps / 10, v_churn_bps % 10
  );

  v_comp_press := format(
    '%s Across %s, rivals are actively benchmarking customer retention, reliability SLAs, and unit economics—making short-sighted shortcuts costly across upcoming turns.',
    v_comp_press,
    v_domain_label
  );

  v_dec_req := format(
    '%s Evaluate all four executive perspectives, check your active strategic modifiers, and lock a binding decision before the 90-second timer expires.',
    v_dec_req
  );

  v_brief := format(
    'COMPANY SITUATION: %s

MARKET UPDATE: %s

OPERATING SIGNALS: %s

COMPETITIVE PRESSURE: %s

BOARD / INVESTOR PRESSURE: %s

DECISION REQUIRED: %s',
    v_company_sit, v_market_upd, v_op_signals, v_comp_press, v_board_press, v_dec_req
  );

  v_shared_case := COALESCE(v_base -> 'ceo_payload' -> 'shared_case', '{}'::JSONB) || jsonb_build_object(
    'startup_archetype', v_domain_label,
    'domain', v_domain_label,
    'domain_code', v_domain_code,
    'case_summary', v_brief,
    'company_context', v_company_sit,
    'market_context', v_market_upd,
    'external_pressure', format('%s %s', v_comp_press, v_board_press),
    'timeline', '90-second executive lock',
    'case_sections', jsonb_build_object(
      'company_situation', v_company_sit,
      'market_update', v_market_upd,
      'operating_signals', v_op_signals,
      'competitive_pressure', v_comp_press,
      'board_pressure', v_board_press,
      'decision_required', v_dec_req
    ),
    'market_signals', v_market_signals,
    'uncertainties', v_uncertainties,
    'key_metrics', jsonb_build_array(
      format('Domain: %s (%s)', v_domain_label, v_sig_list),
      format('Sector CAC: %s EC | ARPU: %s EC', v_cac, v_arpu),
      format('Baseline Burn: %s EC/mo | Spot Spike: +%s%%', v_burn, v_spot_spike),
      format('Primary Risk: %s', v_key_risk)
    )
  );

  v_ceo := (v_base -> 'ceo_payload') || jsonb_build_object(
    'brief', v_brief,
    'shared_case', v_shared_case,
    'role_intel', v_ceo_intel,
    'role_facts', v_ceo_facts
  );

  v_cto := (v_base -> 'cto_payload') || jsonb_build_object(
    'shared_case', v_shared_case,
    'clue', v_cto_intel,
    'role_facts', v_cto_facts
  );

  v_cfo := (v_base -> 'cfo_payload') || jsonb_build_object(
    'shared_case', v_shared_case,
    'clue', v_cfo_intel,
    'role_facts', v_cfo_facts
  );

  v_cmo := (v_base -> 'cmo_payload') || jsonb_build_object(
    'shared_case', v_shared_case,
    'clue', v_cmo_intel,
    'role_facts', v_cmo_facts
  );

  v_resolved_params := COALESCE(v_base -> 'resolved_parameters', '{}'::JSONB) || jsonb_build_object(
    'domain', v_domain_label,
    'domain_code', v_domain_code,
    'startup_archetype', v_domain_label,
    'cac', v_cac,
    'arpu', v_arpu,
    'burn', v_burn,
    'spot_spike_pct', v_spot_spike
  );

  RETURN jsonb_build_object(
    'seed_reference', v_seed,
    'resolved_parameters', v_resolved_params,
    'ceo_payload', v_ceo,
    'cto_payload', v_cto,
    'cfo_payload', v_cfo,
    'cmo_payload', v_cmo,
    'resolution_rules', v_rules
  );
END;
$$;

REVOKE ALL ON FUNCTION public._generate_r1_team_scenario_payload(UUID, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;

-- Upgrade resolve_r1_turn() for bounded compounding modifiers (max 5 active) & Turn 5/7 realism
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
  v_opt_id TEXT;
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
      v_opt_id := v_sub.decision_payload ->> 'option_id';
      v_rule := v_team_rules -> 'options' -> v_opt_id;
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, -150);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, -15);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
      v_new_mod := NULLIF(v_rule ->> 'new_modifier', '');

      IF p_turn = 2 AND v_opt_id = 'SECURITY_SPRINT' THEN
        IF 'TECH_DEBT_HIGH' = ANY(v_mods) THEN
          v_dr := v_dr + COALESCE((v_rule ->> 'tech_debt_extra_cost')::NUMERIC, -45);
          v_applied := array_append(v_applied, 'TECH_DEBT_HIGH');
        END IF;
        IF 'INFRA_HEADROOM' = ANY(v_mods) THEN
          v_dr := v_dr + COALESCE((v_rule ->> 'infra_headroom_bonus')::NUMERIC, 20);
          v_applied := array_append(v_applied, 'INFRA_HEADROOM');
        END IF;
      END IF;

      IF p_turn = 4 THEN
        IF 'CUSTOMER_TRUST_HIGH' = ANY(v_mods) AND v_du > 0 THEN
          v_du := v_du + 45;
          v_applied := array_append(v_applied, 'CUSTOMER_TRUST_HIGH');
        END IF;
        IF ('BRAND_DAMAGE' = ANY(v_mods) OR 'CUSTOMER_TRUST_LOW' = ANY(v_mods)) THEN
          v_du := v_du - 50;
          IF 'BRAND_DAMAGE' = ANY(v_mods) THEN
            v_applied := array_append(v_applied, 'BRAND_DAMAGE');
          END IF;
          IF 'CUSTOMER_TRUST_LOW' = ANY(v_mods) THEN
            v_applied := array_append(v_applied, 'CUSTOMER_TRUST_LOW');
          END IF;
        END IF;
        IF 'REGULATORY_SCRUTINY' = ANY(v_mods) THEN
          v_dr := v_dr - 65;
          v_applied := array_append(v_applied, 'REGULATORY_SCRUTINY');
        END IF;
        IF 'TECH_DEBT_HIGH' = ANY(v_mods) AND v_opt_id = 'DEDICATED_POD' THEN
          v_dr := v_dr - 40;
          v_ds := v_ds - 10;
          v_applied := array_append(v_applied, 'TECH_DEBT_HIGH');
        END IF;
        IF 'INFRA_HEADROOM' = ANY(v_mods) AND v_opt_id IN ('PARTNER_INTEGRATION', 'DEDICATED_POD') THEN
          v_ds := v_ds + 4;
          v_applied := array_append(v_applied, 'INFRA_HEADROOM');
        END IF;
      END IF;

      IF p_turn = 6 THEN
        IF 'CASH_DISCIPLINE' = ANY(v_mods) THEN
          v_dr := v_dr + 35;
          v_applied := array_append(v_applied, 'CASH_DISCIPLINE');
        END IF;
        IF 'ENTERPRISE_DEPENDENCY' = ANY(v_mods) THEN
          v_dr := v_dr - 45;
          v_applied := array_append(v_applied, 'ENTERPRISE_DEPENDENCY');
        END IF;
        IF 'GROWTH_MOMENTUM' = ANY(v_mods) AND v_opt_id = 'USAGE_TIERS' THEN
          v_du := v_du + 45;
          v_applied := array_append(v_applied, 'GROWTH_MOMENTUM');
        END IF;
        IF ('BRAND_DAMAGE' = ANY(v_mods) OR 'CUSTOMER_TRUST_LOW' = ANY(v_mods)) THEN
          v_du := v_du - 50;
          IF 'BRAND_DAMAGE' = ANY(v_mods) THEN
            v_applied := array_append(v_applied, 'BRAND_DAMAGE');
          END IF;
          IF 'CUSTOMER_TRUST_LOW' = ANY(v_mods) THEN
            v_applied := array_append(v_applied, 'CUSTOMER_TRUST_LOW');
          END IF;
        END IF;
      END IF;

    ELSIF v_scenario.scenario_type = 'TERM_SHEET' THEN
      v_opt_id := v_sub.decision_payload ->> 'choice';
      v_rule := v_team_rules -> 'choices' -> v_opt_id;
      v_dr := COALESCE((v_rule ->> 'runway')::NUMERIC, -150);
      v_du := COALESCE((v_rule ->> 'users')::INTEGER, 0);
      v_ds := COALESCE((v_rule ->> 'stability')::INTEGER, -15);
      v_de := COALESCE((v_rule ->> 'equity')::INTEGER, 0);
      v_new_mod := NULLIF(v_rule ->> 'new_modifier', '');

      IF v_opt_id = 'ACCEPT' AND ('INVESTOR_CONFIDENCE_LOW' = ANY(v_mods) OR 'BRAND_DAMAGE' = ANY(v_mods)) THEN
        v_de := v_de - 4;
        IF 'INVESTOR_CONFIDENCE_LOW' = ANY(v_mods) THEN
          v_applied := array_append(v_applied, 'INVESTOR_CONFIDENCE_LOW');
        END IF;
        IF 'BRAND_DAMAGE' = ANY(v_mods) THEN
          v_applied := array_append(v_applied, 'BRAND_DAMAGE');
        END IF;
      ELSIF v_opt_id = 'REJECT' AND v_team.r1_runway < COALESCE((v_rule ->> 'distressed_runway_threshold')::NUMERIC, 500) THEN
        v_dr := v_dr + COALESCE((v_rule ->> 'distressed_runway_penalty')::NUMERIC, -140);
        v_du := v_du + COALESCE((v_rule ->> 'distressed_users_penalty')::INTEGER, -75);
        v_ds := v_ds + COALESCE((v_rule ->> 'distressed_stability_penalty')::INTEGER, -14);
        v_new_mod := 'INVESTOR_CONFIDENCE_LOW';
      END IF;

    ELSIF v_scenario.scenario_type = 'SLIDER' THEN
      FOR v_cat IN SELECT jsonb_array_elements_text(v_team_rules -> 'categories')
      LOOP
        v_alloc_val := COALESCE((v_sub.decision_payload -> 'allocations' ->> v_cat)::NUMERIC, 0);
        v_floor_val := COALESCE((v_team_rules -> 'floors' ->> v_cat)::NUMERIC, 0);
        IF v_cat = 'growth' THEN
          IF v_alloc_val >= v_floor_val THEN
            v_du := v_du + COALESCE((v_team_rules -> 'bonuses' -> 'growth' ->> 'users')::INTEGER, 0);
            IF p_turn = 3 AND v_alloc_val <= 160 THEN
              v_new_mod := COALESCE(v_new_mod, 'GROWTH_MOMENTUM');
            END IF;
          ELSIF v_alloc_val < 40 THEN
            v_du := v_du - 65;
          END IF;
          IF p_turn = 3 AND v_alloc_val > 160 THEN
            v_dr := v_dr - 65;
            v_ds := v_ds - 12;
            v_new_mod := 'TECH_DEBT_HIGH';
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
          ELSIF p_turn = 3 AND v_cat = 'reserve' AND v_alloc_val >= 70 THEN
            v_new_mod := COALESCE(v_new_mod, 'CASH_DISCIPLINE');
          END IF;
        END IF;
      END LOOP;

      IF p_turn = 7 THEN
        IF 'TECH_DEBT_HIGH' = ANY(v_mods) THEN
          v_dr := v_dr - 85;
          v_ds := v_ds - 12;
          v_applied := array_append(v_applied, 'TECH_DEBT_HIGH');
        END IF;
        IF 'REGULATORY_SCRUTINY' = ANY(v_mods) THEN
          v_dr := v_dr - 60;
          v_applied := array_append(v_applied, 'REGULATORY_SCRUTINY');
        END IF;
        IF 'ENTERPRISE_DEPENDENCY' = ANY(v_mods) THEN
          v_ds := v_ds - 8;
          v_applied := array_append(v_applied, 'ENTERPRISE_DEPENDENCY');
        END IF;
        IF 'BRAND_DAMAGE' = ANY(v_mods) OR 'CUSTOMER_TRUST_LOW' = ANY(v_mods) THEN
          v_du := v_du - 50;
          IF 'BRAND_DAMAGE' = ANY(v_mods) THEN
            v_applied := array_append(v_applied, 'BRAND_DAMAGE');
          END IF;
        END IF;
        IF 'INFRA_HEADROOM' = ANY(v_mods) THEN
          v_dr := v_dr + 35;
          v_ds := v_ds + 6;
          v_applied := array_append(v_applied, 'INFRA_HEADROOM');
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

    -- Mutual exclusion & bounded max-5 active modifiers
    IF v_new_mod IS NOT NULL THEN
      IF v_new_mod = 'TECH_DEBT_LOW' THEN
        v_mods := array_remove(v_mods, 'TECH_DEBT_HIGH');
      ELSIF v_new_mod = 'TECH_DEBT_HIGH' THEN
        v_mods := array_remove(v_mods, 'TECH_DEBT_LOW');
        v_mods := array_remove(v_mods, 'INFRA_HEADROOM');
      ELSIF v_new_mod = 'CUSTOMER_TRUST_HIGH' THEN
        v_mods := array_remove(v_mods, 'CUSTOMER_TRUST_LOW');
        v_mods := array_remove(v_mods, 'BRAND_DAMAGE');
      ELSIF v_new_mod IN ('CUSTOMER_TRUST_LOW', 'BRAND_DAMAGE') THEN
        v_mods := array_remove(v_mods, 'CUSTOMER_TRUST_HIGH');
      ELSIF v_new_mod = 'INVESTOR_CONFIDENCE_HIGH' THEN
        v_mods := array_remove(v_mods, 'INVESTOR_CONFIDENCE_LOW');
      ELSIF v_new_mod = 'INVESTOR_CONFIDENCE_LOW' THEN
        v_mods := array_remove(v_mods, 'INVESTOR_CONFIDENCE_HIGH');
      END IF;

      IF NOT (v_new_mod = ANY(v_mods)) THEN
        v_mods := array_append(v_mods, v_new_mod);
      END IF;

      IF COALESCE(array_length(v_mods, 1), 0) > 5 THEN
        v_mods := v_mods[(array_length(v_mods, 1) - 4):array_length(v_mods, 1)];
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

REVOKE ALL ON FUNCTION public.resolve_r1_turn(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_r1_turn(integer) TO authenticated;

-- Upgrade get_r1_turn_debrief() with structured explainability
CREATE OR REPLACE FUNCTION public.get_r1_turn_debrief(p_turn integer)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_profile public.profiles%ROWTYPE;
  v_team public.teams%ROWTYPE;
  v_scenario public.r1_scenarios%ROWTYPE;
  v_sub public.r1_submissions%ROWTYPE;
  v_chose TEXT;
  v_happened TEXT;
  v_why TEXT;
  v_consequence TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_user_id AND is_active = TRUE;
  IF NOT FOUND OR v_profile.team_id IS NULL THEN
    RAISE EXCEPTION 'NO_TEAM' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_team FROM public.teams WHERE id = v_profile.team_id;
  SELECT * INTO v_scenario FROM public.r1_scenarios WHERE turn_number = p_turn;
  SELECT * INTO v_sub
  FROM public.r1_submissions
  WHERE team_id = v_profile.team_id AND turn_number = p_turn;

  IF NOT FOUND OR v_sub.resolved_at IS NULL THEN
    RETURN jsonb_build_object('resolved', false);
  END IF;

  v_chose := COALESCE(
    v_sub.decision_payload ->> 'option_id',
    v_sub.decision_payload ->> 'choice',
    CASE WHEN v_sub.decision_payload ? 'bid_ec' THEN format('Sealed Bid: %s EC', v_sub.decision_payload ->> 'bid_ec') END,
    CASE WHEN v_sub.decision_payload ? 'allocations' THEN 'Capital Allocation Committed' END,
    'No Locked & Co-Signed Decision'
  );

  v_happened := format(
    'Runway %s EC, Users %s, Stability %s%%, Equity %s%%.',
    COALESCE(v_sub.outcome_deltas ->> 'runway', '0'),
    COALESCE(v_sub.outcome_deltas ->> 'users', '0'),
    COALESCE(v_sub.outcome_deltas ->> 'stability', '0'),
    COALESCE(v_sub.outcome_deltas ->> 'equity', '0')
  );

  v_why := CASE
    WHEN v_sub.ceo_locked_at IS NULL OR v_sub.cosigned_at IS NULL THEN
      'Indecision penalty applied because the team did not complete both CEO lock and teammate co-sign before the deadline.'
    WHEN COALESCE(array_length(v_sub.applied_modifiers, 1), 0) > 0 THEN
      format('Prior strategic state (%s) compounded into this turn''s operational outcome.', array_to_string(v_sub.applied_modifiers, ', '))
    ELSE
      'Your decision shaped immediate treasury, stability, and growth trajectory for subsequent turns.'
  END;

  v_consequence := COALESCE(v_sub.new_modifier, 'No new modifier added');

  RETURN jsonb_build_object(
    'resolved', true,
    'turnNumber', p_turn,
    'title', v_scenario.title,
    'scenarioType', v_scenario.scenario_type,
    'decisionPayload', v_sub.decision_payload,
    'outcomeDeltas', v_sub.outcome_deltas,
    'debriefSummary', v_scenario.debrief_summary,
    'whatYouChose', v_chose,
    'whatHappened', v_happened,
    'whyItMattered', v_why,
    'strategicConsequence', v_consequence,
    'appliedModifiers', COALESCE(to_jsonb(v_sub.applied_modifiers), '[]'::jsonb),
    'newModifier', v_sub.new_modifier,
    'resolvedAt', v_sub.resolved_at,
    'vitals', jsonb_build_object(
      'runway', v_team.r1_runway,
      'users', v_team.r1_users,
      'stability', v_team.r1_stability,
      'equity', v_team.r1_equity,
      'modifiers', COALESCE(to_jsonb(v_team.r1_modifiers), '[]'::jsonb)
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_r1_turn_debrief(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_r1_turn_debrief(integer) TO authenticated;
