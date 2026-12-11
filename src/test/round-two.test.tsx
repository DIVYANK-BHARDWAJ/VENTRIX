import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { BuildWorkspace } from "@/modules/round-two/components/build-workspace";
import {
  isSafeHttpUrl,
  roundTwoStartupInputSchema,
} from "@/modules/round-two/schemas/startup";
import type { RoundTwoSubmissionState } from "@/modules/round-two/types";
import {
  computePreviewValuation,
  mapRoundTwoRpcError,
  parseRoundTwoReadinessSummary,
} from "@/modules/round-two/utils/helpers";

const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mockRefresh }),
}));

const mockSaveAction = vi.fn();
vi.mock("@/modules/round-two/server/actions", () => ({
  saveRoundTwoStartupAction: (...args: unknown[]) => mockSaveAction(...args),
}));

describe("Round 2 schemas, helpers, and BuildWorkspace", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("validates safe HTTPS/localhost URLs and rejects unsafe schemes", () => {
    expect(isSafeHttpUrl("https://demo.example.com/app")).toBe(true);
    expect(isSafeHttpUrl("http://localhost:3000/demo")).toBe(true);
    expect(isSafeHttpUrl("http://127.0.0.1:8080/deck")).toBe(true);
    expect(isSafeHttpUrl("javascript:alert(1)")).toBe(false);
    expect(isSafeHttpUrl("data:text/html,<script>")).toBe(false);
    expect(isSafeHttpUrl("file:///etc/passwd")).toBe(false);
    expect(isSafeHttpUrl("http://insecure.example.com")).toBe(false);
  });

  it("validates startup input bounds via Zod", () => {
    const valid = roundTwoStartupInputSchema.safeParse({
      name: "NovaGrid",
      tagline: "Smart energy routing",
      description: "AI-driven microgrid optimization platform.",
      demoUrl: "https://demo.novagrid.example.com",
      deckUrl: "https://deck.novagrid.example.com",
      preMoneyVal: 10000,
      maxEquityPct: 20,
      minInvestmentEc: 100,
    });
    expect(valid.success).toBe(true);

    expect(
      roundTwoStartupInputSchema.safeParse({
        name: "NovaGrid",
        tagline: "Tag",
        description: "Desc",
        demoUrl: "",
        deckUrl: "",
        preMoneyVal: 10000,
        maxEquityPct: 50,
        minInvestmentEc: 100,
      }).success
    ).toBe(false);

    expect(
      roundTwoStartupInputSchema.safeParse({
        name: "NovaGrid",
        tagline: "Tag",
        description: "Desc",
        demoUrl: "",
        deckUrl: "",
        preMoneyVal: 10000,
        maxEquityPct: 20,
        minInvestmentEc: 49,
      }).success
    ).toBe(false);

    // min_investment_ec > target_investment (10000 / 20% -> target 2500)
    expect(
      roundTwoStartupInputSchema.safeParse({
        name: "NovaGrid",
        tagline: "Tag",
        description: "Desc",
        demoUrl: "",
        deckUrl: "",
        preMoneyVal: 10000,
        maxEquityPct: 20,
        minInvestmentEc: 2500.01,
      }).success
    ).toBe(false);

    // min_investment_ec == target_investment (2500 == 2500)
    expect(
      roundTwoStartupInputSchema.safeParse({
        name: "NovaGrid",
        tagline: "Tag",
        description: "Desc",
        demoUrl: "",
        deckUrl: "",
        preMoneyVal: 10000,
        maxEquityPct: 20,
        minInvestmentEc: 2500,
      }).success
    ).toBe(true);
  });

  it("computes deterministic preview valuation matching DB formula", () => {
    const exact = computePreviewValuation(10000, 20);
    expect(exact).toEqual({
      preMoneyVal: 10000,
      maxEquityPct: 20,
      postMoneyVal: 12500,
      targetInvestment: 2500,
      founderEquityPct: 80,
    });

    const repeating = computePreviewValuation(5000, 10);
    expect(repeating).toEqual({
      preMoneyVal: 5000,
      maxEquityPct: 10,
      postMoneyVal: 5555.56,
      targetInvestment: 555.56,
      founderEquityPct: 90,
    });

    expect(computePreviewValuation(0, 20)).toBeNull();
    expect(computePreviewValuation(10000, 0)).toBeNull();
    expect(computePreviewValuation(10000, 50)).toBeNull();
  });

  it("maps Round 2 RPC error codes cleanly", () => {
    expect(mapRoundTwoRpcError("TEAM_NOT_QUALIFIED").code).toBe(
      "TEAM_NOT_QUALIFIED"
    );
    expect(mapRoundTwoRpcError("SUBMISSION_DEADLINE_PASSED").code).toBe(
      "SUBMISSION_DEADLINE_PASSED"
    );
    expect(mapRoundTwoRpcError("INVALID_DEMO_URL").code).toBe(
      "INVALID_DEMO_URL"
    );
  });

  it("parses dynamic readiness summaries for variable team counts", () => {
    const summary = parseRoundTwoReadinessSummary({
      phase: "R2_BUILD",
      r2_submission_ends_at: null,
      server_now: "2026-12-12T00:00:00Z",
      qualified_teams: 20,
      startups_created: 18,
      ready_submissions: 15,
      incomplete_submissions: 5,
      teams: [],
    });
    expect(summary.qualifiedTeams).toBe(20);
    expect(summary.readySubmissions).toBe(15);
  });

  it("renders non-editable notice for ELIMINATED_R1 teams", () => {
    const eliminatedState: RoundTwoSubmissionState = {
      teamId: "t-1",
      teamName: "Eliminated Team",
      teamStatus: "ELIMINATED_R1",
      phase: "R2_BUILD",
      r2SubmissionEndsAt: null,
      serverNow: "2026-12-12T00:00:00Z",
      isEditable: false,
      startup: null,
    };

    render(<BuildWorkspace initialState={eliminatedState} />);
    expect(screen.getByText(/Round 2 Submission Locked/i)).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: /Save Startup/i })).toBeNull();
  });

  it("submits valid startup data for QUALIFIED_R2 team and shows authoritative snapshot", async () => {
    const user = userEvent.setup();
    mockSaveAction.mockResolvedValue({
      ok: true,
      data: {
        id: "s-1",
        teamId: "t-1",
        name: "Quantum Pulse",
        tagline: "Grid intelligence",
        description: "Full description for grid optimization.",
        demoUrl: "https://demo.example.com",
        deckUrl: "https://deck.example.com",
        preMoneyVal: 10000,
        maxEquityPct: 20,
        remainingEquityPct: 20,
        postMoneyVal: 12500,
        targetInvestment: 2500,
        founderEquityPct: 80,
        minInvestmentEc: 100,
        readinessStatus: "READY",
        createdAt: "2026-12-12T00:00:00Z",
        updatedAt: "2026-12-12T00:01:00Z",
        serverNow: "2026-12-12T00:01:00Z",
      },
    });

    const qualifiedState: RoundTwoSubmissionState = {
      teamId: "t-1",
      teamName: "Quantum Pulse",
      teamStatus: "QUALIFIED_R2",
      phase: "R2_BUILD",
      r2SubmissionEndsAt: "2026-12-12T02:00:00Z",
      serverNow: "2026-12-12T00:00:00Z",
      isEditable: true,
      startup: null,
    };

    render(<BuildWorkspace initialState={qualifiedState} />);
    await user.type(screen.getByLabelText(/Startup Name/i), "Quantum Pulse");
    await user.type(screen.getByLabelText(/Tagline/i), "Grid intelligence");
    await user.type(
      screen.getByLabelText(/Concept Description/i),
      "Full description for grid optimization."
    );
    await user.type(
      screen.getByLabelText(/MVP \/ Demo URL/i),
      "https://demo.example.com"
    );
    await user.type(
      screen.getByLabelText(/Pitch Deck URL/i),
      "https://deck.example.com"
    );

    await user.click(
      screen.getByRole("button", { name: /Save Startup Submission/i })
    );

    await waitFor(() => {
      expect(mockSaveAction).toHaveBeenCalledTimes(1);
    });
    expect(
      screen.getByText(/Saved startup "Quantum Pulse" \(READY\)/i)
    ).toBeInTheDocument();
  });
});
