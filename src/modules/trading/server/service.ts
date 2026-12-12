import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { investmentOfferInputSchema } from "@/modules/trading/schemas/offer";
import type {
  AdminMarketSummary,
  InvestmentOfferInput,
  MarketFreezeResult,
  RoundThreeOffersSnapshot,
  SettlementResult,
  WalletInitializationResult,
  WalletSnapshot,
} from "@/modules/trading/types";
import {
  mapTradingRpcError,
  parseAdminMarketSummary,
  parseMarketFreezeResult,
  parseRoundThreeOffersSnapshot,
  parseSettlementResult,
  parseWalletInitializationResult,
  parseWalletSnapshot,
  TradingError,
} from "@/modules/trading/utils/helpers";

export async function getMyRoundThreeWallet(): Promise<WalletSnapshot> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_my_round_three_wallet");

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  return parseWalletSnapshot(data);
}

export async function getMyRoundThreeOffers(): Promise<RoundThreeOffersSnapshot> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_my_round_three_offers");

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  return parseRoundThreeOffersSnapshot(data);
}

export async function placeInvestmentOffer(
  input: InvestmentOfferInput
): Promise<{ readonly id: string }> {
  await requireSystemRole("PARTICIPANT");
  const parsed = investmentOfferInputSchema.safeParse(input);
  if (!parsed.success) {
    throw new TradingError(
      "TRADING_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid investment offer."
    );
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("place_investment_offer", {
    p_target_startup_id: parsed.data.targetStartupId,
    p_amount_ec: parsed.data.amountEc,
    p_requested_equity_pct: parsed.data.requestedEquityPct,
    p_rationale_text: parsed.data.rationaleText,
    p_idempotency_key: parsed.data.idempotencyKey,
  });

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  const obj = (data ?? {}) as Record<string, unknown>;
  return { id: String(obj.id ?? "") };
}

export async function acceptInvestmentOffer(
  offerId: string
): Promise<SettlementResult> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("accept_investment_offer", {
    p_offer_id: offerId,
  });

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  return parseSettlementResult(data);
}

export async function withdrawOrRejectOffer(offerId: string): Promise<void> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("withdraw_or_reject_offer", {
    p_offer_id: offerId,
  });

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }
}

export async function getAdminMarketSummary(): Promise<AdminMarketSummary> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_admin_market_summary");

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  return parseAdminMarketSummary(data);
}

export async function initializeRoundThreeWallets(): Promise<WalletInitializationResult> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("initialize_round_three_wallets");

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  return parseWalletInitializationResult(data);
}

export async function freezeAndReconcileMarket(): Promise<MarketFreezeResult> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("freeze_and_reconcile_market");

  if (error) {
    const mapped = mapTradingRpcError(error.message);
    throw new TradingError(mapped.code, mapped.message);
  }

  return parseMarketFreezeResult(data);
}
