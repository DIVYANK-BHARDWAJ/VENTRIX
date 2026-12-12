import type { EventPhase } from "@/modules/event-state/types";
import type {
  AssessmentBand,
  AwardKey,
  AwardResult,
  FinalistPerformanceMultiplier,
  FinalizationSummary,
  FinalLeaderboardSnapshot,
  FinalStanding,
  JudgeRoundThreeWorkspace,
} from "@/modules/leaderboard/types";

export const ASSESSMENT_BAND_MULTIPLIER: Record<
  AssessmentBand,
  FinalistPerformanceMultiplier
> = {
  EXCEPTIONAL: 2.0,
  STRONG: 1.5,
  MEETS: 1.0,
  WEAK: 0.75,
};

export class FinalScoringError extends Error {
  public readonly code: string;

  public constructor(code: string, message: string) {
    super(message);
    this.name = "FinalScoringError";
    this.code = code;
  }
}

export function mapFinalScoringRpcError(rawMessage: string): {
  readonly code: string;
  readonly message: string;
} {
  if (rawMessage.includes("UNAUTHENTICATED")) {
    return { code: "UNAUTHENTICATED", message: "Authentication is required." };
  }
  if (rawMessage.includes("NOT_ADMIN") || rawMessage.includes("FORBIDDEN")) {
    return {
      code: "FORBIDDEN",
      message: "You do not have permission for this scoring operation.",
    };
  }
  if (rawMessage.includes("NOT_JUDGE")) {
    return {
      code: "NOT_JUDGE",
      message: "Only judges can submit Round 3 scorecards.",
    };
  }
  if (rawMessage.includes("MARKET_NOT_FROZEN")) {
    return {
      code: "MARKET_NOT_FROZEN",
      message: "Freeze and reconcile the market before finalizing results.",
    };
  }
  if (rawMessage.includes("PENDING_OFFERS_EXIST")) {
    return {
      code: "PENDING_OFFERS_EXIST",
      message: "Pending offers must be expired before finalizing results.",
    };
  }
  if (rawMessage.includes("RESERVED_BALANCE_NONZERO")) {
    return {
      code: "RESERVED_BALANCE_NONZERO",
      message:
        "All finalist reserved EC balances must be 0 before finalization.",
    };
  }
  if (rawMessage.includes("MULTIPLIER_NOT_ASSIGNED")) {
    return {
      code: "MULTIPLIER_NOT_ASSIGNED",
      message:
        "Assign an assessment band multiplier to every finalist startup first.",
    };
  }
  if (rawMessage.includes("NO_ACTIVE_JUDGES")) {
    return {
      code: "NO_ACTIVE_JUDGES",
      message: "At least one active judge is required.",
    };
  }
  if (rawMessage.includes("R3_JUDGING_INCOMPLETE")) {
    return {
      code: "R3_JUDGING_INCOMPLETE",
      message:
        "Every active judge must complete Round 3 scores for all finalists.",
    };
  }
  if (rawMessage.includes("NO_QUALIFIED_FINALISTS")) {
    return {
      code: "NO_QUALIFIED_FINALISTS",
      message: "No QUALIFIED_R3 finalists are available.",
    };
  }
  if (rawMessage.includes("COMPETITION_ALREADY_FINALIZED")) {
    return {
      code: "COMPETITION_ALREADY_FINALIZED",
      message: "Competition results are already finalized and immutable.",
    };
  }
  if (rawMessage.includes("COMPETITION_RESULTS_NOT_FINALIZED")) {
    return {
      code: "COMPETITION_RESULTS_NOT_FINALIZED",
      message: "Finalize competition results before publishing.",
    };
  }
  if (rawMessage.includes("INVALID_PHASE")) {
    return {
      code: "INVALID_PHASE",
      message: "Action is not permitted in the current competition phase.",
    };
  }
  return {
    code: "FINAL_SCORING_FAILED",
    message: "Unable to complete final scoring operation.",
  };
}

