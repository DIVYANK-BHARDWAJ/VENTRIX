import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { AdminControlTower } from "@/modules/admin/components/admin-control-tower";
import {
  deriveAdminActionAvailability,
  deriveAdminWarnings,
  mapAdminRpcError,
  parseAdminControlTowerSnapshot,
} from "@/modules/admin/utils/helpers";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

vi.mock("@/modules/admin/server/actions", () => ({
  getAdminControlTowerSnapshotAction: vi.fn(),
}));

vi.mock("@/modules/event-state/server/actions", () => ({
  advanceNextPhaseAction: vi.fn(),
}));

vi.mock("@/modules/round-one/server/actions", () => ({
  adminSetR1TurnAction: vi.fn(),
  adminResolveR1TurnAction: vi.fn(),
  adminFinalizeRoundOneAction: vi.fn(),
  adminInitializeR1DynamicScenariosAction: vi.fn(),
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

vi.mock("@/modules/leaderboard/server/actions", () => ({
  adminFinalizeCompetitionAction: vi.fn(),
  adminSetAssessmentBandAction: vi.fn(),
}));

vi.mock("@/modules/realtime/client/arena-channel", () => ({
  broadcastArenaHint: vi.fn(),
  subscribeArenaBroadcast: vi.fn(() => vi.fn()),
}));

afterEach(() => {
  cleanup();
});

describe("EWE-013 Admin Control Tower Helpers & UI", () => {
  it("parses snapshot safely for zero teams, zero judges, and zero finalists", () => {
    const snap = parseAdminControlTowerSnapshot({
      phase_status: {
        phase: "R2_JUDGING",
        wallets_frozen: false,
        server_now: "2026-12-13T00:00:00.000Z",
        updated_at: "2026-12-13T00:00:00.000Z",
        r1_advance_limit: 12,
        r2_advance_limit: 10,
      },
      team_counts: {
        total_teams: 0,
        active_r1: 0,
        qualified_r2: 0,
        eliminated_r1: 0,
        qualified_r3: 0,
        eliminated_r2: 0,
      },
      round_one: { current_turn: 8, finalized: true },
      round_two: {
        deadline: "2026-12-12T23:00:00.000Z",
        qualified_teams: 0,
        startups_created: 0,
        ready_submissions: 0,
        incomplete_submissions: 0,
        finalized: false,
      },
      judging: {
        active_judges: 0,
        judgeable_startups: 0,
        required_scorecards: 0,
        completed_scorecards: 0,
      },
      round_three: {
        qualified_r3: 0,
        wallets_initialized: false,
        pitch_sequence_initialized: false,
        pitch_stage: "IDLE",
        market: {},
      },
      audit_timeline: [],
    });

    expect(snap.teamCounts.totalTeams).toBe(0);
    expect(snap.judging.progressPct).toBe(0);
    expect(snap.warnings.some((w) => w.code === "NO_ACTIVE_JUDGES")).toBe(true);
    expect(
      snap.actions.find((a) => a.action === "PUBLISH_RESULTS")?.available
    ).toBe(false);
    expect(
      snap.actions.find((a) => a.action === "INITIALIZE_WALLETS")?.available
    ).toBe(false);
  });

  it("derives warnings and action availability accurately during R3_ARENA_LIVE", () => {
    const snap = parseAdminControlTowerSnapshot({
      phase_status: {
        phase: "R3_ARENA_LIVE",
        wallets_frozen: false,
        server_now: "2026-12-13T01:05:00.000Z",
        updated_at: "2026-12-13T01:00:00.000Z",
      },
      team_counts: {
        total_teams: 20,
        qualified_r3: 5,
      },
      round_one: { finalized: true },
      round_two: { finalized: true, qualified_r3: 5 },
      judging: {
        active_judges: 4,
        judgeable_startups: 5,
        required_scorecards: 20,
        completed_scorecards: 20,
      },
      round_three: {
        qualified_r3: 5,
        wallets_initialized: false,
        pitch_sequence_initialized: false,
        pitch_stage: "NEGOTIATE",
        pitch_ends_at: "2026-12-13T01:04:00.000Z",
        active_startup_name: "AlphaAI",
        market: {
          pending_offers: 2,
          accepted_offers: 1,
          expired_offers: 0,
          total_available_ec: 4500,
          total_reserved_ec: 500,
          market_frozen: false,
        },
      },
      audit_timeline: [
        {
          id: "evt-1",
          event_type: "PHASE_TRANSITION",
          summary: "Phase R2_JUDGING -> R3_ARENA_LIVE",
          actor_label: "Lead Admin",
          occurred_at: "2026-12-13T01:00:00.000Z",
        },
      ],
    });

    const warnings = deriveAdminWarnings(snap);
    const codes = warnings.map((w) => w.code);
    expect(codes).toContain("R3_WALLETS_NOT_INITIALIZED");
    expect(codes).toContain("R3_PITCH_SEQUENCE_NOT_INITIALIZED");
    expect(codes).toContain("R3_PENDING_OFFERS");
    expect(codes).toContain("STALE_PITCH_STATE");
    expect(codes).toContain("R3_MARKET_NOT_FROZEN");

    const actions = deriveAdminActionAvailability(snap);
    expect(actions.find((a) => a.action === "FREEZE_MARKET")?.available).toBe(
      true
    );
    expect(actions.find((a) => a.action === "PUBLISH_RESULTS")?.available).toBe(
      false
    );
  });

  it("maps database errors safely without leaking SQL internals", () => {
    expect(mapAdminRpcError("JUDGING_INCOMPLETE: 3 missing").code).toBe(
      "JUDGING_INCOMPLETE"
    );
    expect(mapAdminRpcError("NO_ACTIVE_JUDGES").code).toBe("NO_ACTIVE_JUDGES");
    expect(mapAdminRpcError("ROUND_ONE_NOT_FINALIZED").code).toBe(
      "ROUND_ONE_NOT_FINALIZED"
    );
    expect(mapAdminRpcError("constraint foo_bar_idx violated").message).toBe(
      "Unable to complete the admin operation safely."
    );
  });

  it("renders Control Tower sections, audit timeline, and irreversible freeze confirmation", () => {
    const snap = parseAdminControlTowerSnapshot({
      phase_status: {
        phase: "R3_ARENA_LIVE",
        wallets_frozen: false,
        server_now: "2026-12-13T01:00:00.000Z",
        updated_at: "2026-12-13T01:00:00.000Z",
      },
      team_counts: {
        total_teams: 12,
        qualified_r3: 4,
      },
      round_one: {
        current_turn: 8,
        finalized: true,
        entrants: 12,
        qualified: 8,
      },
      round_two: {
        deadline: "2026-12-12T23:00:00.000Z",
        qualified_teams: 8,
        startups_created: 8,
        ready_submissions: 8,
        incomplete_submissions: 0,
        finalized: true,
        qualified_r3: 4,
      },
      judging: {
        active_judges: 3,
        judgeable_startups: 8,
        required_scorecards: 24,
        completed_scorecards: 24,
      },
      round_three: {
        qualified_r3: 4,
        wallets_initialized: true,
        wallet_amount_ec: 1000,
        wallet_total_funding_ec: 4000,
        pitch_sequence_initialized: true,
        pitch_sequence_count: 4,
        pitch_position: 1,
        active_startup_name: "NovaPay",
        pitch_stage: "NEGOTIATE",
        completed_pitches: 0,
        market: {
          pending_offers: 1,
          accepted_offers: 2,
          expired_offers: 0,
          total_available_ec: 3400,
          total_reserved_ec: 600,
          market_frozen: false,
        },
      },
      audit_timeline: [
        {
          id: "evt-1",
          event_type: "R2_FINALIZED",
          summary: "Round 2 finalized: 4 finalists, 4 eliminated",
          actor_label: "Lead Admin",
          occurred_at: "2026-12-13T00:45:00.000Z",
        },
      ],
    });

    render(<AdminControlTower initialSnapshot={snap} />);

    expect(
      screen.getByText(/VENTRIX Admin Control Tower/i)
    ).toBeInTheDocument();
    expect(screen.getByText(/24 \/ 24 scorecards/i)).toBeInTheDocument();
    expect(screen.getByText(/NovaPay/i)).toBeInTheDocument();
    expect(
      screen.getByText(/Round 2 finalized: 4 finalists, 4 eliminated/i)
    ).toBeInTheDocument();
    expect(
      screen.getByRole("button", { name: /^Publish Results$/i })
    ).toBeDisabled();

    fireEvent.click(
      screen.getByRole("button", { name: /Freeze & Reconcile/i })
    );
    expect(
      screen.getByText(/Freeze & reconcile the market now\?/i)
    ).toBeInTheDocument();
  });
});
