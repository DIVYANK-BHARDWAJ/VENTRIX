import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { FinalLeaderboardView } from "@/modules/leaderboard/components/final-leaderboard-view";
import {
  setAssessmentBandSchema,
  submitRoundThreeScoreSchema,
} from "@/modules/leaderboard/schemas/scoring";
import {
  ASSESSMENT_BAND_MULTIPLIER,
  mapFinalScoringRpcError,
  parseFinalLeaderboardSnapshot,
} from "@/modules/leaderboard/utils/helpers";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

afterEach(() => {
  cleanup();
});

describe("EWE-014 Final Scoring, Leaderboard & Awards", () => {
  it("validates Round 3 judge rubric bounds and assessment bands", () => {
    expect(ASSESSMENT_BAND_MULTIPLIER.EXCEPTIONAL).toBe(2.0);
    expect(ASSESSMENT_BAND_MULTIPLIER.STRONG).toBe(1.5);
    expect(ASSESSMENT_BAND_MULTIPLIER.MEETS).toBe(1.0);
    expect(ASSESSMENT_BAND_MULTIPLIER.WEAK).toBe(0.75);

    expect(
      submitRoundThreeScoreSchema.safeParse({
        teamId: "11111111-1111-4111-8111-111111111111",
        pitchScore: 20,
        performanceScore: 10,
        dossierScore: 12,
      }).success
    ).toBe(true);

    expect(
      submitRoundThreeScoreSchema.safeParse({
        teamId: "11111111-1111-4111-8111-111111111111",
        pitchScore: 21,
        performanceScore: 10,
        dossierScore: 12,
      }).success
    ).toBe(false);

    expect(
      setAssessmentBandSchema.safeParse({
        startupId: "22222222-2222-4222-8222-222222222222",
        assessmentBand: "EXCEPTIONAL",
      }).success
    ).toBe(true);
  });

  it("maps final scoring RPC errors safely", () => {
    expect(mapFinalScoringRpcError("MULTIPLIER_NOT_ASSIGNED").code).toBe(
      "MULTIPLIER_NOT_ASSIGNED"
    );
    expect(mapFinalScoringRpcError("RESERVED_BALANCE_NONZERO").code).toBe(
      "RESERVED_BALANCE_NONZERO"
    );
    expect(mapFinalScoringRpcError("R3_JUDGING_INCOMPLETE").code).toBe(
      "R3_JUDGING_INCOMPLETE"
    );
    expect(
      mapFinalScoringRpcError("COMPETITION_RESULTS_NOT_FINALIZED").code
    ).toBe("COMPETITION_RESULTS_NOT_FINALIZED");
  });

  it("renders pre-publication state when results are not published", () => {
    const snap = parseFinalLeaderboardSnapshot({
      published: false,
      finalized: false,
      phase: "R3_MARKET_FROZEN",
      standings: [],
      awards: [],
    });

    render(<FinalLeaderboardView snapshot={snap} />);
    expect(
      screen.getByText(/Results Pending Publication/i)
    ).toBeInTheDocument();
  });

  it("renders published leaderboard rankings, score breakdown, and all 5 awards", () => {
    const snap = parseFinalLeaderboardSnapshot({
      published: true,
      finalized: true,
      phase: "RESULTS_PUBLISHED",
      standings: [
        {
          team_id: "t1",
          startup_id: "s1",
          team_name: "Alpha Founders",
          startup_name: "AlphaPay",
          domain: "FinTech",
          final_rank: 1,
          round1_score: 18.5,
          round2_score: 27.0,
          round3_pitch_score: 19.0,
          judge_dossier_score: 11.0,
          portfolio_value: 962.5,
          portfolio_bonus: 8.0,
          investment_strategy_score: 19.0,
          performance_score: 9.5,
          assessment_band: "EXCEPTIONAL",
          performance_multiplier: 2.0,
          grand_total: 93.0,
        },
      ],
      awards: [
        {
          award_key: "CHAMPION",
          award_title: "Equity Wars Champion",
          team_id: "t1",
          startup_id: "s1",
          team_name: "Alpha Founders",
          startup_name: "AlphaPay",
          metric_value: 93.0,
        },
        {
          award_key: "BEST_STARTUP",
          award_title: "Best Startup",
          team_id: "t1",
          startup_id: "s1",
          team_name: "Alpha Founders",
          startup_name: "AlphaPay",
          metric_value: 36.5,
        },
        {
          award_key: "MASTER_INVESTOR",
          award_title: "Master Investor",
          team_id: "t1",
          startup_id: "s1",
          team_name: "Alpha Founders",
          startup_name: "AlphaPay",
          metric_value: 19.0,
        },
        {
          award_key: "MOST_INNOVATIVE",
          award_title: "Most Innovative Solution",
          team_id: "t1",
          startup_id: "s1",
          team_name: "Alpha Founders",
          startup_name: "AlphaPay",
          metric_value: 23.0,
        },
        {
          award_key: "BEST_PITCH",
          award_title: "Best Pitch",
          team_id: "t1",
          startup_id: "s1",
          team_name: "Alpha Founders",
          startup_name: "AlphaPay",
          metric_value: 19.0,
        },
      ],
    });

    render(<FinalLeaderboardView snapshot={snap} />);
    expect(screen.getByText(/RESULTS PUBLISHED/i)).toBeInTheDocument();
    expect(screen.getByText(/Equity Wars Champion/i)).toBeInTheDocument();
    expect(screen.getByText(/Master Investor/i)).toBeInTheDocument();
    expect(screen.getAllByText(/93\.00/).length).toBeGreaterThanOrEqual(2);
  });
});
