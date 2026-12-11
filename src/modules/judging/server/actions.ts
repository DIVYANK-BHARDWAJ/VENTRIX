"use server";

import { revalidatePath } from "next/cache";
import { requireSystemRole } from "@/modules/auth/server/guards";
import {
  roundTwoRubricSchema,
  type RoundTwoRubricInput,
} from "@/modules/judging/schemas/rubric";
import { submitRoundTwoScore } from "@/modules/judging/server/service";
import type { RoundTwoJudgeSubmission } from "@/modules/judging/types";
import { JudgingError } from "@/modules/judging/utils/helpers";

export type JudgingActionResult<T = void> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

export async function submitRoundTwoScoreAction(
  input: RoundTwoRubricInput
): Promise<JudgingActionResult<RoundTwoJudgeSubmission>> {
  try {
    await requireSystemRole("JUDGE");
    const parsed = roundTwoRubricSchema.safeParse(input);
    if (!parsed.success) {
      return {
        ok: false,
        code: "VALIDATION_ERROR",
        message:
          parsed.error.issues[0]?.message ??
          "Please enter valid scores for all 5 rubric categories.",
      };
    }

    const result = await submitRoundTwoScore(parsed.data);
    revalidatePath("/judge/round-2");
    revalidatePath("/judge");
    revalidatePath("/admin");

    return { ok: true, data: result };
  } catch (error) {
    if (error instanceof JudgingError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "JUDGING_ERROR",
      message: "Unable to save judge scorecard.",
    };
  }
}
