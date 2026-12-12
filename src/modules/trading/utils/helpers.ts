import type {
  AdminMarketSummary,
  InvestableStartup,
  InvestmentOffer,
  MarketFreezeResult,
  OfferStatus,
  RoundThreeOffersSnapshot,
  SettlementResult,
  TradingErrorCode,
  WalletInitializationResult,
  WalletSnapshot,
} from "@/modules/trading/types";

const ERROR_MESSAGES: Record<TradingErrorCode, string> = {
  UNAUTHENTICATED: "Authentication is required.",
  NOT_PARTICIPANT: "Only participant accounts can trade in the Equity Arena.",
  NOT_ADMIN: "Only administrators can perform this market operation.",
  NOT_QUALIFIED_R3:
    "Only Round 3 finalists (QUALIFIED_R3) can participate in trading.",
  INVALID_PHASE:
    "This trading operation is not permitted in the current phase.",
  ROUND_TWO_NOT_FINALIZED:
    "Round 2 must be finalized before initializing Round 3 wallets.",
  MARKET_FROZEN: "Market is frozen. No new offers or settlements are allowed.",
  INVESTMENT_WINDOW_CLOSED:
    "Trading is only open during the active startup's NEGOTIATE window.",
  STARTUP_NOT_CURRENTLY_TRADING:
    "Offers and settlements may only target the startup currently on stage.",
  STARTUP_NOT_FOUND: "Target Round 3 startup was not found.",
  SELF_INVESTMENT: "Teams cannot invest in their own startup.",
  INVALID_AMOUNT: "Investment amount must be greater than 0 EC.",
  BELOW_MINIMUM_INVESTMENT:
    "Investment amount is below the startup's minimum acceptable investment.",
  INSUFFICIENT_AVAILABLE_EC:
    "Insufficient available EC in your team's investment wallet.",
  INVALID_EQUITY: "Requested equity must be between 0% and 49%.",
  INSUFFICIENT_REMAINING_EQUITY:
    "Target startup does not have enough remaining equity for this offer.",
  OFFER_NOT_FOUND: "Investment offer was not found.",
  OFFER_NOT_PENDING:
    "Only PENDING offers can be settled, rejected, or withdrawn.",
  NOT_OFFER_INVESTOR:
    "You are not authorized to withdraw or modify this investment offer.",
  NOT_TARGET_FOUNDER:
    "Only members of the target founder team can accept or reject this offer.",
  CEO_AUTHORITY_REQUIRED:
    "Only the target startup's CEO can accept or reject incoming investment offers.",
  DUPLICATE_REQUEST:
    "Duplicate offer submission ignored to prevent double reserve.",
  TRADING_ERROR: "Unable to process Round 3 financial transaction.",
};

export class TradingError extends Error {
  readonly code: TradingErrorCode;

  constructor(code: TradingErrorCode, message?: string) {
    super(message ?? ERROR_MESSAGES[code]);
    this.name = "TradingError";
    this.code = code;
  }
}

export function mapTradingRpcError(rawMessage?: string | null): {
  code: TradingErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = (Object.keys(ERROR_MESSAGES) as TradingErrorCode[]).sort(
    (a, b) => b.length - a.length
  );

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "TRADING_ERROR",
    message: ERROR_MESSAGES.TRADING_ERROR,
  };
}

