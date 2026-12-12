export const EVENT_PHASES = [
  "LOBBY",
  "R1_ACTIVE",
  "R1_ELIMINATION_LOCKED",
  "R2_BUILD",
  "R2_JUDGING",
  "R3_ARENA_LIVE",
  "R3_MARKET_FROZEN",
  "RESULTS_PUBLISHED",
] as const;

export type EventPhase = (typeof EVENT_PHASES)[number];

export const PITCH_STAGES = ["PITCH", "QA", "NEGOTIATE", "IDLE"] as const;

export type PitchStage = (typeof PITCH_STAGES)[number];

export interface EventSnapshot {
  readonly phase: EventPhase;
  readonly r1CurrentTurn: number;
  readonly turnEndsAt: string | null;
  readonly r2SubmissionEndsAt: string | null;
  readonly activePitchStartupId: string | null;
  readonly pitchStage: PitchStage;
  readonly pitchEndsAt: string | null;
  readonly walletsFrozen: boolean;
  readonly r1AdvanceLimit: number;
  readonly r2AdvanceLimit: number;
  readonly serverNow: string;
  readonly updatedAt: string;
}

export type EventStateErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_ADMIN"
  | "INVALID_PHASE"
  | "INVALID_TRANSITION"
  | "ROUND_ONE_NOT_FINALIZED"
  | "ROUND_TWO_NOT_FINALIZED"
  | "R2_DEADLINE_NOT_SET"
  | "R2_SUBMISSION_WINDOW_OPEN"
  | "INVALID_TURN"
  | "INVALID_DEADLINE"
  | "INVALID_PITCH_STAGE"
  | "STARTUP_NOT_FOUND"
  | "EVENT_STATE_ERROR";

export interface PhaseChangedBroadcastPayload {
  readonly type: "phase_changed";
  readonly fromPhase: EventPhase;
  readonly toPhase: EventPhase;
  readonly serverNow: string;
}
