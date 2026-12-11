import type {
  RoundTwoDerivedValuation,
  RoundTwoErrorCode,
  RoundTwoJudgeableSet,
  RoundTwoJudgeableStartup,
  RoundTwoReadinessSummary,
  RoundTwoReadinessTeam,
  RoundTwoStartupSubmission,
  RoundTwoSubmissionState,
} from "@/modules/round-two/types";

const ERROR_MESSAGES: Record<RoundTwoErrorCode, string> = {
  UNAUTHENTICATED: "Authentication is required.",
  NOT_PARTICIPANT: "Only participant accounts can manage startup submissions.",
  NOT_ADMIN: "Only administrators can perform this Round 2 operation.",
  TEAM_REQUIRED: "You must join a team before accessing Round 2.",
  TEAM_NOT_QUALIFIED:
    "Only teams qualified for Round 2 (QUALIFIED_R2) can submit a startup.",
  ROUND_TWO_NOT_ACTIVE:
    "Round 2 startup submissions are only editable during R2_BUILD.",
  SUBMISSION_DEADLINE_PASSED:
    "The Round 2 submission deadline has passed. Submissions are locked.",
  INVALID_STARTUP_NAME: "Startup name must be between 2 and 120 characters.",
  INVALID_TAGLINE: "Tagline must be at most 180 characters.",
  INVALID_DESCRIPTION: "Description must be at most 2000 characters.",
  INVALID_DEMO_URL:
    "MVP/Demo URL must use https:// (or http://localhost for local testing).",
  INVALID_DECK_URL:
    "Pitch deck URL must use https:// (or http://localhost for local testing).",
  INVALID_PRE_MONEY_VAL: "Pre-money valuation must be greater than 0 EC.",
  INVALID_EQUITY_PCT: "Maximum equity pool must be between 1% and 49%.",
  INVALID_MIN_INVESTMENT:
    "Minimum acceptable investment must be at least 50 EC.",
  MIN_INVESTMENT_EXCEEDS_TARGET:
    "Minimum acceptable investment cannot exceed target investment (post-money minus pre-money).",
  INVALID_DEADLINE: "Deadline must be in the future relative to server time.",
  INVALID_PHASE: "Round 2 deadline can only be set during R2_BUILD.",
  NOT_AUTHORIZED:
    "Only judges or administrators can access judgeable startups.",
  ROUND_TWO_JUDGING_NOT_ACTIVE:
    "Judgeable startups are available starting in R2_JUDGING.",
  ROUND_TWO_ERROR: "Unable to process Round 2 startup operation.",
};

export class RoundTwoError extends Error {
  readonly code: RoundTwoErrorCode;

  constructor(code: RoundTwoErrorCode, message?: string) {
    super(message ?? ERROR_MESSAGES[code]);
    this.name = "RoundTwoError";
    this.code = code;
  }
}

export function mapRoundTwoRpcError(rawMessage?: string | null): {
  code: RoundTwoErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = Object.keys(ERROR_MESSAGES) as RoundTwoErrorCode[];

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "ROUND_TWO_ERROR",
    message: ERROR_MESSAGES.ROUND_TWO_ERROR,
  };
}

