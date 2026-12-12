import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole, requireUser } from "@/modules/auth/server/guards";
import type {
  AssessmentBand,
  FinalizationSummary,
  FinalLeaderboardSnapshot,
  JudgeRoundThreeWorkspace,
} from "@/modules/leaderboard/types";
import {
  FinalScoringError,
  mapFinalScoringRpcError,
  parseFinalizationSummary,
  parseFinalLeaderboardSnapshot,
  parseJudgeRoundThreeWorkspace,
} from "@/modules/leaderboard/utils/helpers";

export async function getFinalLeaderboard(): Promise<FinalLeaderboardSnapshot> {
  await requireUser();
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_final_leaderboard");

  if (error) {
    const mapped = mapFinalScoringRpcError(error.message);
    throw new FinalScoringError(mapped.code, mapped.message);
  }

  return parseFinalLeaderboardSnapshot(data);
}

export async function getJudgeRoundThreeWorkspace(): Promise<JudgeRoundThreeWorkspace> {
  await requireSystemRole(["JUDGE", "ADMIN"]);
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_judge_round_three_workspace");

  if (error) {
    const mapped = mapFinalScoringRpcError(error.message);
    throw new FinalScoringError(mapped.code, mapped.message);
  }

  return parseJudgeRoundThreeWorkspace(data);
}

export async function submitRoundThreeScore(input: {
  readonly teamId: string;
  readonly pitchScore: number;
  readonly performanceScore: number;
  readonly dossierScore: number;
}): Promise<void> {
  await requireSystemRole("JUDGE");
  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("submit_round_three_score", {
    p_team_id: input.teamId,
    p_pitch_score: input.pitchScore,
    p_performance_score: input.performanceScore,
    p_dossier_score: input.dossierScore,
  });

  if (error) {
    const mapped = mapFinalScoringRpcError(error.message);
    throw new FinalScoringError(mapped.code, mapped.message);
  }
}

export async function setStartupAssessmentBand(
  startupId: string,
  assessmentBand: AssessmentBand
): Promise<void> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("set_startup_assessment_band", {
    p_startup_id: startupId,
    p_assessment_band: assessmentBand,
  });

  if (error) {
    const mapped = mapFinalScoringRpcError(error.message);
    throw new FinalScoringError(mapped.code, mapped.message);
  }
}

export async function finalizeCompetitionResults(): Promise<FinalizationSummary> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("finalize_competition_results");

  if (error) {
    const mapped = mapFinalScoringRpcError(error.message);
    throw new FinalScoringError(mapped.code, mapped.message);
  }

  return parseFinalizationSummary(data);
}
