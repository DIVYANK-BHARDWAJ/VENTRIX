import type {
  AdminActionAvailability,
  AdminAuditEvent,
  AdminAuditEventType,
  AdminControlTowerSnapshot,
  AdminJudgeSummary,
  AdminOperationalWarning,
  AdminPhaseStatus,
  AdminRoundOneSummary,
  AdminRoundThreeSummary,
  AdminRoundTwoSummary,
  AdminTeamCounts,
} from "@/modules/admin/types";
import type { EventPhase } from "@/modules/event-state/types";
import { getNextEventPhase } from "@/modules/event-state/utils/transitions";
import type { ArenaPitchPhase } from "@/modules/round-three/types";

export class AdminControlError extends Error {
  public readonly code: string;

  public constructor(code: string, message: string) {
    super(message);
    this.name = "AdminControlError";
    this.code = code;
  }
}

export function mapAdminRpcError(rawMessage: string): {
  readonly code: string;
  readonly message: string;
} {
  if (rawMessage.includes("UNAUTHENTICATED")) {
    return { code: "UNAUTHENTICATED", message: "Authentication is required." };
  }
  if (rawMessage.includes("NOT_ADMIN")) {
    return {
      code: "NOT_ADMIN",
      message: "Only administrators can access the Control Tower.",
    };
  }
  if (rawMessage.includes("NO_ACTIVE_JUDGES")) {
    return {
      code: "NO_ACTIVE_JUDGES",
      message:
        "At least one active judge is required before finalizing Round 2.",
    };
  }
  if (rawMessage.includes("JUDGING_INCOMPLETE")) {
    return {
      code: "JUDGING_INCOMPLETE",
      message: "Required judge scorecards are still missing.",
    };
  }
  if (rawMessage.includes("ROUND_ONE_NOT_FINALIZED")) {
    return {
      code: "ROUND_ONE_NOT_FINALIZED",
      message: "Finalize Round 1 before advancing to Round 2.",
    };
  }
  if (rawMessage.includes("ROUND_TWO_NOT_FINALIZED")) {
    return {
      code: "ROUND_TWO_NOT_FINALIZED",
      message: "Finalize Round 2 before advancing to Round 3.",
    };
  }
  if (rawMessage.includes("R2_DEADLINE_NOT_SET")) {
    return {
      code: "R2_DEADLINE_NOT_SET",
      message: "Set a Round 2 submission deadline first.",
    };
  }
  if (rawMessage.includes("R2_SUBMISSION_WINDOW_OPEN")) {
    return {
      code: "R2_SUBMISSION_WINDOW_OPEN",
      message: "Round 2 submission window is still open.",
    };
  }
  if (rawMessage.includes("NO_QUALIFIED_FINALISTS")) {
    return {
      code: "NO_QUALIFIED_FINALISTS",
      message: "No QUALIFIED_R3 finalists are available.",
    };
  }
  if (rawMessage.includes("PITCH_ORDER_IMMUTABLE")) {
    return {
      code: "PITCH_ORDER_IMMUTABLE",
      message: "Pitch order is immutable once initialized.",
    };
  }
  if (
    rawMessage.includes("INVALID_PHASE") ||
    rawMessage.includes("INVALID_TRANSITION")
  ) {
    return {
      code: "INVALID_PHASE",
      message: "This action is not valid in the current competition phase.",
    };
  }
  return {
    code: "ADMIN_OPERATION_FAILED",
    message: "Unable to complete the admin operation safely.",
  };
}

