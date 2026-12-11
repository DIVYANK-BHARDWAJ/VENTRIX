import fs from "node:fs";
import path from "node:path";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { GauntletWorkspace } from "@/modules/round-one/components/gauntlet-workspace";
import { RoundOneLeaderboard } from "@/modules/round-one/components/r1-leaderboard";
import type {
  RoundOneLeaderboardResponse,
  RoundOneVitals,
} from "@/modules/round-one/types";
import {
  computeSurvivalValuation,
  getQualificationLabel,
  mapRoundOneRpcError,
} from "@/modules/round-one/utils/helpers";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

vi.mock("@/modules/round-one/server/actions", () => ({
  submitR1DecisionAction: vi.fn(),
  cosignR1DecisionAction: vi.fn(),
}));

afterEach(() => {
  cleanup();
});

const baseVitals: RoundOneVitals = {
  runway: 1000,
  users: 500,
  stability: 100,
  equity: 100,
  teamStatus: "QUALIFIED_R2",
  currentTurn: 8,
  turnEndsAt: null,
  phase: "R1_ELIMINATION_LOCKED",
  serverNow: "2026-12-12T01:00:00.000Z",
};

describe("EWE-008 VR1 Calculation, Labels, Error Mapping & Dynamic Scaling", () => {
  it("computes exact VR1 reference examples", () => {
    expect(computeSurvivalValuation(1000, 500, 100, 100)).toBe(1500);
    expect(computeSurvivalValuation(800, 1000, 80, 75)).toBe(1200);
  });

  it("maps qualification labels and finalization error codes cleanly", () => {
    expect(getQualificationLabel("QUALIFIED_R2")).toBe(
      "Advanced to Build & Value"
    );
    expect(getQualificationLabel("ELIMINATED_R1")).toBe("Round 1 Complete");
    expect(mapRoundOneRpcError("ROUND_ONE_INCOMPLETE").code).toBe(
      "ROUND_ONE_INCOMPLETE"
    );
    expect(mapRoundOneRpcError("ROUND_ONE_NOT_FINALIZED").code).toBe(
      "ROUND_ONE_NOT_FINALIZED"
    );
  });

  it("contains no hardcoded 50-team runtime assumption in finalization SQL", () => {
    const sql = fs.readFileSync(
      path.resolve(
        process.cwd(),
        "supabase/migrations/20261212012000_round_one_finalization.sql"
      ),
      "utf8"
    );
    expect(sql).toContain("v_state.r1_advance_limit");
    expect(sql).not.toMatch(/\bLIMIT\s+50\b/i);
    expect(sql).not.toMatch(/\bLIMIT\s+12\b/i);
  });
});

describe("EWE-008 Dynamic Leaderboard & Finalized Result UI", () => {
  it("renders dynamic row counts for 0 and N teams", () => {
    const empty: RoundOneLeaderboardResponse = {
      finalized: true,
      summary: {
        entrants: 5,
        survivors: 0,
        bankrupt: 5,
        advanceLimit: 12,
        qualified: 0,
        eliminatedByRank: 0,
        finalizedAt: "2026-12-12T01:05:00.000Z",
      },
      standings: [],
    };
    render(<RoundOneLeaderboard results={empty} />);
    expect(
      screen.getByText(/No teams participated in Round 1/i)
    ).toBeInTheDocument();
    cleanup();

    const eightTeams: RoundOneLeaderboardResponse = {
      finalized: true,
      summary: {
        entrants: 8,
        survivors: 7,
        bankrupt: 1,
        advanceLimit: 12,
        qualified: 7,
        eliminatedByRank: 0,
        finalizedAt: "2026-12-12T01:05:00.000Z",
      },
      standings: Array.from({ length: 8 }, (_, idx) => ({
        rank: idx < 7 ? idx + 1 : null,
        teamId: `t-${idx}`,
        teamName: `Team ${idx + 1}`,
        domain: "FinTech",
        status: idx < 7 ? "QUALIFIED_R2" : "ELIMINATED_R1",
        survivalScore: idx < 7 ? 1500 - idx * 50 : 0,
        normalizedScore: idx < 7 ? 15 : 0,
        avgTimeRemMs: 10000,
      })),
    };
    render(
      <GauntletWorkspace
        vitals={baseVitals}
        turnView={null}
        debrief={null}
        results={eightTeams}
      />
    );
    expect(screen.getByText("Round 1 Final Outcome")).toBeInTheDocument();
    expect(screen.getByText("Qualified: 7 / 12")).toBeInTheDocument();
    expect(screen.getByText("Team 8")).toBeInTheDocument();
  });
});
