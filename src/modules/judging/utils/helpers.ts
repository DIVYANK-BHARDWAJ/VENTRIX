import type {
  AdminJudgingMatrix,
  AdminJudgingStartupRow,
  JudgeRoundTwoWorkspace,
  JudgeWorkspaceStartup,
  JudgingErrorCode,
  RoundTwoJudgeScore,
  RoundTwoJudgeSubmission,
  RoundTwoRubric,
} from "@/modules/judging/types";

const ERROR_MESSAGES: Record<JudgingErrorCode, string> = {
  UNAUTHENTICATED: "Authentication is required.",
  NOT_JUDGE: "Only judge accounts can access or submit judge scorecards.",
  NOT_ADMIN: "Only administrators can view the full judging matrix.",
  ROUND_TWO_JUDGING_NOT_ACTIVE:
    "Round 2 scoring is only open while the event phase is R2_JUDGING.",
  STARTUP_NOT_JUDGEABLE:
    "This team does not have a READY Round 2 startup eligible for judging.",
  INVALID_PROTOTYPE_SCORE: "Prototype score must be between 0 and 10.",
  INVALID_EXECUTION_SCORE: "Execution score must be between 0 and 5.",
  INVALID_BUSINESS_SCORE: "Business score must be between 0 and 5.",
  INVALID_FINANCE_SCORE: "Finance score must be between 0 and 5.",
  INVALID_PITCH_SCORE: "Pitch score must be between 0 and 5.",
  JUDGING_ERROR: "Unable to process Round 2 judging operation.",
};

export class JudgingError extends Error {
  readonly code: JudgingErrorCode;

  constructor(code: JudgingErrorCode, message?: string) {
    super(message ?? ERROR_MESSAGES[code]);
    this.name = "JudgingError";
    this.code = code;
  }
}

export function mapJudgingRpcError(rawMessage?: string | null): {
  code: JudgingErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = (Object.keys(ERROR_MESSAGES) as JudgingErrorCode[]).sort(
    (a, b) => b.length - a.length
  );

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "JUDGING_ERROR",
    message: ERROR_MESSAGES.JUDGING_ERROR,
  };
}

function roundTo2(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

/**
 * Client-side preview total (0..30). Authoritative total is computed by PostgreSQL.
 */
export function computeRubricPreviewTotal(
  rubric: RoundTwoRubric
): number | null {
  const values = [
    rubric.prototype,
    rubric.execution,
    rubric.business,
    rubric.finance,
    rubric.pitch,
  ];
  if (values.some((v) => !Number.isFinite(v))) {
    return null;
  }
  if (
    rubric.prototype < 0 ||
    rubric.prototype > 10 ||
    rubric.execution < 0 ||
    rubric.execution > 5 ||
    rubric.business < 0 ||
    rubric.business > 5 ||
    rubric.finance < 0 ||
    rubric.finance > 5 ||
    rubric.pitch < 0 ||
    rubric.pitch > 5
  ) {
    return null;
  }

  return roundTo2(
    roundTo2(rubric.prototype) +
      roundTo2(rubric.execution) +
      roundTo2(rubric.business) +
      roundTo2(rubric.finance) +
      roundTo2(rubric.pitch)
  );
}

function toNum(value: unknown, fallback = 0): number {
  if (typeof value === "number" && Number.isFinite(value)) {
    return value;
  }
  if (typeof value === "string" && value.trim() !== "") {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) {
      return parsed;
    }
  }
  return fallback;
}

function parseScore(raw: unknown): RoundTwoJudgeScore | null {
  if (!raw || typeof raw !== "object") {
    return null;
  }
  const s = raw as Record<string, unknown>;
  return {
    prototype: toNum(s.prototype),
    execution: toNum(s.execution),
    business: toNum(s.business),
    finance: toNum(s.finance),
    pitch: toNum(s.pitch),
    totalScore: toNum(s.total_score),
    updatedAt: String(s.updated_at ?? ""),
  };
}