function roundTo2(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

export function computeImpliedEquityPct(
  amountEc: number,
  postMoneyVal: number
): number | null {
  if (
    !Number.isFinite(amountEc) ||
    !Number.isFinite(postMoneyVal) ||
    amountEc <= 0 ||
    postMoneyVal <= 0
  ) {
    return null;
  }
  return roundTo2((amountEc / postMoneyVal) * 100);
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

function parseOfferStatus(raw: unknown): OfferStatus {
  const s = String(raw ?? "");
  if (
    s === "PENDING" ||
    s === "ACCEPTED" ||
    s === "REJECTED" ||
    s === "WITHDRAWN" ||
    s === "EXPIRED"
  ) {
    return s;
  }
  return "PENDING";
}

export function parseWalletSnapshot(raw: unknown): WalletSnapshot {
  if (!raw || typeof raw !== "object") {
    throw new TradingError("TRADING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  return {
    teamId: String(obj.team_id ?? ""),
    teamName: String(obj.team_name ?? ""),
    teamStatus: String(obj.team_status ?? ""),
    phase: String(obj.phase ?? ""),
    walletsFrozen: Boolean(obj.wallets_frozen),
    availableEc: toNum(obj.available_ec),
    reservedEc: toNum(obj.reserved_ec),
    acceptedInvestmentsTotal: toNum(obj.accepted_investments_total),
    pendingOffersTotal: toNum(obj.pending_offers_total),
    ownStartupId:
      typeof obj.own_startup_id === "string" ? obj.own_startup_id : null,
    ownStartupName:
      typeof obj.own_startup_name === "string" ? obj.own_startup_name : null,
    ownRemainingEquityPct:
      obj.own_remaining_equity_pct !== null &&
      obj.own_remaining_equity_pct !== undefined
        ? toNum(obj.own_remaining_equity_pct)
        : null,
    serverNow: String(obj.server_now ?? ""),
  };
}

function parseOfferItem(raw: unknown): InvestmentOffer {
  const o = raw as Record<string, unknown>;
  return {
    id: String(o.id ?? ""),
    investorTeamId: String(o.investor_team_id ?? ""),
    investorTeamName:
      typeof o.investor_team_name === "string"
        ? o.investor_team_name
        : undefined,
    targetStartupId: String(o.target_startup_id ?? ""),
    targetStartupName: String(o.target_startup_name ?? ""),
    targetTeamId: String(o.target_team_id ?? ""),
    targetTeamName:
      typeof o.target_team_name === "string" ? o.target_team_name : undefined,
    amountEc: toNum(o.amount_ec),
    requestedEquityPct: toNum(o.requested_equity_pct),
    rationaleText: String(o.rationale_text ?? ""),
    status: parseOfferStatus(o.status),
    createdAt: String(o.created_at ?? ""),
    updatedAt: String(o.updated_at ?? ""),
  };
}

export function parseRoundThreeOffersSnapshot(
  raw: unknown
): RoundThreeOffersSnapshot {
  if (!raw || typeof raw !== "object") {
    throw new TradingError("TRADING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  const startups: InvestableStartup[] = Array.isArray(obj.investable_startups)
    ? obj.investable_startups.map((entry) => {
        const s = entry as Record<string, unknown>;
        return {
          startupId: String(s.startup_id ?? ""),
          teamId: String(s.team_id ?? ""),
          teamName: String(s.team_name ?? ""),
          name: String(s.name ?? ""),
          postMoneyVal: toNum(s.post_money_val),
          remainingEquityPct: toNum(s.remaining_equity_pct),
          minInvestmentEc: toNum(s.min_investment_ec),
        };
      })
    : [];

  return {
    outgoing: Array.isArray(obj.outgoing)
      ? obj.outgoing.map(parseOfferItem)
      : [],
    incoming: Array.isArray(obj.incoming)
      ? obj.incoming.map(parseOfferItem)
      : [],
    investableStartups: startups,
    serverNow: String(obj.server_now ?? ""),
  };
}

export function parseSettlementResult(raw: unknown): SettlementResult {
  if (!raw || typeof raw !== "object") {
    throw new TradingError("TRADING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  return {
    offerId: String(obj.offer_id ?? ""),
    status: parseOfferStatus(obj.status),
    ledgerId: String(obj.ledger_id ?? ""),
    amountEc: toNum(obj.amount_ec),
    equityPct: toNum(obj.equity_pct),
    remainingEquityPct: toNum(obj.remaining_equity_pct),
    investorAvailableEc: toNum(obj.investor_available_ec),
    investorReservedEc: toNum(obj.investor_reserved_ec),
    createdAt: String(obj.created_at ?? ""),
    serverNow: String(obj.server_now ?? ""),
  };
}

export function parseWalletInitializationResult(
  raw: unknown
): WalletInitializationResult {
  if (!raw || typeof raw !== "object") {
    throw new TradingError("TRADING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  return {
    alreadyInitialized: Boolean(obj.already_initialized),
    walletAmountEc: toNum(obj.wallet_amount_ec),
    finalistCount: toNum(obj.finalist_count),
    initializedAt: String(obj.initialized_at ?? ""),
  };
}

export function parseMarketFreezeResult(raw: unknown): MarketFreezeResult {
  if (!raw || typeof raw !== "object") {
    throw new TradingError("TRADING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  return {
    alreadyFrozen: Boolean(obj.already_frozen),
    phase: String(obj.phase ?? ""),
    walletsFrozen: Boolean(obj.wallets_frozen),
    expiredCount: toNum(obj.expired_count),
    refundedEc: toNum(obj.refunded_ec),
    serverNow: String(obj.server_now ?? ""),
  };
}

export function parseAdminMarketSummary(raw: unknown): AdminMarketSummary {
  if (!raw || typeof raw !== "object") {
    throw new TradingError("TRADING_ERROR");
  }
  const obj = raw as Record<string, unknown>;
  return {
    phase: String(obj.phase ?? ""),
    walletsFrozen: Boolean(obj.wallets_frozen),
    walletsInitialized: Boolean(obj.wallets_initialized),
    initializedAt:
      typeof obj.initialized_at === "string" ? obj.initialized_at : null,
    finalistCount: toNum(obj.finalist_count),
    totalAvailableEc: toNum(obj.total_available_ec),
    totalReservedEc: toNum(obj.total_reserved_ec),
    pendingOfferCount: toNum(obj.pending_offer_count),
    acceptedOfferCount: toNum(obj.accepted_offer_count),
    serverNow: String(obj.server_now ?? ""),
  };
}
