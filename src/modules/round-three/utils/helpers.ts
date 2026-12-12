import type {
  ArenaCurrentStartup,
  ArenaErrorCode,
  ArenaPitchPhase,
  ArenaPitchState,
  ArenaQueueItem,
} from "@/modules/round-three/types";

const ERROR_MESSAGES: Record<ArenaErrorCode, string> = {
  UNAUTHENTICATED: "Authentication is required.",
  NOT_ADMIN: "Only administrators can control Arena pitch progression.",
  INVALID_PHASE:
    "Arena pitch controls require the event to be in R3_ARENA_LIVE.",
  INVALID_PITCH_ACTION: "Invalid Arena pitch control action.",
  PITCH_ORDER_IMMUTABLE:
    "Pitch sequence is immutable and cannot be overridden manually.",
  STARTUP_NOT_FOUND: "Selected startup is not an active Round 3 finalist.",
  NO_PENDING_PITCHES: "All Round 3 finalists have completed their pitches.",
  NO_ACTIVE_PITCH: "There is no active pitch to advance.",
  ARENA_ERROR: "Unable to load or update Arena state.",
};

export class ArenaError extends Error {
  readonly code: ArenaErrorCode;

  constructor(code: ArenaErrorCode, message?: string) {
    super(message ?? ERROR_MESSAGES[code]);
    this.name = "ArenaError";
    this.code = code;
  }
}

export function mapArenaRpcError(rawMessage?: string | null): {
  code: ArenaErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = (Object.keys(ERROR_MESSAGES) as ArenaErrorCode[]).sort(
    (a, b) => b.length - a.length
  );

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "ARENA_ERROR",
    message: ERROR_MESSAGES.ARENA_ERROR,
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

function parsePitchPhase(raw: unknown): ArenaPitchPhase {
  const s = String(raw ?? "IDLE").toUpperCase();
  if (s === "PITCH" || s === "QA" || s === "NEGOTIATE" || s === "COMPLETE") {
    return s;
  }
  return "IDLE";
}

export function getPitchStageLabel(stage: ArenaPitchPhase): string {
  switch (stage) {
    case "PITCH":
      return "Live Pitch (4:00)";
    case "QA":
      return "Q&A (2:00)";
    case "NEGOTIATE":
      return "Deal Negotiation (1:00)";
    case "COMPLETE":
      return "Pitch Complete";
    default:
      return "Standby / Idle";
  }
}

/**
 * Computes remaining seconds using server-authoritative timestamps plus elapsed
 * monotonic client delta since snapshot sync, preventing client clock spoofing.
 */
export function computeRemainingSeconds(
  pitchEndsAtIso: string | null,
  serverNowIso: string,
  syncClientTimeMs: number,
  currentClientTimeMs: number
): number {
  if (!pitchEndsAtIso) {
    return 0;
  }
  const endsAtMs = Date.parse(pitchEndsAtIso);
  const serverNowMs = Date.parse(serverNowIso);
  if (!Number.isFinite(endsAtMs) || !Number.isFinite(serverNowMs)) {
    return 0;
  }

  const elapsedSinceSyncMs = Math.max(
    0,
    currentClientTimeMs - syncClientTimeMs
  );
  const estimatedServerNowMs = serverNowMs + elapsedSinceSyncMs;
  const remainingMs = Math.max(0, endsAtMs - estimatedServerNowMs);
  return Math.ceil(remainingMs / 1000);
}

export function formatCountdown(totalSeconds: number): string {
  const safe = Math.max(0, Math.floor(totalSeconds));
  const mins = Math.floor(safe / 60);
  const secs = safe % 60;
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`;
}

export function parseArenaSnapshot(raw: unknown): ArenaPitchState {
  if (!raw || typeof raw !== "object") {
    throw new ArenaError("ARENA_ERROR");
  }
  const obj = raw as Record<string, unknown>;

  let currentStartup: ArenaCurrentStartup | null = null;
  if (obj.current_startup && typeof obj.current_startup === "object") {
    const s = obj.current_startup as Record<string, unknown>;
    currentStartup = {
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
      remainingEquityPct: toNum(s.remaining_equity_pct),
      minInvestmentEc: toNum(s.min_investment_ec),
    };
  }

  const finalistQueue: ArenaQueueItem[] = Array.isArray(obj.finalist_queue)
    ? obj.finalist_queue.map((entry) => {
        const q = entry as Record<string, unknown>;
        return {
          startupId: String(q.startup_id ?? ""),
          teamId: String(q.team_id ?? ""),
          teamName: String(q.team_name ?? ""),
          name: String(q.name ?? ""),
          remainingEquityPct: toNum(q.remaining_equity_pct),
          isCompleted: Boolean(q.is_completed),
          r2Rank: typeof q.r2_rank === "number" ? q.r2_rank : null,
          sequencePosition:
            typeof q.sequence_position === "number"
              ? q.sequence_position
              : null,
        };
      })
    : [];

  return {
    phase: String(obj.phase ?? ""),
    walletsFrozen: Boolean(obj.wallets_frozen),
    pitchStage: parsePitchPhase(obj.pitch_stage),
    activePitchStartupId:
      typeof obj.active_pitch_startup_id === "string"
        ? obj.active_pitch_startup_id
        : null,
    pitchStartedAt:
      typeof obj.pitch_started_at === "string" ? obj.pitch_started_at : null,
    pitchEndsAt:
      typeof obj.pitch_ends_at === "string" ? obj.pitch_ends_at : null,
    pitchSequencePosition: toNum(obj.pitch_sequence_position),
    completedPitchStartupIds: Array.isArray(obj.completed_pitch_startup_ids)
      ? obj.completed_pitch_startup_ids.map((id) => String(id))
      : [],
    totalFinalists: toNum(obj.total_finalists),
    currentStartup,
    finalistQueue,
    serverNow: String(obj.server_now ?? ""),
  };
}
