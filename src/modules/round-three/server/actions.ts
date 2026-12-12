"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireSystemRole } from "@/modules/auth/server/guards";
import {
  adminControlArenaPitch,
  getArenaSnapshot,
  initializeR3PitchSequence,
} from "@/modules/round-three/server/service";
import type {
  ArenaParticipantView,
  ArenaPitchControlAction,
  ArenaPitchState,
} from "@/modules/round-three/types";
import { ArenaError } from "@/modules/round-three/utils/helpers";
import {
  getMyRoundThreeOffers,
  getMyRoundThreeWallet,
} from "@/modules/trading/server/service";

const pitchControlSchema = z.object({
  action: z.enum(["START_PITCH", "ADVANCE_STAGE", "NEXT_PITCH"]),
  startupId: z.string().uuid().nullable().optional(),
});

export type ArenaActionResult<T = void> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

export async function adminControlArenaPitchAction(
  action: ArenaPitchControlAction,
  startupId?: string | null
): Promise<ArenaActionResult<ArenaPitchState>> {
  try {
    await requireSystemRole("ADMIN");
    const parsed = pitchControlSchema.safeParse({ action, startupId });
    if (!parsed.success) {
      return {
        ok: false,
        code: "INVALID_PITCH_ACTION",
        message: "Invalid Arena pitch control request.",
      };
    }

    const arena = await adminControlArenaPitch(
      parsed.data.action,
      parsed.data.startupId ?? null
    );
    revalidatePath("/admin");
    revalidatePath("/team/arena");
    return { ok: true, data: arena };
  } catch (error) {
    if (error instanceof ArenaError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "ARENA_ERROR",
      message: "Unable to update Arena pitch state.",
    };
  }
}

export async function reconcileParticipantArenaAction(): Promise<
  ArenaActionResult<ArenaParticipantView>
> {
  try {
    await requireSystemRole("PARTICIPANT");
    const [arena, wallet, offers] = await Promise.all([
      getArenaSnapshot(),
      getMyRoundThreeWallet(),
      getMyRoundThreeOffers(),
    ]);
    return { ok: true, data: { arena, wallet, offers } };
  } catch {
    return {
      ok: false,
      code: "ARENA_ERROR",
      message: "Unable to reconcile Arena snapshot.",
    };
  }
}

export async function adminInitializePitchSequenceAction(): Promise<
  ArenaActionResult<{
    readonly alreadyInitialized: boolean;
    readonly finalistCount: number;
  }>
> {
  try {
    await requireSystemRole("ADMIN");
    const res = await initializeR3PitchSequence();
    revalidatePath("/admin");
    revalidatePath("/team/arena");
    return { ok: true, data: res };
  } catch (error) {
    if (error instanceof ArenaError) {
      return { ok: false, code: error.code, message: error.message };
    }
    return {
      ok: false,
      code: "ARENA_ERROR",
      message: "Unable to initialize Round 3 pitch sequence.",
    };
  }
}
