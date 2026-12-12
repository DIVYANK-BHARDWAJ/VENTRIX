import type { EventPhase } from "@/modules/event-state/types";

export type AssessmentBand = "EXCEPTIONAL" | "STRONG" | "MEETS" | "WEAK";
export type FinalistPerformanceMultiplier = 2.0 | 1.5 | 1.0 | 0.75;

export interface RoundThreePitchScore {
  readonly pitchScore: number;
}

export interface PortfolioValuation {
  readonly availableEc: number;
  readonly investedEc: number;
  readonly portfolioValue: number;
}

export interface PortfolioNormalizedBonus {
  readonly pMin: number;
  readonly pMax: number;
  readonly portfolioBonus: number;
}

export interface InvestmentStrategyScore {
  readonly judgeDossierScore: number;
  readonly portfolioBonus: number;
  readonly totalStrategyScore: number;
}

export interface FinalCompetitionScore {
  readonly round1Score: number;
  readonly round2Score: number;
  readonly round3PitchScore: number;
  readonly investmentStrategyScore: number;
  readonly performanceScore: number;
  readonly grandTotal: number;
}

export interface FinalStanding {
  readonly teamId: string;
  readonly startupId: string;
  readonly teamName: string;
  readonly startupName: string;
  readonly domain: string;
  readonly finalRank: number;
  readonly round1Score: number;
  readonly round2Score: number;
  readonly round3PitchScore: number;
  readonly judgeDossierScore: number;
  readonly portfolioValue: number;
  readonly portfolioBonus: number;
  readonly investmentStrategyScore: number;
  readonly performanceScore: number;
  readonly assessmentBand: AssessmentBand;
  readonly performanceMultiplier: FinalistPerformanceMultiplier;
  readonly grandTotal: number;
}

export type AwardKey =
  | "CHAMPION"
  | "BEST_STARTUP"
  | "MASTER_INVESTOR"
  | "MOST_INNOVATIVE"
  | "BEST_PITCH";

export interface AwardResult {
  readonly awardKey: AwardKey;
  readonly awardTitle: string;
  readonly teamId: string;
  readonly startupId: string;
  readonly teamName: string;
  readonly startupName: string;
  readonly metricValue: number;
}

export interface FinalizationSummary {
  readonly alreadyFinalized: boolean;
  readonly finalizationId: string;
  readonly finalistCount: number;
  readonly activeJudgeCount: number;
  readonly pMin: number;
  readonly pMax: number;
  readonly finalizedAt: string;
}

export interface FinalLeaderboardSnapshot {
  readonly published: boolean;
  readonly finalized: boolean;
  readonly phase: EventPhase;
  readonly standings: readonly FinalStanding[];
  readonly awards: readonly AwardResult[];
}

export interface JudgeRoundThreeDossierRationale {
  readonly targetDomain: string;
  readonly rationale: string;
}

export interface JudgeRoundThreeFinalist {
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly startupId: string;
  readonly startupName: string;
  readonly tagline: string | null;
  readonly demoUrl: string | null;
  readonly deckUrl: string | null;
  readonly assessmentBand: AssessmentBand | null;
  readonly multiplier: number;
  readonly dossierDealCount: number;
  readonly dossierUniqueSectors: number;
  readonly dossierRationales: readonly JudgeRoundThreeDossierRationale[];
  readonly myPitchScore: number | null;
  readonly myPerformanceScore: number | null;
  readonly myDossierScore: number | null;
}

export interface JudgeRoundThreeWorkspace {
  readonly phase: EventPhase;
  readonly finalized: boolean;
  readonly finalists: readonly JudgeRoundThreeFinalist[];
}
