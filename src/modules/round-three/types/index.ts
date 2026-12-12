import type {
  InvestmentOffer,
  RoundThreeOffersSnapshot,
  WalletSnapshot,
} from "@/modules/trading/types";

export type ArenaPitchPhase =
  "IDLE" | "PITCH" | "QA" | "NEGOTIATE" | "COMPLETE";

export type ArenaPitchControlAction =
  "START_PITCH" | "ADVANCE_STAGE" | "NEXT_PITCH";

export interface ArenaCurrentStartup {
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
  readonly remainingEquityPct: number;
  readonly minInvestmentEc: number;
}

export interface ArenaQueueItem {
  readonly startupId: string;
  readonly teamId: string;
  readonly teamName: string;
  readonly name: string;
  readonly remainingEquityPct: number;
  readonly isCompleted: boolean;
  readonly r2Rank: number | null;
  readonly sequencePosition: number | null;
}

export interface ArenaPitchState {
  readonly phase: string;
  readonly walletsFrozen: boolean;
  readonly pitchStage: ArenaPitchPhase;
  readonly activePitchStartupId: string | null;
  readonly pitchStartedAt: string | null;
  readonly pitchEndsAt: string | null;
  readonly pitchSequencePosition: number;
  readonly completedPitchStartupIds: readonly string[];
  readonly totalFinalists: number;
  readonly currentStartup: ArenaCurrentStartup | null;
  readonly finalistQueue: readonly ArenaQueueItem[];
  readonly serverNow: string;
}

export type ArenaMarketState = WalletSnapshot;
export type ArenaOfferFeedItem = InvestmentOffer;

export interface ArenaParticipantView {
  readonly arena: ArenaPitchState;
  readonly wallet: ArenaMarketState;
  readonly offers: RoundThreeOffersSnapshot;
}

export interface ArenaAdminControlState {
  readonly arena: ArenaPitchState;
}

export type ArenaErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_ADMIN"
  | "INVALID_PHASE"
  | "INVALID_PITCH_ACTION"
  | "PITCH_ORDER_IMMUTABLE"
  | "STARTUP_NOT_FOUND"
  | "NO_PENDING_PITCHES"
  | "NO_ACTIVE_PITCH"
  | "ARENA_ERROR";