export function deriveAdminWarnings(input: {
  readonly phaseStatus: AdminPhaseStatus;
  readonly roundOne: AdminRoundOneSummary;
  readonly roundTwo: AdminRoundTwoSummary;
  readonly judging: AdminJudgeSummary;
  readonly roundThree: AdminRoundThreeSummary;
}): readonly AdminOperationalWarning[] {
  const { phaseStatus, roundOne, roundTwo, judging, roundThree } = input;
  const warnings: AdminOperationalWarning[] = [];

  if (phaseStatus.phase === "R1_ELIMINATION_LOCKED" && !roundOne.finalized) {
    warnings.push({
      code: "ROUND_ONE_NOT_FINALIZED",
      severity: "critical",
      title: "Round 1 Not Finalized",
      message:
        "Finalize Round 1 elimination and scoring before transitioning to R2_BUILD.",
    });
  }

  if (phaseStatus.phase === "R2_BUILD" && !roundTwo.deadline) {
    warnings.push({
      code: "ROUND_TWO_DEADLINE_NOT_SET",
      severity: "warning",
      title: "Round 2 Deadline Not Set",
      message:
        "Configure the Round 2 submission deadline before moving to judging.",
    });
  }

  if (
    (phaseStatus.phase === "R2_BUILD" || phaseStatus.phase === "R2_JUDGING") &&
    roundTwo.incompleteSubmissions > 0
  ) {
    warnings.push({
      code: "ROUND_TWO_SUBMISSIONS_INCOMPLETE",
      severity: "info",
      title: "Incomplete Round 2 Submissions",
      message: `${roundTwo.incompleteSubmissions} qualified team(s) are currently INCOMPLETE and excluded from judging.`,
    });
  }

  if (phaseStatus.phase === "R2_JUDGING" && judging.activeJudges === 0) {
    warnings.push({
      code: "NO_ACTIVE_JUDGES",
      severity: "critical",
      title: "No Active Judges",
      message: "At least one JUDGE profile is required to score Round 2.",
    });
  } else if (
    phaseStatus.phase === "R2_JUDGING" &&
    !roundTwo.finalized &&
    judging.missingScorecards > 0
  ) {
    warnings.push({
      code: "JUDGING_INCOMPLETE",
      severity: "warning",
      title: "Judging Incomplete",
      message: `${judging.missingScorecards} judge scorecard(s) are still missing (${judging.completedScorecards}/${judging.requiredScorecards}).`,
    });
  }

  if (
    (phaseStatus.phase === "R2_JUDGING" ||
      phaseStatus.phase === "R3_ARENA_LIVE") &&
    roundThree.qualifiedR3 > 0 &&
    !roundThree.walletsInitialized
  ) {
    warnings.push({
      code: "R3_WALLETS_NOT_INITIALIZED",
      severity: "critical",
      title: "Round 3 Wallets Not Initialized",
      message: "Initialize Round 3 EC wallets for qualified finalists.",
    });
  }

  if (
    (phaseStatus.phase === "R2_JUDGING" ||
      phaseStatus.phase === "R3_ARENA_LIVE") &&
    roundThree.qualifiedR3 > 0 &&
    !roundThree.pitchSequenceInitialized
  ) {
    warnings.push({
      code: "R3_PITCH_SEQUENCE_NOT_INITIALIZED",
      severity: "warning",
      title: "Pitch Sequence Not Initialized",
      message:
        "Initialize the deterministic Round 3 pitch order before starting pitches.",
    });
  }

  if (
    phaseStatus.phase === "R3_ARENA_LIVE" &&
    roundThree.market.pendingOffers > 0
  ) {
    warnings.push({
      code: "R3_PENDING_OFFERS",
      severity: "info",
      title: "Pending Offers Active",
      message: `${roundThree.market.pendingOffers} pending offer(s) are currently in escrow.`,
    });
  }

  if (
    phaseStatus.phase === "R3_ARENA_LIVE" &&
    roundThree.pitchStage !== "IDLE" &&
    roundThree.pitchEndsAt !== null &&
    Date.parse(phaseStatus.serverNow) > Date.parse(roundThree.pitchEndsAt)
  ) {
    warnings.push({
      code: "STALE_PITCH_STATE",
      severity: "warning",
      title: "Pitch Stage Timer Elapsed",
      message: `Current ${roundThree.pitchStage} window has elapsed; advance or close the slot.`,
    });
  }

  if (
    phaseStatus.phase === "R3_ARENA_LIVE" &&
    !roundThree.market.marketFrozen
  ) {
    warnings.push({
      code: "R3_MARKET_NOT_FROZEN",
      severity: "info",
      title: "Market Live",
      message:
        "Freeze & reconcile the market once all Round 3 pitches conclude.",
    });
  }

  return warnings;
}

