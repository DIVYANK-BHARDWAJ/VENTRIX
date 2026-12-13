import type { TeamRole } from "@/modules/auth/types";

export const SCENARIO_TYPES = [
  "PLAYBOOK",
  "SLIDER",
  "TERM_SHEET",
  "AUCTION",
] as const;

export type ScenarioType = (typeof SCENARIO_TYPES)[number];

export interface RoundOneVitals {
  readonly runway: number;
  readonly users: number;
  readonly stability: number;
  readonly equity: number;
  readonly teamStatus: string;
  readonly currentTurn: number;
  readonly turnEndsAt: string | null;
  readonly phase: string;
  readonly serverNow: string;
}

export interface RoundOneSubmissionState {
  readonly locked: boolean;
  readonly cosigned: boolean;
  readonly ceoLockedAt: string | null;
  readonly cosignedAt: string | null;
  readonly resolved: boolean;
}

export interface PlaybookOption {
  readonly id: string;
  readonly label: string;
  readonly summary: string;
}

export interface SharedCasePayload {
  readonly startup_archetype: string;
  readonly domain?: string;
  readonly domain_code?: string;
  readonly case_summary: string;
  readonly market_context: string;
  readonly company_context: string;
  readonly external_pressure: string;
  readonly timeline: string;
  readonly key_metrics: readonly string[];
  readonly market_signals?: readonly string[];
  readonly uncertainties?: readonly string[];
  readonly case_sections?: {
    readonly company_situation: string;
    readonly market_update: string;
    readonly operating_signals: string;
    readonly competitive_pressure: string;
    readonly board_pressure: string;
    readonly decision_required: string;
  };
}

export interface CeoTurnIntel {
  readonly brief: string;
  readonly shared_case?: SharedCasePayload;
  readonly role_intel?: string;
  readonly role_facts?: readonly string[];
  readonly options?: readonly PlaybookOption[];
  readonly budget?: number;
  readonly categories?: readonly string[];
  readonly choices?: readonly ("ACCEPT" | "REJECT")[];
  readonly max_bid_ec?: number;
}

export interface SpecialistTurnIntel {
  readonly clue: string;
  readonly shared_case?: SharedCasePayload;
  readonly role_facts?: readonly string[];
}

export interface RoundOneTurnView {
  readonly turnNumber: number;
  readonly scenarioType: ScenarioType;
  readonly title: string;
  readonly durationSec: number;
  readonly teamRole: TeamRole;
  readonly intel: CeoTurnIntel | SpecialistTurnIntel;
  readonly turnEndsAt: string | null;
  readonly serverNow: string;
  readonly submission: RoundOneSubmissionState;
}

export type RoundOneDecision =
  | { readonly option_id: string }
  | { readonly allocations: Record<string, number> }
  | { readonly choice: "ACCEPT" | "REJECT" }
  | { readonly bid_ec: number };

export interface RoundOneDeltas {
  readonly runway: number;
  readonly users: number;
  readonly stability: number;
  readonly equity: number;
}

export interface RoundOneDebrief {
  readonly turnNumber: number;
  readonly title: string;
  readonly scenarioType: ScenarioType;
  readonly decisionPayload: Record<string, unknown>;
  readonly outcomeDeltas: RoundOneDeltas;
  readonly debriefSummary: string;
  readonly whatYouChose?: string;
  readonly whatHappened?: string;
  readonly whyItMattered?: string;
  readonly strategicConsequence?: string;
  readonly appliedModifiers?: readonly string[];
  readonly newModifier?: string | null;
  readonly resolvedAt: string;
  readonly vitals: {
    readonly runway: number;
    readonly users: number;
    readonly stability: number;
    readonly equity: number;
  };
}

export type RoundOneErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_PARTICIPANT"
  | "NOT_ONBOARDED"
  | "NOT_CEO"
  | "NOT_ADMIN"
  | "CANNOT_COSIGN_OWN"
  | "INVALID_PHASE"
  | "INVALID_TURN"
  | "DEADLINE_EXPIRED"
  | "DEADLINE_NOT_REACHED"
  | "INVALID_DECISION"
  | "ALREADY_LOCKED"
  | "NOT_LOCKED"
  | "TEAM_NOT_ACTIVE"
  | "TURN_NOT_RESOLVED"
  | "ROUND_ONE_INCOMPLETE"
  | "ROUND_ONE_NOT_FINALIZED"
  | "SCENARIO_MISCONFIGURED"
  | "R1_SUBMISSION_ERROR";

export type RoundOneQualificationStatus =
  "QUALIFIED" | "ELIMINATED_BANKRUPT" | "ELIMINATED_RANK";

export interface RoundOneFinalizationResult {
  readonly alreadyFinalized?: boolean;
  readonly entrants: number;
  readonly survivors: number;
  readonly bankrupt: number;
  readonly advanceLimit: number;
  readonly qualified: number;
  readonly eliminatedByRank: number;
  readonly finalizedAt: string;
}

export interface RoundOneStanding {
  readonly rank: number | null;
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly status: string;
  readonly survivalScore: number;
  readonly normalizedScore: number;
  readonly avgTimeRemMs: number;
}

export interface RoundOneLeaderboardResponse {
  readonly finalized: boolean;
  readonly summary: RoundOneFinalizationResult | null;
  readonly standings: readonly RoundOneStanding[];
}
