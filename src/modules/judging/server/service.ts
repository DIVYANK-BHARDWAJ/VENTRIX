import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole, requireUser } from "@/modules/auth/server/guards";
import {
  roundTwoRubricSchema,
  type RoundTwoRubricInput,
} from "@/modules/judging/schemas/rubric";
import type {
  AdminJudgingMatrix,
  JudgeRoundTwoWorkspace,
  RoundTwoFinalizationResult,
  RoundTwoJudgeSubmission,
  RoundTwoResultsResponse,
} from "@/modules/judging/types";
import {
  JudgingError,
  mapJudgingRpcError,
  parseAdminJudgingMatrix,
  parseJudgeRoundTwoWorkspace,
  parseRoundTwoFinalizationResult,
  parseRoundTwoJudgeSubmission,
  parseRoundTwoResultsResponse,
} from "@/modules/judging/utils/helpers";

export async function getJudgeRoundTwoWorkspace(): Promise<JudgeRoundTwoWorkspace> {
  await requireSystemRole("JUDGE");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_judge_round_two_workspace");

  if (error) {
    const mapped = mapJudgingRpcError(error.message);
    throw new JudgingError(mapped.code, mapped.message);
  }

  return parseJudgeRoundTwoWorkspace(data);
}

export async function submitRoundTwoScore(
  input: RoundTwoRubricInput
): Promise<RoundTwoJudgeSubmission> {
  await requireSystemRole("JUDGE");
  const parsed = roundTwoRubricSchema.safeParse(input);
  if (!parsed.success) {
    throw new JudgingError(
      "JUDGING_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid rubric scores."
    );
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("submit_round_two_score", {
    p_team_id: parsed.data.teamId,
    p_prototype: parsed.data.prototype,
    p_execution: parsed.data.execution,
    p_business: parsed.data.business,
    p_finance: parsed.data.finance,
    p_pitch: parsed.data.pitch,
  });

  if (error) {
    const mapped = mapJudgingRpcError(error.message);
    throw new JudgingError(mapped.code, mapped.message);
  }

  return parseRoundTwoJudgeSubmission(data);
}

export async function getAdminJudgingMatrix(): Promise<AdminJudgingMatrix> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_admin_judging_matrix");

  if (error) {
    const mapped = mapJudgingRpcError(error.message);
    throw new JudgingError(mapped.code, mapped.message);
  }

  return parseAdminJudgingMatrix(data);
}

export async function finalizeRoundTwo(): Promise<RoundTwoFinalizationResult> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("finalize_round_two");

  if (error) {
    const mapped = mapJudgingRpcError(error.message);
    throw new JudgingError(mapped.code, mapped.message);
  }

  return parseRoundTwoFinalizationResult(data);
}

export async function getRoundTwoResults(): Promise<RoundTwoResultsResponse> {
  await requireUser();
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_round_two_results");

  if (error) {
    const mapped = mapJudgingRpcError(error.message);
    throw new JudgingError(mapped.code, mapped.message);
  }

  return parseRoundTwoResultsResponse(data);
}
