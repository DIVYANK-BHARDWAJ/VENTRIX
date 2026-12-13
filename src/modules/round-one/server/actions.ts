"use server";

import { revalidatePath } from "next/cache";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import type { Json } from "@/types/database.generated";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import type {
  RoundOneErrorCode,
  RoundOneFinalizationResult,
} from "@/modules/round-one/types";
import { mapRoundOneRpcError } from "@/modules/round-one/utils/helpers";

export type R1ActionResult<T> =
  | { readonly ok: true; readonly data: T }
  | {
      readonly ok: false;
      readonly code: RoundOneErrorCode;
      readonly message: string;
    };

export async function submitR1DecisionAction(
  turn: number,
  decision: Record<string, unknown>
): Promise<R1ActionResult<{ locked: boolean; timeRemainingMs: number }>> {
  try {
    await requireSystemRole("PARTICIPANT");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Sign in required.",
      };
    }
    return {
      ok: false,
      code: "NOT_PARTICIPANT",
      message: "Participants only.",
    };
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("submit_r1_decision", {
    p_turn: turn,
    p_decision: decision as unknown as Json,
  });

  if (error) {
    const mapped = mapRoundOneRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/team/gauntlet");
  const payload = data as Record<string, unknown>;
  return {
    ok: true,
    data: {
      locked: Boolean(payload.locked),
      timeRemainingMs: Number(payload.timeRemainingMs ?? 0),
    },
  };
}

export async function cosignR1DecisionAction(
  turn: number
): Promise<R1ActionResult<{ cosigned: boolean }>> {
  try {
    await requireSystemRole("PARTICIPANT");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Sign in required.",
      };
    }
    return {
      ok: false,
      code: "NOT_PARTICIPANT",
      message: "Participants only.",
    };
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("cosign_r1_decision", {
    p_turn: turn,
  });

  if (error) {
    const mapped = mapRoundOneRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/team/gauntlet");
  const payload = data as Record<string, unknown>;
  return { ok: true, data: { cosigned: Boolean(payload.cosigned) } };
}

export async function adminSetR1TurnAction(
  turn: number,
  durationSec = 90
): Promise<R1ActionResult<{ turnNumber: number }>> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Sign in required.",
      };
    }
    if (err instanceof ForbiddenError) {
      return { ok: false, code: "NOT_ADMIN", message: "Admins only." };
    }
    throw err;
  }

  const safeSec = Math.max(5, Math.min(600, Math.floor(durationSec)));
  const deadline = new Date(Date.now() + safeSec * 1000).toISOString();
  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("set_r1_turn_state", {
    p_turn_number: turn,
    p_turn_ends_at: deadline,
  });

  if (error) {
    const mapped = mapRoundOneRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/admin");
  revalidatePath("/team/gauntlet");
  return { ok: true, data: { turnNumber: turn } };
}

export async function adminResolveR1TurnAction(
  turn: number
): Promise<R1ActionResult<{ resolvedCount: number; skippedCount: number }>> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Sign in required.",
      };
    }
    if (err instanceof ForbiddenError) {
      return { ok: false, code: "NOT_ADMIN", message: "Admins only." };
    }
    throw err;
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("resolve_r1_turn", {
    p_turn: turn,
  });

  if (error) {
    const mapped = mapRoundOneRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/admin");
  revalidatePath("/team/gauntlet");
  const payload = data as Record<string, unknown>;
  return {
    ok: true,
    data: {
      resolvedCount: Number(payload.resolvedCount ?? 0),
      skippedCount: Number(payload.skippedCount ?? 0),
    },
  };
}

export async function adminFinalizeRoundOneAction(): Promise<
  R1ActionResult<RoundOneFinalizationResult>
> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Sign in required.",
      };
    }
    if (err instanceof ForbiddenError) {
      return { ok: false, code: "NOT_ADMIN", message: "Admins only." };
    }
    throw err;
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("finalize_round_one");

  if (error) {
    const mapped = mapRoundOneRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/admin");
  revalidatePath("/team");
  revalidatePath("/team/gauntlet");
  return { ok: true, data: data as unknown as RoundOneFinalizationResult };
}

export async function adminInitializeR1DynamicScenariosAction(): Promise<
  R1ActionResult<{
    readonly alreadyInitialized: boolean;
    readonly generationVersion: string;
    readonly teamsTotal: number;
    readonly scenariosTotal: number;
    readonly newlyGenerated: number;
  }>
> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Sign in required.",
      };
    }
    if (err instanceof ForbiddenError) {
      return { ok: false, code: "NOT_ADMIN", message: "Admins only." };
    }
    throw err;
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc(
    "initialize_round_one_team_scenarios"
  );

  if (error) {
    const mapped = mapRoundOneRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/admin");
  const obj = (data ?? {}) as Record<string, unknown>;
  return {
    ok: true,
    data: {
      alreadyInitialized: Boolean(obj.already_initialized),
      generationVersion: String(obj.generation_version ?? "R1_DYNAMIC_V1"),
      teamsTotal: Number(obj.teams_total ?? 0),
      scenariosTotal: Number(obj.scenarios_total ?? 0),
      newlyGenerated: Number(obj.newly_generated ?? 0),
    },
  };
}
