export interface RoundTwoRubric {
  readonly prototype: number;
  readonly execution: number;
  readonly business: number;
  readonly finance: number;
  readonly pitch: number;
}

export interface RoundTwoJudgeScore extends RoundTwoRubric {
  readonly totalScore: number;
  readonly updatedAt: string;
}

export interface RoundTwoJudgeSubmission extends RoundTwoJudgeScore {
  readonly id: string;
  readonly judgeId: string;
  readonly teamId: string;
  readonly roundSection: string;
  readonly serverNow: string;
}

export interface JudgeWorkspaceStartup {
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
  readonly minInvestmentEc: number;
  readonly myScore: RoundTwoJudgeScore | null;
}

export interface JudgeRoundTwoWorkspace {
  readonly phase: string;
  readonly serverNow: string;
  readonly isScoringActive: boolean;
  readonly totalJudgeable: number;
  readonly scoredCount: number;
  readonly startups: readonly JudgeWorkspaceStartup[];
}

export interface AdminJudgingStartupRow {
  readonly teamId: string;
  readonly teamName: string;
  readonly startupName: string;
  readonly scoresSubmitted: number;
  readonly missingJudges: number;
  readonly avgScore: number | null;
}

export interface AdminJudgingMatrix {
  readonly phase: string;
  readonly serverNow: string;
  readonly activeJudges: number;
  readonly judgeableStartups: number;
  readonly expectedScorecards: number;
  readonly completedScorecards: number;
  readonly missingScorecards: number;
  readonly startups: readonly AdminJudgingStartupRow[];
}

export type JudgingErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_JUDGE"
  | "NOT_ADMIN"
  | "ROUND_TWO_JUDGING_NOT_ACTIVE"
  | "STARTUP_NOT_JUDGEABLE"
  | "INVALID_PROTOTYPE_SCORE"
  | "INVALID_EXECUTION_SCORE"
  | "INVALID_BUSINESS_SCORE"
  | "INVALID_FINANCE_SCORE"
  | "INVALID_PITCH_SCORE"
  | "JUDGING_ERROR";
