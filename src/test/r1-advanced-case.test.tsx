import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { GauntletWorkspace } from "@/modules/round-one/components/gauntlet-workspace";
import type {
  RoundOneDebrief,
  RoundOneTurnView,
  RoundOneVitals,
} from "@/modules/round-one/types";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: vi.fn(), push: vi.fn() }),
}));

vi.mock("@/modules/round-one/server/actions", () => ({
  submitR1DecisionAction: vi.fn(),
  cosignR1DecisionAction: vi.fn(),
}));

afterEach(() => {
  cleanup();
});

describe("EWE-021 Advanced Case Reading UX & Modifier Debrief", () => {
  const vitals: RoundOneVitals = {
    runway: 830,
    users: 790,
    stability: 95,
    equity: 100,
    teamStatus: "ACTIVE_R1",
    currentTurn: 2,
    turnEndsAt: new Date(Date.now() + 60_000).toISOString(),
    phase: "R1_ACTIVE",
    serverNow: new Date().toISOString(),
  };

  const ctoView: RoundOneTurnView = {
    turnNumber: 2,
    scenarioType: "PLAYBOOK",
    title: "Zero-Day Dependency Vulnerability",
    durationSec: 90,
    teamRole: "CTO",
    intel: {
      shared_case: {
        startup_archetype: "FinTech",
        case_summary:
          "Paragraph one case context.\n\nParagraph two market pressure.",
        market_context: "Rival FinTech vendor lost 38% pipeline.",
        company_context: "Zero-day auth flaw detected.",
        external_pressure: "Researcher disclosure clock.",
        timeline: "90-second incident command decision.",
        key_metrics: ["24h Exploit Probability: 74%"],
      },
      clue: "Emergency Security Sprint eliminates the CVE cleanly.",
      role_facts: [
        "Exploitability: 74%",
        "TECH_DEBT_HIGH Penalty: +45 EC surcharge",
      ],
    },
    turnEndsAt: vitals.turnEndsAt,
    serverNow: vitals.serverNow,
    submission: {
      locked: true,
      cosigned: false,
      ceoLockedAt: vitals.serverNow,
      cosignedAt: null,
      resolved: false,
    },
  };

  const debrief: RoundOneDebrief = {
    turnNumber: 2,
    title: "Zero-Day Dependency Vulnerability",
    scenarioType: "PLAYBOOK",
    decisionPayload: { option_id: "SECURITY_SPRINT" },
    outcomeDeltas: { runway: -175, users: 60, stability: 8, equity: 0 },
    debriefSummary: "Immediate remediation prevented breach fines.",
    appliedModifiers: ["TECH_DEBT_HIGH"],
    newModifier: "CUSTOMER_TRUST",
    resolvedAt: vitals.serverNow,
    vitals: { runway: 830, users: 790, stability: 95, equity: 100 },
  };

  it("renders structured shared_case, specialist role_facts, and modifier debrief badges", () => {
    render(
      <GauntletWorkspace vitals={vitals} turnView={ctoView} debrief={debrief} />
    );

    expect(
      screen.getByText(/Shared Case Brief \(FinTech\)/i)
    ).toBeInTheDocument();
    expect(screen.getByText("Paragraph one case context.")).toBeInTheDocument();
    expect(screen.getByText("Exploitability: 74%")).toBeInTheDocument();
    expect(
      screen.getByText("New Modifier: CUSTOMER_TRUST")
    ).toBeInTheDocument();
    expect(screen.getByText("Applied: TECH_DEBT_HIGH")).toBeInTheDocument();
  });
});
