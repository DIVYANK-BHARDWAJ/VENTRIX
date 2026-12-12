import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { EventControlCard } from "@/modules/admin/components/event-control-card";
import { EVENT_PHASES, type EventSnapshot } from "@/modules/event-state/types";
import {
  getNextEventPhase,
  getPhaseLabel,
  isValidEventTransition,
  mapEventStateRpcError,
  parseEventSnapshotPayload,
} from "@/modules/event-state/utils/transitions";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

vi.mock("@/modules/event-state/server/actions", () => ({
  advanceNextPhaseAction: vi.fn(),
}));

vi.mock("@/modules/round-one/server/actions", () => ({
  adminSetR1TurnAction: vi.fn(),
  adminResolveR1TurnAction: vi.fn(),
}));

vi.mock("@/modules/round-two/server/actions", () => ({
  adminSetR2DeadlineAction: vi.fn(),
}));

vi.mock("@/modules/judging/server/actions", () => ({
  adminFinalizeRoundTwoAction: vi.fn(),
}));

vi.mock("@/modules/trading/server/actions", () => ({
  adminInitializeWalletsAction: vi.fn(),
  adminFreezeMarketAction: vi.fn(),
}));

vi.mock("@/modules/round-three/server/actions", () => ({
  adminControlArenaPitchAction: vi.fn(),
  adminInitializePitchSequenceAction: vi.fn(),
}));

vi.mock("@/modules/realtime/client/arena-channel", () => ({
  broadcastArenaHint: vi.fn(),
  subscribeArenaBroadcast: vi.fn(() => vi.fn()),
}));

afterEach(() => {
  cleanup();
});

const sampleSnapshot: EventSnapshot = {
  phase: "LOBBY",
  r1CurrentTurn: 0,
  turnEndsAt: null,
  r2SubmissionEndsAt: null,
  activePitchStartupId: null,
  pitchStage: "IDLE",
  pitchEndsAt: null,
  walletsFrozen: false,
  r1AdvanceLimit: 12,
  r2AdvanceLimit: 10,
  serverNow: "2026-12-12T00:00:00.000Z",
  updatedAt: "2026-12-12T00:00:00.000Z",
};

describe("EWE-006 Event State Machine Model & Error Mapping", () => {
  it("defines all 8 canonical phases and strict forward transitions", () => {
    expect(EVENT_PHASES).toHaveLength(8);
    expect(getNextEventPhase("LOBBY")).toBe("R1_ACTIVE");
    expect(getNextEventPhase("R1_ACTIVE")).toBe("R1_ELIMINATION_LOCKED");
    expect(getNextEventPhase("R1_ELIMINATION_LOCKED")).toBe("R2_BUILD");
    expect(getNextEventPhase("R2_BUILD")).toBe("R2_JUDGING");
    expect(getNextEventPhase("R2_JUDGING")).toBe("R3_ARENA_LIVE");
    expect(getNextEventPhase("R3_ARENA_LIVE")).toBe("R3_MARKET_FROZEN");
    expect(getNextEventPhase("R3_MARKET_FROZEN")).toBe("RESULTS_PUBLISHED");
    expect(getNextEventPhase("RESULTS_PUBLISHED")).toBeNull();

    expect(isValidEventTransition("LOBBY", "R1_ACTIVE")).toBe(true);
    expect(isValidEventTransition("LOBBY", "R2_BUILD")).toBe(false);
    expect(isValidEventTransition("R1_ACTIVE", "LOBBY")).toBe(false);
  });

  it("maps phases to user-facing labels and parses server snapshots", () => {
    expect(getPhaseLabel("LOBBY")).toBe("Lobby");
    expect(getPhaseLabel("R1_ACTIVE")).toBe("The Genesis");
    expect(getPhaseLabel("R2_BUILD")).toBe("The Build & Value");
    expect(getPhaseLabel("R3_ARENA_LIVE")).toBe("The Equity Arena");

    const parsed = parseEventSnapshotPayload({
      phase: "R1_ACTIVE",
      r1_current_turn: 3,
      turn_ends_at: "2026-12-12T01:00:00.000Z",
      active_pitch_startup_id: null,
      pitch_stage: "IDLE",
      pitch_ends_at: null,
      wallets_frozen: false,
      r1_advance_limit: 12,
      r2_advance_limit: 10,
      server_now: "2026-12-12T00:59:00.000Z",
      updated_at: "2026-12-12T00:59:00.000Z",
    });
    expect(parsed.phase).toBe("R1_ACTIVE");
    expect(parsed.r1CurrentTurn).toBe(3);
  });

  it("maps RPC errors cleanly without leaking raw SQL", () => {
    expect(mapEventStateRpcError("NOT_ADMIN").code).toBe("NOT_ADMIN");
    expect(mapEventStateRpcError("INVALID_TRANSITION").code).toBe(
      "INVALID_TRANSITION"
    );
    expect(mapEventStateRpcError("INVALID_DEADLINE").code).toBe(
      "INVALID_DEADLINE"
    );
    const fallback = mapEventStateRpcError("pg_catalog internal error");
    expect(fallback.code).toBe("EVENT_STATE_ERROR");
    expect(fallback.message).not.toContain("pg_catalog");
  });
});

describe("EWE-006 Admin EventControlCard UI", () => {
  it("renders current phase, turn, pitch stage, wallet freeze state, and next phase button", () => {
    render(<EventControlCard initialSnapshot={sampleSnapshot} />);
    expect(screen.getByText(/Lobby \(LOBBY\)/i)).toBeInTheDocument();
    expect(screen.getByText(/Wallets: ACTIVE/i)).toBeInTheDocument();
    expect(screen.getByText("0 / 8")).toBeInTheDocument();
    expect(screen.getByText("IDLE")).toBeInTheDocument();
    expect(
      screen.getByRole("button", { name: /Next Phase \(R1_ACTIVE\)/i })
    ).toBeEnabled();
  });
});
