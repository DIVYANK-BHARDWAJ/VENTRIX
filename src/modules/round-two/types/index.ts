export type RoundTwoReadinessStatus = "NOT_STARTED" | "INCOMPLETE" | "READY";

export interface RoundTwoStartupDraft {
  readonly name: string;
  readonly tagline: string;
  readonly description: string;
  readonly demoUrl: string;
  readonly deckUrl: string;
  readonly preMoneyVal: number;
  readonly maxEquityPct: number;
  readonly minInvestmentEc: number;
}

export interface RoundTwoDerivedValuation {
  readonly preMoneyVal: number;
  readonly maxEquityPct: number;
  readonly postMoneyVal: number;
  readonly targetInvestment: number;
  readonly founderEquityPct: number;
}

export interface RoundTwoStartupSubmission {
  readonly id: string;
  readonly teamId: string;
  readonly name: string;
  readonly tagline: string | null;
  readonly description: string;
  readonly demoUrl: string | null;
  readonly deckUrl: string | null;
  readonly preMoneyVal: number;
  readonly maxEquityPct: number;
  readonly remainingEquityPct: number;
  readonly postMoneyVal: number;
  readonly targetInvestment: number;
  readonly founderEquityPct: number;
  readonly minInvestmentEc: number;
  readonly readinessStatus: "INCOMPLETE" | "READY";
  readonly createdAt: string;
  readonly updatedAt: string;
  readonly serverNow: string;
}

export interface RoundTwoSubmissionState {
  readonly teamId: string;
  readonly teamName: string;
  readonly teamStatus: string;
  readonly phase: string;
  readonly r2SubmissionEndsAt: string | null;
  readonly serverNow: string;
  readonly isEditable: boolean;
  readonly startup: RoundTwoStartupSubmission | null;
}

export interface RoundTwoReadinessTeam {
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly startupId: string | null;
  readonly startupName: string | null;
  readonly postMoneyVal: number | null;
  readonly maxEquityPct: number | null;
  readonly minInvestmentEc: number | null;
  readonly readinessStatus: RoundTwoReadinessStatus;
  readonly updatedAt: string | null;
}

export interface RoundTwoReadinessSummary {
  readonly phase: string;
  readonly r2SubmissionEndsAt: string | null;
  readonly serverNow: string;
  readonly qualifiedTeams: number;
  readonly startupsCreated: number;
  readonly readySubmissions: number;
  readonly incompleteSubmissions: number;
  readonly teams: readonly RoundTwoReadinessTeam[];
}

export type RoundTwoErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_PARTICIPANT"
  | "NOT_ADMIN"
  | "TEAM_REQUIRED"
  | "TEAM_NOT_QUALIFIED"
  | "ROUND_TWO_NOT_ACTIVE"
  | "SUBMISSION_DEADLINE_PASSED"
  | "INVALID_STARTUP_NAME"
  | "INVALID_TAGLINE"
  | "INVALID_DESCRIPTION"
  | "INVALID_DEMO_URL"
  | "INVALID_DECK_URL"
  | "INVALID_PRE_MONEY_VAL"
  | "INVALID_EQUITY_PCT"
  | "INVALID_MIN_INVESTMENT"
  | "MIN_INVESTMENT_EXCEEDS_TARGET"
  | "INVALID_DEADLINE"
  | "INVALID_PHASE"
  | "NOT_AUTHORIZED"
  | "ROUND_TWO_JUDGING_NOT_ACTIVE"
  | "ROUND_TWO_ERROR";

export interface RoundTwoJudgeableStartup {
  readonly startupId: string;
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly name: string;
  readonly tagline: string | null;
  readonly description: string;
  readonly demoUrl: string | null;
  readonly deckUrl: string | null;
  readonly preMoneyVal: number;
  readonly maxEquityPct: number;
  readonly postMoneyVal: number;
  readonly targetInvestment: number;
  readonly founderEquityPct: number;
  readonly minInvestmentEc: number;
  readonly updatedAt: string;
}

export interface RoundTwoJudgeableSet {
  readonly phase: string;
  readonly serverNow: string;
  readonly count: number;
  readonly startups: readonly RoundTwoJudgeableStartup[];
}
