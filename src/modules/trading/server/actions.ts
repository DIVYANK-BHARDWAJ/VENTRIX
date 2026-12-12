"use server";

import { revalidatePath } from "next/cache";
import { requireSystemRole } from "@/modules/auth/server/guards";
import {
  investmentOfferInputSchema,
  offerActionSchema,
} from "@/modules/trading/schemas/offer";
import {
  acceptInvestmentOffer,
  freezeAndReconcileMarket,
  initializeRoundThreeWallets,
  placeInvestmentOffer,
  withdrawOrRejectOffer,
} from "@/modules/trading/server/service";
import type {
  InvestmentOfferInput,
  MarketFreezeResult,
  SettlementResult,
  WalletInitializationResult,
} from "@/modules/trading/types";
import { TradingError } from "@/modules/trading/utils/helpers";

export type TradingActionResult<T = void> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

export async function placeInvestmentOfferAction(
  input: InvestmentOfferInput
): Promise<TradingActionResult<{ readonly id: string }>> {
  try {
    await requireSystemRole("PARTICIPANT");
    const parsed = investmentOfferInputSchema.safeParse(input);
    if (!parsed.success) {
      return {
        ok: false,
        code: "VALIDATION_ERROR",
        message:
          parsed.error.issues[0]?.message ?? "Invalid investment offer input.",
      };
    }

    const res = await placeInvestmentOffer(parsed.data);
    revalidatePath("/team/arena");
    revalidatePath("/admin");
    return { ok: true, data: res };
  } catch (error) {
    if (error instanceof TradingError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "TRADING_ERROR",
      message: "Unable to place investment offer.",
    };
  }
}

export async function acceptInvestmentOfferAction(
  offerId: string
): Promise<TradingActionResult<SettlementResult>> {
  try {
    await requireSystemRole("PARTICIPANT");
    const parsed = offerActionSchema.safeParse({ offerId });
    if (!parsed.success) {
      return {
        ok: false,
        code: "OFFER_NOT_FOUND",
        message: "Invalid offer identifier.",
      };
    }

    const res = await acceptInvestmentOffer(parsed.data.offerId);
    revalidatePath("/team/arena");
    revalidatePath("/admin");
    return { ok: true, data: res };
  } catch (error) {
    if (error instanceof TradingError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "TRADING_ERROR",
      message: "Unable to accept investment offer.",
    };
  }
}

export async function withdrawOrRejectOfferAction(
  offerId: string
): Promise<TradingActionResult<null>> {
  try {
    await requireSystemRole("PARTICIPANT");
    const parsed = offerActionSchema.safeParse({ offerId });
    if (!parsed.success) {
      return {
        ok: false,
        code: "OFFER_NOT_FOUND",
        message: "Invalid offer identifier.",
      };
    }

    await withdrawOrRejectOffer(parsed.data.offerId);
    revalidatePath("/team/arena");
    revalidatePath("/admin");
    return { ok: true, data: null };
  } catch (error) {
    if (error instanceof TradingError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "TRADING_ERROR",
      message: "Unable to update offer.",
    };
  }
}

export async function adminInitializeWalletsAction(): Promise<
  TradingActionResult<WalletInitializationResult>
> {
  try {
    await requireSystemRole("ADMIN");
    const res = await initializeRoundThreeWallets();
    revalidatePath("/admin");
    revalidatePath("/team/arena");
    return { ok: true, data: res };
  } catch (error) {
    if (error instanceof TradingError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "TRADING_ERROR",
      message: "Unable to initialize Round 3 wallets.",
    };
  }
}

export async function adminFreezeMarketAction(): Promise<
  TradingActionResult<MarketFreezeResult>
> {
  try {
    await requireSystemRole("ADMIN");
    const res = await freezeAndReconcileMarket();
    revalidatePath("/admin");
    revalidatePath("/team/arena");
    return { ok: true, data: res };
  } catch (error) {
    if (error instanceof TradingError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "TRADING_ERROR",
      message: "Unable to freeze and reconcile market.",
    };
  }
}
