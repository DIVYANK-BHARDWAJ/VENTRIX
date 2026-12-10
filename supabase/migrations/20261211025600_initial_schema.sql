-- =============================================================================
-- VENTRIX — Equity Wars Exchange (EWE)
-- Migration: 20261211025600_initial_schema.sql
-- Phase: EWE-003 (Database Foundation & Migration Architecture)
--
-- Scope:
--   - Extensions, timestamps, core tables, PKs, FKs, CHECKs, UNIQUEs, indexes
--   - Singleton event_state seed
--   - Excludes RLS policies, Auth triggers, SECURITY DEFINER RPCs, and Realtime
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Generic updated_at trigger function
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 1. Teams, Round 1 Vitals & Round 3 Virtual Wallets
-- -----------------------------------------------------------------------------
CREATE TABLE public.teams (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_code TEXT UNIQUE NOT NULL,
  name TEXT UNIQUE NOT NULL,
  domain TEXT NOT NULL CHECK (
    domain IN (
      'FinTech',
      'Healthcare',
      'Sustainability',
      'Education',
      'Smart Cities',
      'Agriculture'
    )
  ),
  status TEXT NOT NULL DEFAULT 'ACTIVE_R1' CHECK (
    status IN (
      'ACTIVE_R1',
      'ELIMINATED_R1',
      'QUALIFIED_R2',
      'ELIMINATED_R2',
      'QUALIFIED_R3'
    )
  ),
  -- Round 1 startup survival vitals (logically separate from Round 3 wallet)
  r1_runway NUMERIC(12, 2) NOT NULL DEFAULT 1000.00,
  r1_users INTEGER NOT NULL DEFAULT 500 CHECK (r1_users >= 0),
  r1_stability INTEGER NOT NULL DEFAULT 100 CHECK (r1_stability BETWEEN 0 AND 100),
  r1_equity INTEGER NOT NULL DEFAULT 100 CHECK (r1_equity BETWEEN 0 AND 100),
  r1_survival_score NUMERIC(14, 2) NOT NULL DEFAULT 0.00,
  r1_avg_time_rem_ms INTEGER NOT NULL DEFAULT 0 CHECK (r1_avg_time_rem_ms >= 0),
  r1_normalized_score NUMERIC(5, 2) NOT NULL DEFAULT 0.00 CHECK (r1_normalized_score BETWEEN 0 AND 20),
  -- Round 3 virtual investment wallet
  available_ec NUMERIC(12, 2) NOT NULL DEFAULT 1000.00 CHECK (available_ec >= 0),
  reserved_ec NUMERIC(12, 2) NOT NULL DEFAULT 0.00 CHECK (reserved_ec >= 0),
  final_portfolio_value NUMERIC(14, 2) NOT NULL DEFAULT 0.00 CHECK (final_portfolio_value >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_teams_status ON public.teams (status);

-- -----------------------------------------------------------------------------
-- 2. Global Event State (Single-Row Singleton)
-- -----------------------------------------------------------------------------
CREATE TABLE public.event_state (
  id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  phase TEXT NOT NULL DEFAULT 'LOBBY' CHECK (
    phase IN (
      'LOBBY',
      'R1_ACTIVE',
      'R1_ELIMINATION_LOCKED',
      'R2_BUILD',
      'R2_JUDGING',
      'R3_ARENA_LIVE',
      'R3_MARKET_FROZEN',
      'RESULTS_PUBLISHED'
    )
  ),
  r1_current_turn INTEGER NOT NULL DEFAULT 0 CHECK (r1_current_turn BETWEEN 0 AND 8),
  turn_ends_at TIMESTAMPTZ,
  active_pitch_startup_id UUID,
  pitch_stage TEXT NOT NULL DEFAULT 'IDLE' CHECK (
    pitch_stage IN ('PITCH', 'QA', 'NEGOTIATE', 'IDLE')
  ),
  pitch_ends_at TIMESTAMPTZ,
  wallets_frozen BOOLEAN NOT NULL DEFAULT FALSE,
  r1_advance_limit INTEGER NOT NULL DEFAULT 12 CHECK (r1_advance_limit > 0),
  r2_advance_limit INTEGER NOT NULL DEFAULT 10 CHECK (r2_advance_limit > 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER trg_event_state_updated_at
BEFORE UPDATE ON public.event_state
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

INSERT INTO public.event_state (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 3. User Profiles (Linked to Supabase Auth)
-- -----------------------------------------------------------------------------
CREATE TABLE public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  system_role TEXT NOT NULL DEFAULT 'PARTICIPANT' CHECK (
    system_role IN ('PARTICIPANT', 'JUDGE', 'ADMIN')
  ),
  team_id UUID REFERENCES public.teams (id) ON DELETE SET NULL,
  team_role TEXT CHECK (team_role IN ('CEO', 'CTO', 'CFO', 'CMO')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (team_id, team_role)
);

CREATE INDEX idx_profiles_team_id ON public.profiles (team_id);

-- -----------------------------------------------------------------------------
-- 4. Round 1 Scenarios & Submissions
-- -----------------------------------------------------------------------------
CREATE TABLE public.r1_scenarios (
  turn_number INTEGER PRIMARY KEY CHECK (turn_number BETWEEN 1 AND 8),
  scenario_type TEXT NOT NULL CHECK (
    scenario_type IN ('PLAYBOOK', 'SLIDER', 'TERM_SHEET', 'AUCTION')
  ),
  title TEXT NOT NULL,
  duration_sec INTEGER NOT NULL DEFAULT 90 CHECK (duration_sec > 0),
  ceo_payload JSONB NOT NULL,
  cto_payload JSONB NOT NULL,
  cfo_payload JSONB NOT NULL,
  cmo_payload JSONB NOT NULL,
  resolution_rules JSONB NOT NULL,
  debrief_summary TEXT NOT NULL
);

CREATE TABLE public.r1_submissions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  turn_number INTEGER NOT NULL REFERENCES public.r1_scenarios (turn_number) ON DELETE RESTRICT,
  decision_payload JSONB NOT NULL,
  ceo_locked_at TIMESTAMPTZ,
  cosigned_by UUID REFERENCES public.profiles (id) ON DELETE SET NULL,
  cosigned_at TIMESTAMPTZ,
  time_remaining_ms INTEGER NOT NULL DEFAULT 0 CHECK (time_remaining_ms >= 0),
  outcome_deltas JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (team_id, turn_number)
);

-- -----------------------------------------------------------------------------
-- 5. Round 2 & 3 Startups
-- -----------------------------------------------------------------------------
CREATE TABLE public.startups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID UNIQUE NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  tagline TEXT,
  concept_json JSONB NOT NULL,
  deck_url TEXT,
  demo_url TEXT,
  pre_money_val NUMERIC(14, 2) NOT NULL CHECK (pre_money_val > 0),
  max_equity_pct NUMERIC(5, 2) NOT NULL CHECK (
    max_equity_pct > 0 AND max_equity_pct <= 49
  ),
  remaining_equity_pct NUMERIC(5, 2) NOT NULL CHECK (
    remaining_equity_pct >= 0 AND remaining_equity_pct <= max_equity_pct
  ),
  post_money_val NUMERIC(14, 2) GENERATED ALWAYS AS (
    ROUND(pre_money_val / (1.0 - (max_equity_pct / 100.0)), 2)
  ) STORED,
  min_investment_ec NUMERIC(12, 2) NOT NULL CHECK (min_investment_ec >= 50),
  assessment_band TEXT CHECK (
    assessment_band IN ('EXCEPTIONAL', 'STRONG', 'MEETS', 'WEAK')
  ),
  multiplier NUMERIC(3, 2) NOT NULL DEFAULT 1.00 CHECK (
    multiplier IN (2.00, 1.50, 1.00, 0.75)
  ),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.event_state
  ADD CONSTRAINT fk_event_state_active_pitch_startup
  FOREIGN KEY (active_pitch_startup_id)
  REFERENCES public.startups (id)
  ON DELETE SET NULL;

-- -----------------------------------------------------------------------------
-- 6. Round 3 Investment Offers (V1: COUNTERED deferred per DEC-012 / OQ-008)
-- -----------------------------------------------------------------------------
CREATE TABLE public.offers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  investor_team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  target_startup_id UUID NOT NULL REFERENCES public.startups (id) ON DELETE RESTRICT,
  target_team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  amount_ec NUMERIC(12, 2) NOT NULL CHECK (amount_ec > 0),
  requested_equity_pct NUMERIC(5, 2) NOT NULL CHECK (
    requested_equity_pct > 0 AND requested_equity_pct <= 49
  ),
  rationale_text TEXT NOT NULL CHECK (char_length(rationale_text) >= 15),
  status TEXT NOT NULL DEFAULT 'PENDING' CHECK (
    status IN ('PENDING', 'ACCEPTED', 'REJECTED', 'WITHDRAWN', 'EXPIRED')
  ),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (investor_team_id <> target_team_id)
);

CREATE INDEX idx_offers_investor_team_id ON public.offers (investor_team_id);
CREATE INDEX idx_offers_target_startup_id ON public.offers (target_startup_id);
CREATE INDEX idx_offers_target_team_id ON public.offers (target_team_id);
CREATE INDEX idx_offers_status ON public.offers (status);

CREATE TRIGGER trg_offers_updated_at
BEFORE UPDATE ON public.offers
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

-- -----------------------------------------------------------------------------
-- 7. Immutable Financial Ledger (DEC-007 / OQ-016)
-- -----------------------------------------------------------------------------
CREATE TABLE public.transactions_ledger (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  offer_id UUID REFERENCES public.offers (id) ON DELETE RESTRICT,
  investor_team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  target_startup_id UUID REFERENCES public.startups (id) ON DELETE RESTRICT,
  amount_ec NUMERIC(12, 2) NOT NULL,
  equity_pct NUMERIC(5, 2),
  tx_type TEXT NOT NULL DEFAULT 'INVESTMENT' CHECK (
    tx_type IN ('INVESTMENT', 'ADMIN_REVERSAL', 'ANGEL_BONUS')
  ),
  approved_by TEXT NOT NULL DEFAULT 'SYSTEM',
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_transactions_ledger_type_integrity CHECK (
    (
      tx_type = 'INVESTMENT'
      AND offer_id IS NOT NULL
      AND target_startup_id IS NOT NULL
      AND equity_pct IS NOT NULL
      AND amount_ec > 0
      AND equity_pct > 0
    )
    OR (
      tx_type = 'ADMIN_REVERSAL'
      AND offer_id IS NOT NULL
    )
    OR (
      tx_type = 'ANGEL_BONUS'
      AND amount_ec > 0
    )
  )
);

CREATE INDEX idx_transactions_ledger_investor_team_id
  ON public.transactions_ledger (investor_team_id);
CREATE INDEX idx_transactions_ledger_offer_id
  ON public.transactions_ledger (offer_id);

-- -----------------------------------------------------------------------------
-- 8. Judge Scores & Live Market Events
-- -----------------------------------------------------------------------------
CREATE TABLE public.judge_scores (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  judge_id UUID NOT NULL REFERENCES public.profiles (id) ON DELETE RESTRICT,
  team_id UUID NOT NULL REFERENCES public.teams (id) ON DELETE RESTRICT,
  round_section TEXT NOT NULL CHECK (
    round_section IN (
      'R2_BUILD',
      'R3_PITCH',
      'R3_INVESTMENT_DOSSIER',
      'R3_PERFORMANCE'
    )
  ),
  criteria_json JSONB NOT NULL,
  total_score NUMERIC(5, 2) NOT NULL CHECK (total_score >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (judge_id, team_id, round_section)
);

CREATE INDEX idx_judge_scores_team_id ON public.judge_scores (team_id);

CREATE TRIGGER trg_judge_scores_updated_at
BEFORE UPDATE ON public.judge_scores
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE public.market_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type TEXT NOT NULL CHECK (event_type IN ('MARKET_SHOCK', 'BREAKING_NEWS')),
  sector_tag TEXT,
  headline TEXT NOT NULL,
  body TEXT NOT NULL,
  published_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_market_events_published_at ON public.market_events (published_at DESC);
