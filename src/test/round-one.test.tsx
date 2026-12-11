import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { GauntletWorkspace } from "@/modules/round-one/components/gauntlet-workspace";
import { validateDecisionForScenario } from "@/modules/round-one/schemas/decision";
import type {
  RoundOneDebrief,
  RoundOneTurnView,
  RoundOneVitals,
} from "@/modules/round-one/types";
import {
  computeRemainingMs,
  computeServerClockOffsetMs,
  formatCountdown,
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
  teamStatus: "ACTIVE_R1",
  currentTurn: 1,
  turnEndsAt: "2026-12-12T01:01:30.000Z",
  phase: "R1_ACTIVE",
  serverNow: "2026-12-12T01:00:00.000Z",
};

const ceoTurnView: RoundOneTurnView = {
  turnNumber: 1,
  scenarioType: "PLAYBOOK",
  title: "Launch Day Traffic Surge",
  durationSec: 90,
  teamRole: "CEO",
  intel: {
    brief: "Choose an executive response.",
    options: [
      { id: "AUTO_SCALE", label: "Auto-Scale Cloud", summary: "Scale now." },
    ],
  },
  turnEndsAt: "2026-12-12T01:01:30.000Z",
  serverNow: "2026-12-12T01:00:00.000Z",
  submission: {
    locked: false,
    cosigned: false,
    ceoLockedAt: null,
    cosignedAt: null,
    resolved: false,
  },
};

const ctoTurnView: RoundOneTurnView = {
  turnNumber: 1,
  scenarioType: "PLAYBOOK",
  title: "Launch Day Traffic Surge",
  durationSec: 90,
  teamRole: "CTO",
  intel: { clue: "Ceiling is 600 concurrent users." },
  turnEndsAt: "2026-12-12T01:01:30.000Z",
  serverNow: "2026-12-12T01:00:00.000Z",
  submission: {
    locked: true,
    cosigned: false,
    ceoLockedAt: "2026-12-12T01:00:20.000Z",
    cosignedAt: null,
    resolved: false,
  },
};

const sampleDebrief: RoundOneDebrief = {
  turnNumber: 1,
  title: "Launch Day Traffic Surge",
  scenarioType: "PLAYBOOK",
  decisionPayload: { option_id: "AUTO_SCALE" },
  outcomeDeltas: { runway: -140, users: 300, stability: 0, equity: 0 },
  debriefSummary: "Elastic scaling captured the viral surge.",
  resolvedAt: "2026-12-12T01:02:00.000Z",
  vitals: { runway: 860, users: 800, stability: 100, equity: 100 },
};

describe("EWE-007 Decision Validation, Countdown & Error Mapping", () => {
  it("validates PLAYBOOK, SLIDER, TERM_SHEET, and AUCTION decisions", () => {
    expect(
      validateDecisionForScenario("PLAYBOOK", { option_id: "AUTO_SCALE" }).ok
    ).toBe(true);
    expect(
      validateDecisionForScenario(
        "SLIDER",
        {
          allocations: { infra: 100, compliance: 80, growth: 80, reserve: 40 },
        },
        { budget: 300 }
      ).ok
    ).toBe(true);
    expect(
      validateDecisionForScenario(
        "SLIDER",
        { allocations: { infra: 100, compliance: 80, growth: 80, reserve: 0 } },
        { budget: 300 }
      ).ok
    ).toBe(false);
    expect(
      validateDecisionForScenario("TERM_SHEET", { choice: "REJECT" }).ok
    ).toBe(true);
    expect(
      validateDecisionForScenario("AUCTION", { bid_ec: 250 }, { maxBid: 500 })
        .ok
    ).toBe(true);
    expect(
      validateDecisionForScenario("AUCTION", { bid_ec: -5 }, { maxBid: 500 }).ok
    ).toBe(false);
  });

  it("computes server-offset countdown and maps RPC errors safely", () => {
    const offset = computeServerClockOffsetMs("2026-12-12T01:00:05.000Z", 1000);
    const { remainingMs, expired } = computeRemainingMs(
      "2026-12-12T01:01:05.000Z",
      offset,
      1000
    );
    expect(expired).toBe(false);
    expect(formatCountdown(remainingMs)).toBe("01:00");
    expect(mapRoundOneRpcError("ALREADY_LOCKED").code).toBe("ALREADY_LOCKED");
    expect(mapRoundOneRpcError("DEADLINE_EXPIRED").code).toBe(
      "DEADLINE_EXPIRED"
    );
  });
});

describe("EWE-007 Role-Asymmetric Gauntlet UI", () => {
  it("renders CEO decision console, vitals, and debrief", () => {
    render(
      <GauntletWorkspace
        vitals={baseVitals}
        turnView={ceoTurnView}
        debrief={sampleDebrief}
      />
    );
    expect(screen.getByText("1000 EC")).toBeInTheDocument();
    expect(screen.getByText(/Role: CEO/i)).toBeInTheDocument();
    expect(
      screen.getByRole("button", { name: /Lock Decision/i })
    ).toBeEnabled();
    expect(screen.getByText(/Turn 1 Debrief/i)).toBeInTheDocument();
    expect(screen.getByText("-140 EC")).toBeInTheDocument();
  });

  it("renders CTO classified intel and Co-Sign button once CEO locked", () => {
    render(
      <GauntletWorkspace
        vitals={baseVitals}
        turnView={ctoTurnView}
        debrief={null}
      />
    );
    expect(
      screen.getByText(/CTO Classified Intelligence/i)
    ).toBeInTheDocument();
    expect(
      screen.getByText(/Ceiling is 600 concurrent users/i)
    ).toBeInTheDocument();
    expect(
      screen.getByRole("button", { name: /Co-Sign Decision/i })
    ).toBeEnabled();
  });
});
