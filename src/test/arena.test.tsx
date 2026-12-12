import { render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { LiveArenaWorkspace } from "@/modules/round-three/components/live-arena-workspace";
import type { ArenaPitchState } from "@/modules/round-three/types";
import {
  computeRemainingSeconds,
  formatCountdown,
  getPitchStageLabel,
} from "@/modules/round-three/utils/helpers";
import type {
  RoundThreeOffersSnapshot,
  WalletSnapshot,
} from "@/modules/trading/types";

let broadcastCallback: (() => void) | null = null;
const mockUnsubscribe = vi.fn();

vi.mock("@/modules/realtime/client/arena-channel", () => ({
  broadcastArenaHint: vi.fn(),
  subscribeArenaBroadcast: vi.fn((cb: () => void) => {
    broadcastCallback = cb;
    return mockUnsubscribe;
  }),
}));

const mockReconcile = vi.fn();
vi.mock("@/modules/round-three/server/actions", () => ({
  reconcileParticipantArenaAction: (...args: unknown[]) =>
    mockReconcile(...args),
}));

vi.mock("@/modules/trading/server/actions", () => ({
  placeInvestmentOfferAction: vi.fn(),
  acceptInvestmentOfferAction: vi.fn(),
  withdrawOrRejectOfferAction: vi.fn(),
}));

describe("EWE-012 Live Arena timer, Broadcast reconcile, and UI", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    broadcastCallback = null;
  });

  it("computes server-authoritative countdown and formats mm:ss", () => {
    const serverNow = "2026-12-12T10:00:00.000Z";
    const pitchEndsAt = "2026-12-12T10:04:00.000Z";
    const syncMs = 1_000_000;

    expect(
      computeRemainingSeconds(pitchEndsAt, serverNow, syncMs, syncMs)
    ).toBe(240);
    expect(
      computeRemainingSeconds(pitchEndsAt, serverNow, syncMs, syncMs + 65_000)
    ).toBe(175);
    expect(
      computeRemainingSeconds(pitchEndsAt, serverNow, syncMs, syncMs + 300_000)
    ).toBe(0);
    expect(formatCountdown(175)).toBe("02:55");
    expect(getPitchStageLabel("PITCH")).toBe("Live Pitch (4:00)");
    expect(getPitchStageLabel("QA")).toBe("Q&A (2:00)");
    expect(getPitchStageLabel("NEGOTIATE")).toBe("Deal Negotiation (1:00)");
  });

  it("renders self-pitch founder mode when own startup is on stage", () => {
    const arena: ArenaPitchState = {
      phase: "R3_ARENA_LIVE",
      walletsFrozen: false,
      pitchStage: "PITCH",
      activePitchStartupId: "s-1",
      pitchStartedAt: "2026-12-12T10:00:00.000Z",
      pitchEndsAt: "2026-12-12T10:04:00.000Z",
      pitchSequencePosition: 1,
      completedPitchStartupIds: [],
      totalFinalists: 5,
      currentStartup: {
        startupId: "s-1",
        teamId: "t-1",
        teamName: "Alpha R3",
        domain: "FinTech",
        name: "AlphaStart",
        tagline: "AI Treasury",
        description: "Treasury automation.",
        demoUrl: "https://demo.alpha.example.com",
        deckUrl: "https://deck.alpha.example.com",
        preMoneyVal: 10000,
        maxEquityPct: 20,
        postMoneyVal: 12500,
        targetInvestment: 2500,
        remainingEquityPct: 20,
        minInvestmentEc: 100,
      },
      finalistQueue: [],
      serverNow: "2026-12-12T10:00:00.000Z",
    };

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
      serverNow: "2026-12-12T10:00:00.000Z",
    };

    const offers: RoundThreeOffersSnapshot = {
      outgoing: [],
      incoming: [],
      investableStartups: [],
      serverNow: "2026-12-12T10:00:00.000Z",
    };

    render(
      <LiveArenaWorkspace
        initialArena={arena}
        initialWallet={wallet}
        initialOffers={offers}
        teamRole="CEO"
      />
    );

    expect(
      screen.getByText(/Founder Self-Pitch Mode — Your Startup Is Live/i)
    ).toBeInTheDocument();
    expect(screen.getByText("Pitch Slot: 1 / 5")).toBeInTheDocument();
    expect(screen.getByLabelText("Pitch countdown timer")).toHaveTextContent(
      "04:00"
    );
  });

  it("reconciles authoritative snapshot on Broadcast hint", async () => {
    const baseArena: ArenaPitchState = {
      phase: "R3_ARENA_LIVE",
      walletsFrozen: false,
      pitchStage: "IDLE",
      activePitchStartupId: null,
      pitchStartedAt: null,
      pitchEndsAt: null,
      pitchSequencePosition: 0,
      completedPitchStartupIds: [],
      totalFinalists: 2,
      currentStartup: null,
      finalistQueue: [],
      serverNow: "2026-12-12T10:00:00.000Z",
    };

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
      serverNow: "2026-12-12T10:00:00.000Z",
    };

    const offers: RoundThreeOffersSnapshot = {
      outgoing: [],
      incoming: [],
      investableStartups: [],
      serverNow: "2026-12-12T10:00:00.000Z",
    };

    mockReconcile.mockResolvedValue({
      ok: true,
      data: {
        arena: {
          ...baseArena,
          pitchStage: "QA",
          pitchSequencePosition: 1,
          pitchEndsAt: "2026-12-12T10:02:00.000Z",
        },
        wallet: { ...wallet, availableEc: 800, reservedEc: 200 },
        offers,
      },
    });

    render(
      <LiveArenaWorkspace
        initialArena={baseArena}
        initialWallet={wallet}
        initialOffers={offers}
        teamRole="CTO"
      />
    );

    expect(broadcastCallback).not.toBeNull();
    broadcastCallback?.();

    await waitFor(() => {
      expect(mockReconcile).toHaveBeenCalledTimes(1);
    });
    expect(screen.getByText("Q&A (2:00)")).toBeInTheDocument();
    expect(screen.getByText("800.00 EC")).toBeInTheDocument();
  });
});
