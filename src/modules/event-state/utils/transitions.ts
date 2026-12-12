import {
  EVENT_PHASES,
  PITCH_STAGES,
  type EventPhase,
  type EventSnapshot,
  type EventStateErrorCode,
  type PitchStage,
} from "@/modules/event-state/types";

export const NEXT_PHASE_MAP: Record<EventPhase, EventPhase | null> = {
  LOBBY: "R1_ACTIVE",
  R1_ACTIVE: "R1_ELIMINATION_LOCKED",
  R1_ELIMINATION_LOCKED: "R2_BUILD",
  R2_BUILD: "R2_JUDGING",
  R2_JUDGING: "R3_ARENA_LIVE",
  R3_ARENA_LIVE: "R3_MARKET_FROZEN",
  R3_MARKET_FROZEN: "RESULTS_PUBLISHED",
  RESULTS_PUBLISHED: null,
};

export const EVENT_PHASE_LABELS: Record<EventPhase, string> = {
  LOBBY: "Lobby",
  R1_ACTIVE: "The Genesis",
  R1_ELIMINATION_LOCKED: "Round 1 Complete",
  R2_BUILD: "The Build & Value",
  R2_JUDGING: "Judging",
  R3_ARENA_LIVE: "The Equity Arena",
  R3_MARKET_FROZEN: "Market Frozen",
  RESULTS_PUBLISHED: "Results Published",
};

export function isEventPhase(value: string): value is EventPhase {
  return (EVENT_PHASES as readonly string[]).includes(value);
}

export function isPitchStage(value: string): value is PitchStage {
  return (PITCH_STAGES as readonly string[]).includes(value);
}

export function getNextEventPhase(phase: EventPhase): EventPhase | null {
  return NEXT_PHASE_MAP[phase];
}

export function isValidEventTransition(
  from: EventPhase,
  to: EventPhase
): boolean {
  return NEXT_PHASE_MAP[from] === to;
}

export function getPhaseLabel(phase: string): string {
  return isEventPhase(phase) ? EVENT_PHASE_LABELS[phase] : phase;
}

const ERROR_MESSAGES: Record<EventStateErrorCode, string> = {
  UNAUTHENTICATED: "Authentication required.",
  NOT_ADMIN: "Only administrators can modify event state.",
  INVALID_PHASE: "Invalid competition phase requested.",
  INVALID_TRANSITION:
    "That phase transition is not permitted from the current state.",
  ROUND_ONE_NOT_FINALIZED:
    "Round 1 must be finalized before advancing to Round 2.",
  ROUND_TWO_NOT_FINALIZED:
    "Round 2 judging must be finalized before advancing to Round 3.",
  R2_DEADLINE_NOT_SET:
    "Round 2 submission deadline must be set before advancing to R2_JUDGING.",
  R2_SUBMISSION_WINDOW_OPEN: "Round 2 submission deadline has not elapsed yet.",
  INVALID_TURN:
    "Round 1 turn number must be between 1 and 8 and cannot decrease.",
  INVALID_DEADLINE: "Deadline must be in the future relative to server time.",
  INVALID_PITCH_STAGE: "Invalid Round 3 pitch stage.",
  STARTUP_NOT_FOUND: "Referenced startup was not found.",
  EVENT_STATE_ERROR: "Unable to read or update global event state.",
};

export function mapEventStateRpcError(rawMessage?: string | null): {
  code: EventStateErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = Object.keys(ERROR_MESSAGES) as EventStateErrorCode[];

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "EVENT_STATE_ERROR",
    message: ERROR_MESSAGES.EVENT_STATE_ERROR,
  };
}

export class EventStateError extends Error {
  readonly code: EventStateErrorCode;
  constructor(code: EventStateErrorCode, message?: string) {
    super(message ?? ERROR_MESSAGES[code]);
    this.name = "EventStateError";
    this.code = code;
  }
}

export function parseEventSnapshotPayload(raw: unknown): EventSnapshot {
  if (!raw || typeof raw !== "object") {
    throw new EventStateError("EVENT_STATE_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  if (
    typeof obj.phase !== "string" ||
    !isEventPhase(obj.phase) ||
    typeof obj.r1_current_turn !== "number" ||
    typeof obj.pitch_stage !== "string" ||
    !isPitchStage(obj.pitch_stage) ||
    typeof obj.wallets_frozen !== "boolean" ||
    typeof obj.r1_advance_limit !== "number" ||
    typeof obj.r2_advance_limit !== "number" ||
    typeof obj.server_now !== "string" ||
    typeof obj.updated_at !== "string"
  ) {
    throw new EventStateError("EVENT_STATE_ERROR");
  }

  return {
    phase: obj.phase,
    r1CurrentTurn: obj.r1_current_turn,
    turnEndsAt: typeof obj.turn_ends_at === "string" ? obj.turn_ends_at : null,
    r2SubmissionEndsAt:
      typeof obj.r2_submission_ends_at === "string"
        ? obj.r2_submission_ends_at
        : null,
    activePitchStartupId:
      typeof obj.active_pitch_startup_id === "string"
        ? obj.active_pitch_startup_id
        : null,
    pitchStage: obj.pitch_stage,
    pitchEndsAt:
      typeof obj.pitch_ends_at === "string" ? obj.pitch_ends_at : null,
    walletsFrozen: obj.wallets_frozen,
    r1AdvanceLimit: obj.r1_advance_limit,
    r2AdvanceLimit: obj.r2_advance_limit,
    serverNow: obj.server_now,
    updatedAt: obj.updated_at,
  };
}
