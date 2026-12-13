# Round 1 Case & Market Simulation Model (`EWE-021` / `R1_CASE_V2`)

## 1. Startup Archetypes
Each participating team is deterministically assigned one of six startup archetypes via `md5(team_id || ':archetype')`:
- `SaaS` (`enterprise seat activations`)
- `FinTech` (`verified transaction accounts`)
- `HealthTech` (`clinical provider seats`)
- `Marketplace` (`active buyer-seller pairs`)
- `Consumer` (`daily active consumer accounts`)
- `Developer Tools` (`production API workspaces`)

Archetypes adapt narrative framing, unit labels, market models, and risk context while preserving an equivalent numeric difficulty envelope across all teams.

## 2. Structured Case Payload
Every turn (`1..8`) in `R1_CASE_V2` generates:
- `shared_case`: `startup_archetype`, `case_summary`, `market_context`, `company_context`, `external_pressure`, `timeline`, and `key_metrics`.
- Role-specific intelligence:
  - `CEO`: strategic brief + `role_intel` + `options` / `budget` / `choices` / `max_bid_ec`.
  - `CTO`, `CFO`, `CMO`: `shared_case` + private `clue` + `role_facts` array.
- Hidden `resolution_rules`: stored in `public.r1_team_scenarios`, revoked from `anon`/`authenticated`, never returned by `get_my_turn_view()`.

## 3. Strategic Compounding Modifiers
Persisted on `public.teams.r1_modifiers` and resolved deterministically in `resolve_r1_turn()`:
- `TECH_DEBT_HIGH`: +45 EC surcharge on Turn 2 Security Sprint; -6% stability drag on Turn 4 Dedicated Pod.
- `INFRA_HEADROOM`: +4% stability cushion on Turn 4 Partner/Pod integration.
- `CUSTOMER_TRUST`: +35 users credibility boost on Turn 4 deals.
- `BRAND_DAMAGE`: -40 users acquisition drag on Turns 4 and 6.
- `REGULATORY_SCRUTINY`: -50 EC Turn 4 due diligence penalty; -45 EC Turn 7 compliance surcharge.
- `ENTERPRISE_DEPENDENCY`: -35 EC Turn 6 support overhead; -5% Turn 7 stability strain.
- `CASH_DISCIPLINE`: +25 EC Turn 6 operating burn savings.
- `INVESTOR_PRESSURE`: -30 EC Turn 6 governance overhead.

## 4. Difficulty, Bankruptcy & Timer Policy
- Starting vitals remain `1000 EC` Runway, `500` Users, `100%` Stability, `100%` Founder Equity.
- Strong and balanced strategies survive `100%` of simulated runs; random strategies face `34.4%` bankruptcy; consistently poor, unmitigated growth-at-all-costs, or infra/compliance-starved cash-hoarding strategies face `100%` explainable bankruptcy before Turn 8.
- **Timer Assessment**: The 90-second default timer is preserved (`duration_sec = 90`). Structured bullet/card formatting (`key_metrics`, `Market Context`, `External Pressure`, `role_facts`) keeps reading time under ~35 seconds, leaving ~55 seconds for cross-functional discussion and CEO lock + co-sign. Organizers may optionally pass a longer deadline per turn via `set_r1_turn_state` without code changes.
