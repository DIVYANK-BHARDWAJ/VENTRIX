"use server";

import { revalidatePath } from "next/cache";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import {
  setAssessmentBandSchema,
  submitRoundThreeScoreSchema,
} from "@/modules/leaderboard/schemas/scoring";
import {
  finalizeCompetitionResults,
  setStartupAssessmentBand,
  submitRoundThreeScore,
} from "@/modules/leaderboard/server/service";
import type { FinalizationSummary } from "@/modules/leaderboard/types";
import { FinalScoringError } from "@/modules/leaderboard/utils/helpers";

export type ScoringActionResult<T = unknown> =
  | { readonly ok: true; readonly data?: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

function mapActionError(error: unknown): {
  readonly ok: false;
  readonly code: string;
  readonly message: string;
} {
  if (error instanceof UnauthenticatedError) {
    return { ok: false, code: "UNAUTHENTICATED", message: "Sign in required." };
  }
  if (error instanceof ForbiddenError) {
    return {
      ok: false,
      code: "FORBIDDEN",
      message: "Insufficient permissions.",
    };
  }
  if (error instanceof FinalScoringError) {
    return { ok: false, code: error.code, message: error.message };
  }
  return {
    ok: false,
    code: "FINAL_SCORING_FAILED",
    message: "Unable to complete scoring operation.",
  };
}

export async function submitRoundThreeScoreAction(input: {
  readonly teamId: string;
  readonly pitchScore: number;
  readonly performanceScore: number;
  readonly dossierScore: number;
}): Promise<ScoringActionResult> {
  const parsed = submitRoundThreeScoreSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      code: "VALIDATION_ERROR",
      message: parsed.error.issues[0]?.message ?? "Invalid Round 3 scores.",
    };
  }

  try {
    await submitRoundThreeScore(parsed.data);
    revalidatePath("/judge/round-3");
    revalidatePath("/admin");
    return { ok: true };
  } catch (error) {
    return mapActionError(error);
  }
}

export async function adminSetAssessmentBandAction(
  startupId: string,
  assessmentBand: string
): Promise<ScoringActionResult> {
  const parsed = setAssessmentBandSchema.safeParse({
    startupId,
    assessmentBand,
  });
  if (!parsed.success) {
    return {
      ok: false,
      code: "VALIDATION_ERROR",
      message:
        parsed.error.issues[0]?.message ?? "Invalid assessment band input.",
    };
  }

  try {
    await setStartupAssessmentBand(
      parsed.data.startupId,
      parsed.data.assessmentBand
    );
    revalidatePath("/admin");
    return { ok: true };
  } catch (error) {
    return mapActionError(error);
  }
}

export async function adminFinalizeCompetitionAction(): Promise<
  ScoringActionResult<FinalizationSummary>
> {
  try {
    const summary = await finalizeCompetitionResults();
    revalidatePath("/admin");
    revalidatePath("/leaderboard");
    return { ok: true, data: summary };
  } catch (error) {
    return mapActionError(error);
  }
}
