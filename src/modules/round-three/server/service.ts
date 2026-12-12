import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole, requireUser } from "@/modules/auth/server/guards";
import type {
  ArenaPitchControlAction,
  ArenaPitchState,
} from "@/modules/round-three/types";
import {
  ArenaError,
  mapArenaRpcError,
  parseArenaSnapshot,
} from "@/modules/round-three/utils/helpers";

export async function getArenaSnapshot(): Promise<ArenaPitchState> {
  await requireUser();
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_arena_snapshot");

  if (error) {
    const mapped = mapArenaRpcError(error.message);
    throw new ArenaError(mapped.code, mapped.message);
  }

  return parseArenaSnapshot(data);
}

export async function adminControlArenaPitch(
  action: ArenaPitchControlAction,
  startupId?: string | null
): Promise<ArenaPitchState> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("admin_control_arena_pitch", {
    p_action: action,
    p_startup_id: startupId ?? undefined,
  });

  if (error) {
    const mapped = mapArenaRpcError(error.message);
    throw new ArenaError(mapped.code, mapped.message);
  }

  return parseArenaSnapshot(data);
}

export async function initializeR3PitchSequence(): Promise<{
  readonly alreadyInitialized: boolean;
  readonly finalistCount: number;
}> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("initialize_r3_pitch_sequence");

  if (error) {
    const mapped = mapArenaRpcError(error.message);
    throw new ArenaError(mapped.code, mapped.message);
  }

  const obj = (data ?? {}) as Record<string, unknown>;
  return {
    alreadyInitialized: Boolean(obj.already_initialized),
    finalistCount: Number(obj.finalist_count ?? 0),
  };
}