function roundTo2(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

/**
 * Client-side preview calculator mirroring the authoritative PostgreSQL
 * generated column formula. Never used as authoritative persisted data.
 */
export function computePreviewValuation(
  preMoneyVal: number,
  maxEquityPct: number
): RoundTwoDerivedValuation | null {
  if (
    !Number.isFinite(preMoneyVal) ||
    !Number.isFinite(maxEquityPct) ||
    preMoneyVal <= 0 ||
    maxEquityPct < 1 ||
    maxEquityPct > 49
  ) {
    return null;
  }

  const preMoney = roundTo2(preMoneyVal);
  const equity = roundTo2(maxEquityPct);
  const postMoney = roundTo2(preMoney / (1 - equity / 100));
  const targetInvestment = roundTo2(postMoney - preMoney);
  const founderEquityPct = roundTo2(100 - equity);

  return {
    preMoneyVal: preMoney,
    maxEquityPct: equity,
    postMoneyVal: postMoney,
    targetInvestment,
    founderEquityPct,
  };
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

export function parseRoundTwoStartup(raw: unknown): RoundTwoStartupSubmission {
  if (!raw || typeof raw !== "object") {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.id !== "string" ||
    typeof obj.team_id !== "string" ||
    typeof obj.name !== "string" ||
    typeof obj.created_at !== "string" ||
    typeof obj.updated_at !== "string" ||
    typeof obj.server_now !== "string"
  ) {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }

  return {
    id: obj.id,
    teamId: obj.team_id,
    name: obj.name,
    tagline: typeof obj.tagline === "string" ? obj.tagline : null,
    description: typeof obj.description === "string" ? obj.description : "",
    demoUrl: typeof obj.demo_url === "string" ? obj.demo_url : null,
    deckUrl: typeof obj.deck_url === "string" ? obj.deck_url : null,
    preMoneyVal: toNum(obj.pre_money_val),
    maxEquityPct: toNum(obj.max_equity_pct),
    remainingEquityPct: toNum(obj.remaining_equity_pct),
    postMoneyVal: toNum(obj.post_money_val),
    targetInvestment: toNum(obj.target_investment),
    founderEquityPct: toNum(obj.founder_equity_pct),
    minInvestmentEc: toNum(obj.min_investment_ec),
    readinessStatus: obj.readiness_status === "READY" ? "READY" : "INCOMPLETE",
    createdAt: obj.created_at,
    updatedAt: obj.updated_at,
    serverNow: obj.server_now,
  };
}

export function parseRoundTwoSubmissionState(
  raw: unknown
): RoundTwoSubmissionState {
  if (!raw || typeof raw !== "object") {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.team_id !== "string" ||
    typeof obj.team_name !== "string" ||
    typeof obj.team_status !== "string" ||
    typeof obj.phase !== "string" ||
    typeof obj.server_now !== "string" ||
    typeof obj.is_editable !== "boolean"
  ) {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }

  return {
    teamId: obj.team_id,
    teamName: obj.team_name,
    teamStatus: obj.team_status,
    phase: obj.phase,
    r2SubmissionEndsAt:
      typeof obj.r2_submission_ends_at === "string"
        ? obj.r2_submission_ends_at
        : null,
    serverNow: obj.server_now,
    isEditable: obj.is_editable,
    startup: obj.startup ? parseRoundTwoStartup(obj.startup) : null,
  };
}

export function parseRoundTwoReadinessSummary(
  raw: unknown
): RoundTwoReadinessSummary {
  if (!raw || typeof raw !== "object") {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.phase !== "string" ||
    typeof obj.server_now !== "string" ||
    typeof obj.qualified_teams !== "number" ||
    typeof obj.startups_created !== "number" ||
    typeof obj.ready_submissions !== "number" ||
    typeof obj.incomplete_submissions !== "number" ||
    !Array.isArray(obj.teams)
  ) {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }

  const teams: RoundTwoReadinessTeam[] = obj.teams.map((entry) => {
    const t = entry as Record<string, unknown>;
    const readiness =
      t.readiness_status === "READY"
        ? "READY"
        : t.readiness_status === "INCOMPLETE"
          ? "INCOMPLETE"
          : "NOT_STARTED";

    return {
      teamId: String(t.team_id ?? ""),
      teamName: String(t.team_name ?? ""),
      domain: String(t.domain ?? ""),
      startupId: typeof t.startup_id === "string" ? t.startup_id : null,
      startupName: typeof t.startup_name === "string" ? t.startup_name : null,
      postMoneyVal:
        t.post_money_val !== null && t.post_money_val !== undefined
          ? toNum(t.post_money_val)
          : null,
      maxEquityPct:
        t.max_equity_pct !== null && t.max_equity_pct !== undefined
          ? toNum(t.max_equity_pct)
          : null,
      minInvestmentEc:
        t.min_investment_ec !== null && t.min_investment_ec !== undefined
          ? toNum(t.min_investment_ec)
          : null,
      readinessStatus: readiness,
      updatedAt: typeof t.updated_at === "string" ? t.updated_at : null,
    };
  });

  return {
    phase: obj.phase,
    r2SubmissionEndsAt:
      typeof obj.r2_submission_ends_at === "string"
        ? obj.r2_submission_ends_at
        : null,
    serverNow: obj.server_now,
    qualifiedTeams: obj.qualified_teams,
    startupsCreated: obj.startups_created,
    readySubmissions: obj.ready_submissions,
    incompleteSubmissions: obj.incomplete_submissions,
    teams,
  };
}

export function parseRoundTwoJudgeableSet(raw: unknown): RoundTwoJudgeableSet {
  if (!raw || typeof raw !== "object") {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.phase !== "string" ||
    typeof obj.server_now !== "string" ||
    typeof obj.count !== "number" ||
    !Array.isArray(obj.startups)
  ) {
    throw new RoundTwoError("ROUND_TWO_ERROR");
  }

  const startups: RoundTwoJudgeableStartup[] = obj.startups.map((entry) => {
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
      founderEquityPct: toNum(s.founder_equity_pct),
      minInvestmentEc: toNum(s.min_investment_ec),
      updatedAt: String(s.updated_at ?? ""),
    };
  });

  return {
    phase: obj.phase,
    serverNow: obj.server_now,
    count: obj.count,
    startups,
  };
}
