import type { EventPhase } from "@/modules/event-state/types";
import type { ArenaPitchPhase } from "@/modules/round-three/types";

export type AdminPhaseStatus = {
  readonly phase: EventPhase;
  readonly nextPhase: EventPhase | null;
  readonly walletsFrozen: boolean;
  readonly serverNow: string;
  readonly updatedAt: string;
  readonly r1AdvanceLimit: number;
  readonly r2AdvanceLimit: number;
};

export type AdminTeamCounts = {
  readonly totalTeams: number;
  readonly activeR1: number;
  readonly qualifiedR2: number;
  readonly eliminatedR1: number;
  readonly qualifiedR3: number;
  readonly eliminatedR2: number;
};

export type AdminRoundOneSummary = {
  readonly currentTurn: number;
  readonly turnEndsAt: string | null;
  readonly finalized: boolean;
  readonly finalizedAt: string | null;
  readonly entrants: number;
  readonly survivors: number;
  readonly bankrupt: number;
  readonly qualified: number;
  readonly eliminatedByRank: number;
  readonly advanceLimit: number;
};

export type AdminRoundTwoSummary = {
  readonly deadline: string | null;
  readonly deadlineExpired: boolean;
  readonly qualifiedTeams: number;
  readonly startupsCreated: number;
  readonly readySubmissions: number;
  readonly incompleteSubmissions: number;
  readonly finalized: boolean;
  readonly finalizedAt: string | null;
  readonly qualifiedR3: number;
};

export type AdminJudgeSummary = {
  readonly activeJudges: number;
  readonly judgeableStartups: number;
  readonly requiredScorecards: number;
  readonly completedScorecards: number;
  readonly missingScorecards: number;
  readonly progressPct: number;
};

export type AdminMarketSummary = {
  readonly pendingOffers: number;
  readonly acceptedOffers: number;
  readonly expiredOffers: number;
  readonly totalAvailableEc: number;
  readonly totalReservedEc: number;
  readonly marketFrozen: boolean;
};

export type AdminRoundThreeSummary = {
  readonly qualifiedR3: number;
  readonly walletsInitialized: boolean;
  readonly walletsInitializedAt: string | null;
  readonly walletAmountEc: number;
  readonly walletTotalFundingEc: number;
  readonly pitchSequenceInitialized: boolean;
  readonly pitchSequenceInitializedAt: string | null;
  readonly pitchSequenceCount: number;
  readonly pitchPosition: number;
  readonly activeStartupId: string | null;
  readonly activeStartupName: string | null;
  readonly pitchStage: ArenaPitchPhase;
  readonly pitchStartedAt: string | null;
  readonly pitchEndsAt: string | null;
  readonly completedPitches: number;
  readonly market: AdminMarketSummary;
};

export type AdminOperationalWarningCode =
  | "ROUND_ONE_NOT_FINALIZED"
  | "ROUND_TWO_DEADLINE_NOT_SET"
  | "ROUND_TWO_SUBMISSIONS_INCOMPLETE"
  | "JUDGING_INCOMPLETE"
  | "NO_ACTIVE_JUDGES"
  | "R3_WALLETS_NOT_INITIALIZED"
  | "R3_PITCH_SEQUENCE_NOT_INITIALIZED"
  | "R3_PENDING_OFFERS"
  | "R3_MARKET_NOT_FROZEN"
  | "STALE_PITCH_STATE";

export type AdminWarningSeverity = "info" | "warning" | "critical";

export type AdminOperationalWarning = {
  readonly code: AdminOperationalWarningCode;
  readonly severity: AdminWarningSeverity;
  readonly title: string;
  readonly message: string;
};

export type AdminAuditEventType =
  | "PHASE_TRANSITION"
  | "R1_FINALIZED"
  | "R2_FINALIZED"
  | "R3_WALLETS_INITIALIZED"
  | "R3_PITCH_SEQUENCE_INITIALIZED";

export type AdminAuditEvent = {
  readonly id: string;
  readonly eventType: AdminAuditEventType;
  readonly summary: string;
  readonly actorUserId: string | null;
  readonly actorLabel: string;
  readonly occurredAt: string;
};

export type AdminActionKey =
  | "START_ROUND_1"
  | "LOCK_ROUND_1"
  | "FINALIZE_ROUND_1"
  | "MOVE_TO_R2_BUILD"
  | "SET_R2_DEADLINE"
  | "MOVE_TO_R2_JUDGING"
  | "FINALIZE_ROUND_2"
  | "MOVE_TO_R3_ARENA"
  | "INITIALIZE_WALLETS"
  | "INITIALIZE_PITCH_ORDER"
  | "START_PITCH"
  | "ADVANCE_PITCH"
  | "NEXT_PITCH"
  | "FREEZE_MARKET"
  | "PUBLISH_RESULTS";

export type AdminActionAvailability = {
  readonly action: AdminActionKey;
  readonly label: string;
  readonly available: boolean;
  readonly alreadyCompleted: boolean;
  readonly blockedReason: string | null;
  readonly requiresConfirmation: boolean;
};

export type AdminControlTowerSnapshot = {
  readonly phaseStatus: AdminPhaseStatus;
  readonly teamCounts: AdminTeamCounts;
  readonly roundOne: AdminRoundOneSummary;
  readonly roundTwo: AdminRoundTwoSummary;
  readonly judging: AdminJudgeSummary;
  readonly roundThree: AdminRoundThreeSummary;
  readonly warnings: readonly AdminOperationalWarning[];
  readonly actions: readonly AdminActionAvailability[];
  readonly auditTimeline: readonly AdminAuditEvent[];
};