export function deriveAdminActionAvailability(input: {
  readonly phaseStatus: AdminPhaseStatus;
  readonly roundOne: AdminRoundOneSummary;
  readonly roundTwo: AdminRoundTwoSummary;
  readonly judging: AdminJudgeSummary;
  readonly roundThree: AdminRoundThreeSummary;
}): readonly AdminActionAvailability[] {
  const { phaseStatus, roundOne, roundTwo, judging, roundThree } = input;
  const { phase } = phaseStatus;
  const hasFinalists = roundThree.qualifiedR3 > 0;

  return [
    {
      action: "START_ROUND_1",
      label: "Start Round 1",
      available: phase === "LOBBY",
      alreadyCompleted: phase !== "LOBBY",
      blockedReason: phase === "LOBBY" ? null : "Round 1 has already started.",
      requiresConfirmation: false,
    },
    {
      action: "LOCK_ROUND_1",
      label: "Lock Round 1",
      available: phase === "R1_ACTIVE",
      alreadyCompleted: phase !== "LOBBY" && phase !== "R1_ACTIVE",
      blockedReason:
        phase === "R1_ACTIVE" ? null : "Available only during R1_ACTIVE.",
      requiresConfirmation: true,
    },
    {
      action: "FINALIZE_ROUND_1",
      label: "Finalize Round 1",
      available: phase === "R1_ELIMINATION_LOCKED" && !roundOne.finalized,
      alreadyCompleted: roundOne.finalized,
      blockedReason: roundOne.finalized
        ? "Round 1 is already finalized."
        : phase !== "R1_ELIMINATION_LOCKED"
          ? "Lock Round 1 first (R1_ELIMINATION_LOCKED)."
          : null,
      requiresConfirmation: true,
    },
    {
      action: "MOVE_TO_R2_BUILD",
      label: "Move to R2 Build",
      available: phase === "R1_ELIMINATION_LOCKED" && roundOne.finalized,
      alreadyCompleted:
        phase === "R2_BUILD" ||
        phase === "R2_JUDGING" ||
        phase === "R3_ARENA_LIVE" ||
        phase === "R3_MARKET_FROZEN" ||
        phase === "RESULTS_PUBLISHED",
      blockedReason:
        phase !== "R1_ELIMINATION_LOCKED"
          ? "Requires R1_ELIMINATION_LOCKED."
          : !roundOne.finalized
            ? "Finalize Round 1 first."
            : null,
      requiresConfirmation: false,
    },
    {
      action: "SET_R2_DEADLINE",
      label: "Set R2 Deadline",
      available: phase === "R2_BUILD",
      alreadyCompleted: false,
      blockedReason:
        phase === "R2_BUILD" ? null : "Available only during R2_BUILD.",
      requiresConfirmation: false,
    },
    {
      action: "MOVE_TO_R2_JUDGING",
      label: "Move to R2 Judging",
      available:
        phase === "R2_BUILD" &&
        Boolean(roundTwo.deadline) &&
        roundTwo.deadlineExpired,
      alreadyCompleted:
        phase === "R2_JUDGING" ||
        phase === "R3_ARENA_LIVE" ||
        phase === "R3_MARKET_FROZEN" ||
        phase === "RESULTS_PUBLISHED",
      blockedReason:
        phase !== "R2_BUILD"
          ? "Requires R2_BUILD."
          : !roundTwo.deadline
            ? "Set Round 2 deadline first."
            : !roundTwo.deadlineExpired
              ? "Submission window is still open."
              : null,
      requiresConfirmation: false,
    },
    {
      action: "FINALIZE_ROUND_2",
      label: "Finalize Round 2",
      available:
        phase === "R2_JUDGING" &&
        !roundTwo.finalized &&
        judging.activeJudges > 0 &&
        judging.missingScorecards === 0,
      alreadyCompleted: roundTwo.finalized,
      blockedReason: roundTwo.finalized
        ? "Round 2 is already finalized."
        : phase !== "R2_JUDGING"
          ? "Requires R2_JUDGING."
          : judging.activeJudges === 0
            ? "No active judges configured."
            : judging.missingScorecards > 0
              ? `${judging.missingScorecards} judge scorecard(s) are still missing.`
              : null,
      requiresConfirmation: true,
    },
    {
      action: "MOVE_TO_R3_ARENA",
      label: "Move to R3 Arena",
      available: phase === "R2_JUDGING" && roundTwo.finalized,
      alreadyCompleted:
        phase === "R3_ARENA_LIVE" ||
        phase === "R3_MARKET_FROZEN" ||
        phase === "RESULTS_PUBLISHED",
      blockedReason:
        phase !== "R2_JUDGING"
          ? "Requires R2_JUDGING."
          : !roundTwo.finalized
            ? "Finalize Round 2 first."
            : null,
      requiresConfirmation: false,
    },
    {
      action: "INITIALIZE_WALLETS",
      label: "Initialize Wallets",
      available:
        (phase === "R2_JUDGING" || phase === "R3_ARENA_LIVE") &&
        hasFinalists &&
        !roundThree.walletsInitialized,
      alreadyCompleted: roundThree.walletsInitialized,
      blockedReason: roundThree.walletsInitialized
        ? "Wallets are already initialized."
        : !hasFinalists
          ? "No QUALIFIED_R3 finalists available."
          : phase !== "R2_JUDGING" && phase !== "R3_ARENA_LIVE"
            ? "Requires R2_JUDGING or R3_ARENA_LIVE."
            : null,
      requiresConfirmation: false,
    },
    {
      action: "INITIALIZE_PITCH_ORDER",
      label: "Initialize Pitch Order",
      available:
        (phase === "R2_JUDGING" || phase === "R3_ARENA_LIVE") &&
        hasFinalists &&
        !roundThree.pitchSequenceInitialized,
      alreadyCompleted: roundThree.pitchSequenceInitialized,
      blockedReason: roundThree.pitchSequenceInitialized
        ? "Pitch order is already initialized."
        : !hasFinalists
          ? "No QUALIFIED_R3 finalists available."
          : phase !== "R2_JUDGING" && phase !== "R3_ARENA_LIVE"
            ? "Requires R2_JUDGING or R3_ARENA_LIVE."
            : null,
      requiresConfirmation: false,
    },
    {
      action: "START_PITCH",
      label: "Start Pitch",
      available:
        phase === "R3_ARENA_LIVE" &&
        hasFinalists &&
        roundThree.pitchStage === "IDLE" &&
        roundThree.completedPitches < roundThree.qualifiedR3,
      alreadyCompleted:
        hasFinalists && roundThree.completedPitches >= roundThree.qualifiedR3,
      blockedReason:
        phase !== "R3_ARENA_LIVE"
          ? "Requires R3_ARENA_LIVE."
          : !hasFinalists
            ? "No QUALIFIED_R3 finalists."
            : roundThree.pitchStage !== "IDLE"
              ? "A pitch slot is currently active."
              : null,
      requiresConfirmation: false,
    },
    {
      action: "ADVANCE_PITCH",
      label: "Advance Stage",
      available: phase === "R3_ARENA_LIVE" && roundThree.pitchStage !== "IDLE",
      alreadyCompleted: false,
      blockedReason:
        phase !== "R3_ARENA_LIVE" || roundThree.pitchStage === "IDLE"
          ? "Start a pitch slot first."
          : null,
      requiresConfirmation: false,
    },
    {
      action: "NEXT_PITCH",
      label: "Next Pitch",
      available: phase === "R3_ARENA_LIVE" && roundThree.pitchStage !== "IDLE",
      alreadyCompleted: false,
      blockedReason:
        phase !== "R3_ARENA_LIVE" || roundThree.pitchStage === "IDLE"
          ? "No active pitch slot."
          : null,
      requiresConfirmation: false,
    },
    {
      action: "FREEZE_MARKET",
      label: "Freeze & Reconcile Market",
      available: phase === "R3_ARENA_LIVE",
      alreadyCompleted:
        phase === "R3_MARKET_FROZEN" || phase === "RESULTS_PUBLISHED",
      blockedReason:
        phase === "R3_MARKET_FROZEN" || phase === "RESULTS_PUBLISHED"
          ? "Market is already frozen."
          : "Requires R3_ARENA_LIVE.",
      requiresConfirmation: true,
    },
    {
      action: "PUBLISH_RESULTS",
      label: "Publish Results",
      available: false,
      alreadyCompleted: phase === "RESULTS_PUBLISHED",
      blockedReason:
        "Final portfolio valuation & awards belong to Phase EWE-014.",
      requiresConfirmation: true,
    },
  ];
}

