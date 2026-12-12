import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ArenaFoundationWorkspace } from "@/modules/trading/components/arena-foundation-workspace";
import { investmentOfferInputSchema } from "@/modules/trading/schemas/offer";
import type {
  RoundThreeOffersSnapshot,
  WalletSnapshot,
} from "@/modules/trading/types";
import {
  computeImpliedEquityPct,
  mapTradingRpcError,
} from "@/modules/trading/utils/helpers";

const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mockRefresh }),
}));

const mockPlaceOffer = vi.fn();
const mockAcceptOffer = vi.fn();
const mockWithdrawOrReject = vi.fn();
vi.mock("@/modules/trading/server/actions", () => ({
  placeInvestmentOfferAction: (...args: unknown[]) => mockPlaceOffer(...args),
  acceptInvestmentOfferAction: (...args: unknown[]) => mockAcceptOffer(...args),
  withdrawOrRejectOfferAction: (...args: unknown[]) =>
    mockWithdrawOrReject(...args),
}));

describe("EWE-011 Trading schemas, helpers, and ArenaFoundationWorkspace", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("validates investment offer input via Zod", () => {
    const valid = investmentOfferInputSchema.safeParse({
      targetStartupId: "11111111-1111-4111-8111-111111111111",
      amountEc: 250,
      requestedEquityPct: 5,
      rationaleText: "Strong unit economics and defensible market wedge.",
    });
    expect(valid.success).toBe(true);

    expect(
      investmentOfferInputSchema.safeParse({
        targetStartupId: "11111111-1111-4111-8111-111111111111",
        amountEc: 250,
        requestedEquityPct: 5,
        rationaleText: "Too short",
      }).success
    ).toBe(false);
  });

  it("computes implied proportional equity and maps trading RPC error codes", () => {
    expect(computeImpliedEquityPct(250, 12500)).toBe(2);
    expect(mapTradingRpcError("INSUFFICIENT_AVAILABLE_EC").code).toBe(
      "INSUFFICIENT_AVAILABLE_EC"
    );
    expect(mapTradingRpcError("INSUFFICIENT_REMAINING_EQUITY").code).toBe(
      "INSUFFICIENT_REMAINING_EQUITY"
    );
    expect(mapTradingRpcError("SELF_INVESTMENT").code).toBe("SELF_INVESTMENT");
  });

  it("renders wallet balances, frozen state, incoming/outgoing offers, and places an offer", async () => {
    const user = userEvent.setup();
    mockPlaceOffer.mockResolvedValue({ ok: true, data: { id: "o-new" } });

    const wallet: WalletSnapshot = {
      teamId: "t-1",
      teamName: "Alpha R3",
      teamStatus: "QUALIFIED_R3",
      phase: "R3_ARENA_LIVE",
      walletsFrozen: false,
      availableEc: 750,
      reservedEc: 250,
      acceptedInvestmentsTotal: 0,
      pendingOffersTotal: 250,
      ownStartupId: "s-1",
      ownStartupName: "AlphaStart",
      ownRemainingEquityPct: 20,
      serverNow: "2026-12-12T00:00:00Z",
    };

    const offers: RoundThreeOffersSnapshot = {
      outgoing: [
        {
          id: "o-1",
          investorTeamId: "t-1",
          targetStartupId: "s-2",
          targetStartupName: "BetaStart",
          targetTeamId: "t-2",
          targetTeamName: "Beta R3",
          amountEc: 250,
          requestedEquityPct: 5,
          rationaleText: "Strong clinical AI moat and recurring contracts.",
          status: "PENDING",
          createdAt: "2026-12-12T00:00:00Z",
          updatedAt: "2026-12-12T00:00:00Z",
        },
      ],
      incoming: [],
      investableStartups: [
        {
          startupId: "11111111-1111-4111-8111-111111111111",
          teamId: "t-2",
          teamName: "Beta R3",
          name: "BetaStart",
          postMoneyVal: 12500,
          remainingEquityPct: 20,
          minInvestmentEc: 100,
        },
      ],
      serverNow: "2026-12-12T00:00:00Z",
    };

    render(
      <ArenaFoundationWorkspace initialWallet={wallet} initialOffers={offers} />
    );

    expect(screen.getByText("750.00 EC")).toBeInTheDocument();
    expect(screen.getByText("250.00 EC")).toBeInTheDocument();
    expect(screen.getByText("ACTIVE")).toBeInTheDocument();

    await user.type(
      screen.getByLabelText(/Investment Rationale/i),
      "Compelling customer retention and clear unit economics."
    );
    await user.click(screen.getByRole("button", { name: /Place Offer/i }));

    await waitFor(() => {
      expect(mockPlaceOffer).toHaveBeenCalledTimes(1);
    });
    expect(
      screen.getByText(/Investment offer placed and EC reserved/i)
    ).toBeInTheDocument();
  });

  it("shows Accept/Reject for CEO and read-only incoming offers without binding buttons for CTO/CFO/CMO", () => {
    const wallet: WalletSnapshot = {
      teamId: "t-1",
      teamName: "Alpha R3",
      teamStatus: "QUALIFIED_R3",
      phase: "R3_ARENA_LIVE",
      walletsFrozen: false,
      availableEc: 1000,
      reservedEc: 0,
      acceptedInvestmentsTotal: 0,
      pendingOffersTotal: 0,
      ownStartupId: "s-1",
      ownStartupName: "AlphaStart",
      ownRemainingEquityPct: 20,
      serverNow: "2026-12-12T00:00:00Z",
    };

    const offers: RoundThreeOffersSnapshot = {
      outgoing: [],
      incoming: [
        {
          id: "o-in-1",
          investorTeamId: "t-2",
          investorTeamName: "Beta R3",
          targetStartupId: "s-1",
          targetStartupName: "AlphaStart",
          targetTeamId: "t-1",
          amountEc: 300,
          requestedEquityPct: 10,
          rationaleText: "Strong founder team and recurring revenue.",
          status: "PENDING",
          createdAt: "2026-12-12T00:00:00Z",
          updatedAt: "2026-12-12T00:00:00Z",
        },
      ],
      investableStartups: [],
      serverNow: "2026-12-12T00:00:00Z",
    };

    const { rerender } = render(
      <ArenaFoundationWorkspace
        initialWallet={wallet}
        initialOffers={offers}
        teamRole="CEO"
      />
    );
    expect(screen.getByRole("button", { name: "Accept" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Reject" })).toBeInTheDocument();

    for (const nonCeoRole of ["CTO", "CFO", "CMO"]) {
      rerender(
        <ArenaFoundationWorkspace
          initialWallet={wallet}
          initialOffers={offers}
          teamRole={nonCeoRole}
        />
      );
      expect(screen.getByText(/Beta R3: 300 EC for 10%/i)).toBeInTheDocument();
      expect(screen.queryByRole("button", { name: "Accept" })).toBeNull();
      expect(screen.queryByRole("button", { name: "Reject" })).toBeNull();
      expect(
        screen.getByText(/Read-only \(CEO authority required\)/i)
      ).toBeInTheDocument();
    }
  });
});