export function parseFinalLeaderboardSnapshot(
  raw: unknown
): FinalLeaderboardSnapshot {
  const obj = (raw ?? {}) as Record<string, unknown>;
  const standingsRaw = Array.isArray(obj.standings) ? obj.standings : [];
  const awardsRaw = Array.isArray(obj.awards) ? obj.awards : [];

  const standings: FinalStanding[] = standingsRaw.map((item) => {
    const r = item as Record<string, unknown>;
    return {
      teamId: String(r.team_id ?? ""),
      startupId: String(r.startup_id ?? ""),
      teamName: String(r.team_name ?? ""),
      startupName: String(r.startup_name ?? ""),
      domain: String(r.domain ?? ""),
      finalRank: Number(r.final_rank ?? 0),
      round1Score: Number(r.round1_score ?? 0),
      round2Score: Number(r.round2_score ?? 0),
      round3PitchScore: Number(r.round3_pitch_score ?? 0),
      judgeDossierScore: Number(r.judge_dossier_score ?? 0),
      portfolioValue: Number(r.portfolio_value ?? 0),
      portfolioBonus: Number(r.portfolio_bonus ?? 0),
      investmentStrategyScore: Number(r.investment_strategy_score ?? 0),
      performanceScore: Number(r.performance_score ?? 0),
      assessmentBand: String(r.assessment_band ?? "MEETS") as AssessmentBand,
      performanceMultiplier: Number(
        r.performance_multiplier ?? 1.0
      ) as FinalistPerformanceMultiplier,
      grandTotal: Number(r.grand_total ?? 0),
    };
  });

  const awards: AwardResult[] = awardsRaw.map((item) => {
    const a = item as Record<string, unknown>;
    return {
      awardKey: String(a.award_key ?? "CHAMPION") as AwardKey,
      awardTitle: String(a.award_title ?? ""),
      teamId: String(a.team_id ?? ""),
      startupId: String(a.startup_id ?? ""),
      teamName: String(a.team_name ?? ""),
      startupName: String(a.startup_name ?? ""),
      metricValue: Number(a.metric_value ?? 0),
    };
  });

  return {
    published: Boolean(obj.published),
    finalized: Boolean(obj.finalized),
    phase: String(obj.phase ?? "LOBBY") as EventPhase,
    standings,
    awards,
  };
}

export function parseFinalizationSummary(raw: unknown): FinalizationSummary {
  const obj = (raw ?? {}) as Record<string, unknown>;
  return {
    alreadyFinalized: Boolean(obj.already_finalized),
    finalizationId: String(obj.finalization_id ?? ""),
    finalistCount: Number(obj.finalist_count ?? 0),
    activeJudgeCount: Number(obj.active_judge_count ?? 0),
    pMin: Number(obj.p_min ?? 0),
    pMax: Number(obj.p_max ?? 0),
    finalizedAt: String(obj.finalized_at ?? ""),
  };
}

export function parseJudgeRoundThreeWorkspace(
  raw: unknown
): JudgeRoundThreeWorkspace {
  const obj = (raw ?? {}) as Record<string, unknown>;
  const finalistsRaw = Array.isArray(obj.finalists) ? obj.finalists : [];
  return {
    phase: String(obj.phase ?? "LOBBY") as EventPhase,
    finalized: Boolean(obj.finalized),
    finalists: finalistsRaw.map((item) => {
      const f = item as Record<string, unknown>;
      const rats = Array.isArray(f.dossier_rationales)
        ? f.dossier_rationales
        : [];
      return {
        teamId: String(f.team_id ?? ""),
        teamName: String(f.team_name ?? ""),
        domain: String(f.domain ?? ""),
        startupId: String(f.startup_id ?? ""),
        startupName: String(f.startup_name ?? ""),
        tagline: (f.tagline as string | null) ?? null,
        demoUrl: (f.demo_url as string | null) ?? null,
        deckUrl: (f.deck_url as string | null) ?? null,
        assessmentBand: (f.assessment_band as AssessmentBand | null) ?? null,
        multiplier: Number(f.multiplier ?? 1.0),
        dossierDealCount: Number(f.dossier_deal_count ?? 0),
        dossierUniqueSectors: Number(f.dossier_unique_sectors ?? 0),
        dossierRationales: rats.map((r) => {
          const rr = r as Record<string, unknown>;
          return {
            targetDomain: String(rr.target_domain ?? ""),
            rationale: String(rr.rationale ?? ""),
          };
        }),
        myPitchScore:
          f.my_pitch_score === null || f.my_pitch_score === undefined
            ? null
            : Number(f.my_pitch_score),
        myPerformanceScore:
          f.my_performance_score === null ||
          f.my_performance_score === undefined
            ? null
            : Number(f.my_performance_score),
        myDossierScore:
          f.my_dossier_score === null || f.my_dossier_score === undefined
            ? null
            : Number(f.my_dossier_score),
      };
    }),
  };
}
