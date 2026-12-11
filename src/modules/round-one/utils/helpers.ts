import type { RoundOneErrorCode } from "@/modules/round-one/types";

const R1_ERROR_MESSAGES: Record<RoundOneErrorCode, string> = {
  UNAUTHENTICATED: "Authentication required.",
  NOT_PARTICIPANT: "Only participating team members can access Round 1.",
  NOT_ONBOARDED: "Complete team onboarding before entering The Genesis.",
  NOT_CEO: "Only the team CEO can lock the final decision.",
  NOT_ADMIN: "Only administrators can control Round 1 turns.",
  CANNOT_COSIGN_OWN: "Another teammate (CTO, CFO, or CMO) must co-sign.",
  INVALID_PHASE: "Round 1 is not currently active.",
  INVALID_TURN: "Requested turn is not currently active.",
  DEADLINE_EXPIRED: "The turn deadline has expired.",
  DEADLINE_NOT_REACHED: "Cannot resolve turn before the server deadline.",
  INVALID_DECISION: "Submitted decision does not match scenario rules.",
  ALREADY_LOCKED: "Your team's decision for this turn is already locked.",
  NOT_LOCKED: "The CEO must lock a decision before teammates can co-sign.",
  TEAM_NOT_ACTIVE: "Your team is no longer active in Round 1.",
  TURN_NOT_RESOLVED: "Turn debrief is available only after resolution.",
  ROUND_ONE_INCOMPLETE:
    "All 8 Round 1 turns must be resolved before finalization.",
  ROUND_ONE_NOT_FINALIZED:
    "Round 1 must be finalized before advancing to Round 2.",
  SCENARIO_MISCONFIGURED: "Scenario configuration error; contact an admin.",
  R1_SUBMISSION_ERROR: "Unable to process Round 1 request.",
};

export function mapRoundOneRpcError(rawMessage?: string | null): {
  code: RoundOneErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = Object.keys(R1_ERROR_MESSAGES) as RoundOneErrorCode[];

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: R1_ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "R1_SUBMISSION_ERROR",
    message: R1_ERROR_MESSAGES.R1_SUBMISSION_ERROR,
  };
}

export function computeServerClockOffsetMs(
  serverNowIso: string,
  clientNowMs: number
): number {
  const serverMs = Date.parse(serverNowIso);
  if (Number.isNaN(serverMs)) return 0;
  return serverMs - clientNowMs;
}

export function computeRemainingMs(
  turnEndsAtIso: string | null,
  serverOffsetMs: number,
  clientNowMs: number
): { readonly remainingMs: number; readonly expired: boolean } {
  if (!turnEndsAtIso) {
    return { remainingMs: 0, expired: true };
  }
  const endsMs = Date.parse(turnEndsAtIso);
  if (Number.isNaN(endsMs)) {
    return { remainingMs: 0, expired: true };
  }
  const authoritativeNowMs = clientNowMs + serverOffsetMs;
  const remainingMs = Math.max(0, endsMs - authoritativeNowMs);
  return { remainingMs, expired: remainingMs <= 0 };
}

export function formatCountdown(ms: number): string {
  const totalSec = Math.ceil(Math.max(0, ms) / 1000);
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`;
}

export function getQualificationLabel(status: string): string {
  if (status === "QUALIFIED_R2" || status === "QUALIFIED_R3") {
    return "Advanced to Build & Value";
  }
  if (status === "ELIMINATED_R1") {
    return "Round 1 Complete";
  }
  return "Active";
}

export function computeSurvivalValuation(
  runway: number,
  users: number,
  stability: number,
  equity: number
): number {
  const val = (runway + users * (stability / 100)) * (equity / 100);
  return Math.round(val * 100) / 100;
}
