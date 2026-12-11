"use server";

import { revalidatePath } from "next/cache";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import {
  getEventSnapshot,
  transitionEventPhase,
} from "@/modules/event-state/server/service";
import type {
  EventSnapshot,
  EventStateErrorCode,
} from "@/modules/event-state/types";
import {
  EventStateError,
  getNextEventPhase,
} from "@/modules/event-state/utils/transitions";

export type EventTransitionActionResult =
  | { readonly ok: true; readonly snapshot: EventSnapshot }
  | {
      readonly ok: false;
      readonly code: EventStateErrorCode;
      readonly message: string;
    };

export async function advanceNextPhaseAction(): Promise<EventTransitionActionResult> {
  try {
    await requireSystemRole("ADMIN");
    const current = await getEventSnapshot();
    const nextPhase = getNextEventPhase(current.phase);

    if (!nextPhase) {
      return {
        ok: false,
        code: "INVALID_TRANSITION",
        message: "Competition is already at the final phase.",
      };
    }

    const updated = await transitionEventPhase(nextPhase);
    revalidatePath("/admin");
    revalidatePath("/team");
    revalidatePath("/judge");

    return { ok: true, snapshot: updated };
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Authentication required.",
      };
    }
    if (err instanceof ForbiddenError) {
      return {
        ok: false,
        code: "NOT_ADMIN",
        message: "Only administrators can modify event state.",
      };
    }
    if (err instanceof EventStateError) {
      return { ok: false, code: err.code, message: err.message };
    }
    return {
      ok: false,
      code: "EVENT_STATE_ERROR",
      message: "Unable to transition event phase.",
    };
  }
}