export function parseAdminControlTowerSnapshot(
  raw: unknown
): AdminControlTowerSnapshot {
  const obj = (raw ?? {}) as Record<string, unknown>;
  const psRaw = (obj.phase_status ?? {}) as Record<string, unknown>;
  const tcRaw = (obj.team_counts ?? {}) as Record<string, unknown>;
  const r1Raw = (obj.round_one ?? {}) as Record<string, unknown>;
  const r2Raw = (obj.round_two ?? {}) as Record<string, unknown>;
  const jRaw = (obj.judging ?? {}) as Record<string, unknown>;
  const r3Raw = (obj.round_three ?? {}) as Record<string, unknown>;
  const mRaw = (r3Raw.market ?? {}) as Record<string, unknown>;
  const auditRaw = Array.isArray(obj.audit_timeline) ? obj.audit_timeline : [];

  const phase = String(psRaw.phase ?? "LOBBY") as EventPhase;
  const phaseStatus: AdminPhaseStatus = {
    phase,
    nextPhase: getNextEventPhase(phase),
    walletsFrozen: Boolean(psRaw.wallets_frozen),
    serverNow: String(psRaw.server_now ?? new Date().toISOString()),
    updatedAt: String(psRaw.updated_at ?? new Date().toISOString()),
    r1AdvanceLimit: Number(psRaw.r1_advance_limit ?? 12),
    r2AdvanceLimit: Number(psRaw.r2_advance_limit ?? 10),
  };

  const teamCounts: AdminTeamCounts = {
    totalTeams: Number(tcRaw.total_teams ?? 0),
    activeR1: Number(tcRaw.active_r1 ?? 0),
    qualifiedR2: Number(tcRaw.qualified_r2 ?? 0),
    eliminatedR1: Number(tcRaw.eliminated_r1 ?? 0),
    qualifiedR3: Number(tcRaw.qualified_r3 ?? 0),
    eliminatedR2: Number(tcRaw.eliminated_r2 ?? 0),
  };

  const roundOne: AdminRoundOneSummary = {
    currentTurn: Number(r1Raw.current_turn ?? 0),
    turnEndsAt: (r1Raw.turn_ends_at as string | null) ?? null,
    finalized: Boolean(r1Raw.finalized),
    finalizedAt: (r1Raw.finalized_at as string | null) ?? null,
    entrants: Number(r1Raw.entrants ?? 0),
    survivors: Number(r1Raw.survivors ?? 0),
    bankrupt: Number(r1Raw.bankrupt ?? 0),
    qualified: Number(r1Raw.qualified ?? 0),
    eliminatedByRank: Number(r1Raw.eliminated_by_rank ?? 0),
    advanceLimit: Number(r1Raw.advance_limit ?? phaseStatus.r1AdvanceLimit),
  };

  const deadline = (r2Raw.deadline as string | null) ?? null;
  const deadlineExpired = Boolean(
    deadline && Date.parse(phaseStatus.serverNow) >= Date.parse(deadline)
  );

  const roundTwo: AdminRoundTwoSummary = {
    deadline,
    deadlineExpired,
    qualifiedTeams: Number(r2Raw.qualified_teams ?? 0),
    startupsCreated: Number(r2Raw.startups_created ?? 0),
    readySubmissions: Number(r2Raw.ready_submissions ?? 0),
    incompleteSubmissions: Number(r2Raw.incomplete_submissions ?? 0),
    finalized: Boolean(r2Raw.finalized),
    finalizedAt: (r2Raw.finalized_at as string | null) ?? null,
    qualifiedR3: Number(r2Raw.qualified_r3 ?? teamCounts.qualifiedR3),
  };

  const requiredScorecards = Number(jRaw.required_scorecards ?? 0);
  const completedScorecards = Number(jRaw.completed_scorecards ?? 0);
  const missingScorecards = Math.max(
    0,
    requiredScorecards - completedScorecards
  );
  const progressPct =
    requiredScorecards > 0
      ? Math.min(
          100,
          Math.round((completedScorecards / requiredScorecards) * 100)
        )
      : 0;

  const judging: AdminJudgeSummary = {
    activeJudges: Number(jRaw.active_judges ?? 0),
    judgeableStartups: Number(jRaw.judgeable_startups ?? 0),
    requiredScorecards,
    completedScorecards,
    missingScorecards,
    progressPct,
  };

  const roundThree: AdminRoundThreeSummary = {
    qualifiedR3: Number(r3Raw.qualified_r3 ?? teamCounts.qualifiedR3),
    walletsInitialized: Boolean(r3Raw.wallets_initialized),
    walletsInitializedAt:
      (r3Raw.wallets_initialized_at as string | null) ?? null,
    walletAmountEc: Number(r3Raw.wallet_amount_ec ?? 0),
    walletTotalFundingEc: Number(r3Raw.wallet_total_funding_ec ?? 0),
    pitchSequenceInitialized: Boolean(r3Raw.pitch_sequence_initialized),
    pitchSequenceInitializedAt:
      (r3Raw.pitch_sequence_initialized_at as string | null) ?? null,
    pitchSequenceCount: Number(r3Raw.pitch_sequence_count ?? 0),
    pitchPosition: Number(r3Raw.pitch_position ?? 0),
    activeStartupId: (r3Raw.active_startup_id as string | null) ?? null,
    activeStartupName: (r3Raw.active_startup_name as string | null) ?? null,
    pitchStage: String(r3Raw.pitch_stage ?? "IDLE") as ArenaPitchPhase,
    pitchStartedAt: (r3Raw.pitch_started_at as string | null) ?? null,
    pitchEndsAt: (r3Raw.pitch_ends_at as string | null) ?? null,
    completedPitches: Number(r3Raw.completed_pitches ?? 0),
    market: {
      pendingOffers: Number(mRaw.pending_offers ?? 0),
      acceptedOffers: Number(mRaw.accepted_offers ?? 0),
      expiredOffers: Number(mRaw.expired_offers ?? 0),
      totalAvailableEc: Number(mRaw.total_available_ec ?? 0),
      totalReservedEc: Number(mRaw.total_reserved_ec ?? 0),
      marketFrozen: Boolean(mRaw.market_frozen ?? phaseStatus.walletsFrozen),
    },
  };

  const auditTimeline: AdminAuditEvent[] = auditRaw.map((item) => {
    const row = item as Record<string, unknown>;
    return {
      id: String(row.id ?? ""),
      eventType: String(
        row.event_type ?? "PHASE_TRANSITION"
      ) as AdminAuditEventType,
      summary: String(row.summary ?? ""),
      actorUserId: (row.actor_user_id as string | null) ?? null,
      actorLabel: String(row.actor_label ?? "System"),
      occurredAt: String(row.occurred_at ?? ""),
    };
  });

  const warnings = deriveAdminWarnings({
    phaseStatus,
    roundOne,
    roundTwo,
    judging,
    roundThree,
  });

  const actions = deriveAdminActionAvailability({
    phaseStatus,
    roundOne,
    roundTwo,
    judging,
    roundThree,
  });

  return {
    phaseStatus,
    teamCounts,
    roundOne,
    roundTwo,
    judging,
    roundThree,
    warnings,
    actions,
    auditTimeline,
  };
}
