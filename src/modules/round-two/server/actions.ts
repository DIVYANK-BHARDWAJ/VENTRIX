"use server";

import { revalidatePath } from "next/cache";
import { requireSystemRole } from "@/modules/auth/server/guards";
import {
  roundTwoDeadlineSchema,
  roundTwoStartupInputSchema,
} from "@/modules/round-two/schemas/startup";
import {
  setRoundTwoDeadline,
  upsertRoundTwoStartup,
} from "@/modules/round-two/server/service";
import type {
  RoundTwoStartupDraft,
  RoundTwoStartupSubmission,
} from "@/modules/round-two/types";
import { RoundTwoError } from "@/modules/round-two/utils/helpers";

export type RoundTwoActionResult<T = void> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

export async function saveRoundTwoStartupAction(
  input: RoundTwoStartupDraft
): Promise<RoundTwoActionResult<RoundTwoStartupSubmission>> {
  try {
    await requireSystemRole("PARTICIPANT");
    const parsed = roundTwoStartupInputSchema.safeParse(input);
    if (!parsed.success) {
      return {
        ok: false,
        code: "VALIDATION_ERROR",
        message:
          parsed.error.issues[0]?.message ??
          "Please fix the highlighted startup fields.",
      };
    }

    const startup = await upsertRoundTwoStartup(parsed.data);
    revalidatePath("/team/build");
    revalidatePath("/team");
    revalidatePath("/admin");

    return { ok: true, data: startup };
  } catch (error) {
    if (error instanceof RoundTwoError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "ROUND_TWO_ERROR",
      message: "Unable to save startup submission.",
    };
  }
}

export async function adminSetR2DeadlineAction(
  endsAtIso: string
): Promise<RoundTwoActionResult<null>> {
  try {
    await requireSystemRole("ADMIN");
    const parsed = roundTwoDeadlineSchema.safeParse({ endsAtIso });
    if (!parsed.success) {
      return {
        ok: false,
        code: "INVALID_DEADLINE",
        message: "Deadline must be a valid ISO timestamp with timezone.",
      };
    }

    await setRoundTwoDeadline(parsed.data.endsAtIso);
    revalidatePath("/admin");
    revalidatePath("/team/build");
    revalidatePath("/team");

    return { ok: true, data: null };
  } catch (error) {
    if (error instanceof RoundTwoError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "ROUND_TWO_ERROR",
      message: "Unable to update Round 2 submission deadline.",
    };
  }
}
