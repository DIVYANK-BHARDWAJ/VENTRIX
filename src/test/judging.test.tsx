import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { JudgeRoundTwoWorkspace } from "@/modules/judging/components/judge-round-two-workspace";
import { roundTwoRubricSchema } from "@/modules/judging/schemas/rubric";
import type { JudgeRoundTwoWorkspace as WorkspaceType } from "@/modules/judging/types";
import {
  computeRubricPreviewTotal,
  mapJudgingRpcError,
  parseAdminJudgingMatrix,
} from "@/modules/judging/utils/helpers";

const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mockRefresh }),
}));

const mockSubmitScore = vi.fn();
vi.mock("@/modules/judging/server/actions", () => ({
  submitRoundTwoScoreAction: (...args: unknown[]) => mockSubmitScore(...args),
}));

describe("EWE-010 Judging schemas, helpers, and JudgeRoundTwoWorkspace", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("validates 30-point rubric bounds via Zod", () => {
    const valid = roundTwoRubricSchema.safeParse({
      teamId: "11111111-1111-4111-8111-111111111111",
      prototype: 9.5,
      execution: 4.5,
      business: 5,
      finance: 4,
      pitch: 5,
    });
    expect(valid.success).toBe(true);

    expect(
      roundTwoRubricSchema.safeParse({
        teamId: "11111111-1111-4111-8111-111111111111",
        prototype: 10.5,
        execution: 5,
        business: 5,
        finance: 5,
        pitch: 5,
      }).success
    ).toBe(false);

    expect(
      roundTwoRubricSchema.safeParse({
        teamId: "11111111-1111-4111-8111-111111111111",
        prototype: 8,
        execution: -1,
        business: 5,
        finance: 5,
        pitch: 5,
      }).success
    ).toBe(false);
  });

  it("computes rubric total preview and rejects out-of-range inputs", () => {
    expect(
      computeRubricPreviewTotal({
        prototype: 8.5,
        execution: 4,
        business: 4.5,
        finance: 3.5,
        pitch: 4.5,
      })
    ).toBe(25);

    expect(
      computeRubricPreviewTotal({
        prototype: 11,
        execution: 5,
        business: 5,
        finance: 5,
        pitch: 5,
      })
    ).toBeNull();
  });

  it("maps judging RPC error codes and parses dynamic admin matrix", () => {
    expect(mapJudgingRpcError("NOT_JUDGE").code).toBe("NOT_JUDGE");
    expect(mapJudgingRpcError("STARTUP_NOT_JUDGEABLE").code).toBe(
      "STARTUP_NOT_JUDGEABLE"
    );

    const matrix = parseAdminJudgingMatrix({
      phase: "R2_JUDGING",
      server_now: "2026-12-12T00:00:00Z",
      active_judges: 8,
      judgeable_startups: 12,
      expected_scorecards: 96,
      completed_scorecards: 64,
      missing_scorecards: 32,
      startups: [],
    });
    expect(matrix.activeJudges).toBe(8);
    expect(matrix.expectedScorecards).toBe(96);
    expect(matrix.missingScorecards).toBe(32);
  });

  it("renders zero ready startups cleanly without crashing", () => {
    const emptyWorkspace: WorkspaceType = {
      phase: "R2_JUDGING",
      serverNow: "2026-12-12T00:00:00Z",
      isScoringActive: true,
      isFinalized: false,
      totalJudgeable: 0,
      scoredCount: 0,
      startups: [],
    };
    render(<JudgeRoundTwoWorkspace initialWorkspace={emptyWorkspace} />);
    expect(
      screen.getByText(/Zero READY judgeable startups are currently available/i)
    ).toBeInTheDocument();
  });

  it("navigates between startups and submits a valid scorecard", async () => {
    const user = userEvent.setup();
    mockSubmitScore.mockResolvedValue({
      ok: true,
      data: {
        id: "js-1",
        judgeId: "j-1",
        teamId: "22222222-2222-4222-8222-222222222222",
        roundSection: "R2_BUILD",
        prototype: 9,
        execution: 4,
        business: 4,
        finance: 4,
        pitch: 5,
        totalScore: 26,
        updatedAt: "2026-12-12T00:02:00Z",
        serverNow: "2026-12-12T00:02:00Z",
      },
    });

    const workspace: WorkspaceType = {
      phase: "R2_JUDGING",
      serverNow: "2026-12-12T00:00:00Z",
      isScoringActive: true,
      isFinalized: false,
      totalJudgeable: 2,
      scoredCount: 1,
      startups: [
        {
          startupId: "s-1",
          teamId: "11111111-1111-4111-8111-111111111111",
          teamName: "Alpha",
          domain: "FinTech",
          name: "AlphaPay",
          tagline: "Fast payments",
          description: "Cross-border rails.",
          demoUrl: "https://demo.alpha.example.com",
          deckUrl: "https://deck.alpha.example.com",
          preMoneyVal: 10000,
          maxEquityPct: 20,
          postMoneyVal: 12500,
          targetInvestment: 2500,
          minInvestmentEc: 100,
          myScore: {
            prototype: 8,
            execution: 4,
            business: 4,
            finance: 4,
            pitch: 4,
            totalScore: 24,
            updatedAt: "2026-12-12T00:00:00Z",
          },
        },
        {
          startupId: "s-2",
          teamId: "22222222-2222-4222-8222-222222222222",
          teamName: "Beta",
          domain: "Healthcare",
          name: "BetaCare",
          tagline: "AI Triage",
          description: "Clinical workflow automation.",
          demoUrl: "https://demo.beta.example.com",
          deckUrl: "https://deck.beta.example.com",
          preMoneyVal: 8000,
          maxEquityPct: 20,
          postMoneyVal: 10000,
          targetInvestment: 2000,
          minInvestmentEc: 100,
          myScore: null,
        },
      ],
    };

    render(<JudgeRoundTwoWorkspace initialWorkspace={workspace} />);
    await user.click(screen.getByRole("button", { name: /BetaCare/i }));

    const protoInput = screen.getByLabelText(/Prototype \(0–10\)/i);
    await user.clear(protoInput);
    await user.type(protoInput, "9");

    const execInput = screen.getByLabelText(/Execution \(0–5\)/i);
    await user.clear(execInput);
    await user.type(execInput, "4");

    const bizInput = screen.getByLabelText(/Business \(0–5\)/i);
    await user.clear(bizInput);
    await user.type(bizInput, "4");

    const finInput = screen.getByLabelText(/Finance \(0–5\)/i);
    await user.clear(finInput);
    await user.type(finInput, "4");

    const pitchInput = screen.getByLabelText(/Pitch \(0–5\)/i);
    await user.clear(pitchInput);
    await user.type(pitchInput, "5");

    await user.click(screen.getByRole("button", { name: /Save Scorecard/i }));

    await waitFor(() => {
      expect(mockSubmitScore).toHaveBeenCalledTimes(1);
    });
    expect(
      screen.getByText(/Saved scorecard for "BetaCare" \(26\.00 \/ 30\.00\)/i)
    ).toBeInTheDocument();
  });
});