export function parseRoundTwoJudgeSubmission(
  raw: unknown
): RoundTwoJudgeSubmission {
  if (!raw || typeof raw !== "object") {
    throw new JudgingError("JUDGING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.id !== "string" ||
    typeof obj.judge_id !== "string" ||
    typeof obj.team_id !== "string" ||
    typeof obj.round_section !== "string"
  ) {
    throw new JudgingError("JUDGING_ERROR");
  }

  return {
    id: obj.id,
    judgeId: obj.judge_id,
    teamId: obj.team_id,
    roundSection: obj.round_section,
    prototype: toNum(obj.prototype),
    execution: toNum(obj.execution),
    business: toNum(obj.business),
    finance: toNum(obj.finance),
    pitch: toNum(obj.pitch),
    totalScore: toNum(obj.total_score),
    updatedAt: String(obj.updated_at ?? ""),
    serverNow: String(obj.server_now ?? ""),
  };
}

export function parseJudgeRoundTwoWorkspace(
  raw: unknown
): JudgeRoundTwoWorkspace {
  if (!raw || typeof raw !== "object") {
    throw new JudgingError("JUDGING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.phase !== "string" ||
    typeof obj.server_now !== "string" ||
    typeof obj.is_scoring_active !== "boolean" ||
    typeof obj.total_judgeable !== "number" ||
    typeof obj.scored_count !== "number" ||
    !Array.isArray(obj.startups)
  ) {
    throw new JudgingError("JUDGING_ERROR");
  }

  const startups: JudgeWorkspaceStartup[] = obj.startups.map((entry) => {
    const s = entry as Record<string, unknown>;
    return {
      startupId: String(s.startup_id ?? ""),
      teamId: String(s.team_id ?? ""),
      teamName: String(s.team_name ?? ""),
      domain: String(s.domain ?? ""),
      name: String(s.name ?? ""),
      tagline: typeof s.tagline === "string" ? s.tagline : null,
      description: typeof s.description === "string" ? s.description : "",
      demoUrl: typeof s.demo_url === "string" ? s.demo_url : null,
      deckUrl: typeof s.deck_url === "string" ? s.deck_url : null,
      preMoneyVal: toNum(s.pre_money_val),
      maxEquityPct: toNum(s.max_equity_pct),
      postMoneyVal: toNum(s.post_money_val),
      targetInvestment: toNum(s.target_investment),
      minInvestmentEc: toNum(s.min_investment_ec),
      myScore: parseScore(s.my_score),
    };
  });

  return {
    phase: obj.phase,
    serverNow: obj.server_now,
    isScoringActive: obj.is_scoring_active,
    totalJudgeable: obj.total_judgeable,
    scoredCount: obj.scored_count,
    startups,
  };
}

export function parseAdminJudgingMatrix(raw: unknown): AdminJudgingMatrix {
  if (!raw || typeof raw !== "object") {
    throw new JudgingError("JUDGING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.phase !== "string" ||
    typeof obj.server_now !== "string" ||
    typeof obj.active_judges !== "number" ||
    typeof obj.judgeable_startups !== "number" ||
    typeof obj.expected_scorecards !== "number" ||
    typeof obj.completed_scorecards !== "number" ||
    typeof obj.missing_scorecards !== "number" ||
    !Array.isArray(obj.startups)
  ) {
    throw new JudgingError("JUDGING_ERROR");
  }

  const startups: AdminJudgingStartupRow[] = obj.startups.map((entry) => {
    const r = entry as Record<string, unknown>;
    return {
      teamId: String(r.team_id ?? ""),
      teamName: String(r.team_name ?? ""),
      startupName: String(r.startup_name ?? ""),
      scoresSubmitted: toNum(r.scores_submitted),
      missingJudges: toNum(r.missing_judges),
      avgScore:
        r.avg_score !== null && r.avg_score !== undefined
          ? toNum(r.avg_score)
          : null,
    };
  });

  return {
    phase: obj.phase,
    serverNow: obj.server_now,
    activeJudges: obj.active_judges,
    judgeableStartups: obj.judgeable_startups,
    expectedScorecards: obj.expected_scorecards,
    completedScorecards: obj.completed_scorecards,
    missingScorecards: obj.missing_scorecards,
    startups,
  };
}
