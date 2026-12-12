export const OFFER_STATUSES = [
  "PENDING",
  "ACCEPTED",
  "REJECTED",
  "WITHDRAWN",
  "EXPIRED",
] as const;

export type OfferStatus = (typeof OFFER_STATUSES)[number];

export interface InvestmentOfferInput {
  readonly targetStartupId: string;
  readonly amountEc: number;
  readonly requestedEquityPct: number;
  readonly rationaleText: string;
  readonly idempotencyKey?: string;
}

export interface InvestmentOffer {
  readonly id: string;
  readonly investorTeamId: string;
  readonly investorTeamName?: string;
  readonly targetStartupId: string;
  readonly targetStartupName: string;
  readonly targetTeamId: string;
  readonly targetTeamName?: string;
  readonly amountEc: number;
  readonly requestedEquityPct: number;
  readonly rationaleText: string;
  readonly status: OfferStatus;
  readonly createdAt: string;
  readonly updatedAt: string;
}

export interface WalletSnapshot {
  readonly teamId: string;
  readonly teamName: string;
  readonly teamStatus: string;
  readonly phase: string;
  readonly walletsFrozen: boolean;
  readonly availableEc: number;
  readonly reservedEc: number;
  readonly acceptedInvestmentsTotal: number;
  readonly pendingOffersTotal: number;
  readonly ownStartupId: string | null;
  readonly ownStartupName: string | null;
  readonly ownRemainingEquityPct: number | null;
  readonly serverNow: string;
}

export interface InvestableStartup {
  readonly startupId: string;
  readonly teamId: string;
  readonly teamName: string;
  readonly name: string;
  readonly postMoneyVal: number;
  readonly remainingEquityPct: number;
  readonly minInvestmentEc: number;
}

export interface RoundThreeOffersSnapshot {
  readonly outgoing: readonly InvestmentOffer[];
  readonly incoming: readonly InvestmentOffer[];
  readonly investableStartups: readonly InvestableStartup[];
  readonly serverNow: string;
}

export interface SettlementResult {
  readonly offerId: string;
  readonly status: OfferStatus;
  readonly ledgerId: string;
  readonly amountEc: number;
  readonly equityPct: number;
  readonly remainingEquityPct: number;
  readonly investorAvailableEc: number;
  readonly investorReservedEc: number;
  readonly createdAt: string;
  readonly serverNow: string;
}

export interface WalletInitializationResult {
  readonly alreadyInitialized: boolean;
  readonly walletAmountEc: number;
  readonly finalistCount: number;
  readonly initializedAt: string;
}

export interface MarketFreezeResult {
  readonly alreadyFrozen: boolean;
  readonly phase: string;
  readonly walletsFrozen: boolean;
  readonly expiredCount: number;
  readonly refundedEc: number;
  readonly serverNow: string;
}

export interface AdminMarketSummary {
  readonly phase: string;
  readonly walletsFrozen: boolean;
  readonly walletsInitialized: boolean;
  readonly initializedAt: string | null;
  readonly finalistCount: number;
  readonly totalAvailableEc: number;
  readonly totalReservedEc: number;
  readonly pendingOfferCount: number;
  readonly acceptedOfferCount: number;
  readonly serverNow: string;
}

export type TradingErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_PARTICIPANT"
  | "NOT_ADMIN"
  | "NOT_QUALIFIED_R3"
  | "INVALID_PHASE"
  | "ROUND_TWO_NOT_FINALIZED"
  | "MARKET_FROZEN"
  | "INVESTMENT_WINDOW_CLOSED"
  | "STARTUP_NOT_CURRENTLY_TRADING"
  | "STARTUP_NOT_FOUND"
  | "SELF_INVESTMENT"
  | "INVALID_AMOUNT"
  | "BELOW_MINIMUM_INVESTMENT"
  | "INSUFFICIENT_AVAILABLE_EC"
  | "INVALID_EQUITY"
  | "INSUFFICIENT_REMAINING_EQUITY"
  | "OFFER_NOT_FOUND"
  | "OFFER_NOT_PENDING"
  | "NOT_OFFER_INVESTOR"
  | "NOT_TARGET_FOUNDER"
  | "CEO_AUTHORITY_REQUIRED"
  | "DUPLICATE_REQUEST"
  | "TRADING_ERROR";
