import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole, requireUser } from "@/modules/auth/server/guards";
import type {
  EventPhase,
  EventSnapshot,
  PitchStage,
} from "@/modules/event-state/types";
import {
  EventStateError,
  mapEventStateRpcError,
  parseEventSnapshotPayload,
} from "@/modules/event-state/utils/transitions";

export async function getEventSnapshot(): Promise<EventSnapshot> {
  await requireUser();
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_event_snapshot");

  if (error) {
    const mapped = mapEventStateRpcError(error.message);
    throw new EventStateError(mapped.code, mapped.message);
  }

  return parseEventSnapshotPayload(data);
}

export async function transitionEventPhase(
  targetPhase: EventPhase
): Promise<EventSnapshot> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("transition_event_phase", {
    p_target_phase: targetPhase,
  });

  if (error) {
    const mapped = mapEventStateRpcError(error.message);
    throw new EventStateError(mapped.code, mapped.message);
  }

  return parseEventSnapshotPayload(data);
}

export async function setRoundOneTurnState(
  turnNumber: number,
  turnEndsAtIso: string
): Promise<EventSnapshot> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("set_r1_turn_state", {
    p_turn_number: turnNumber,
    p_turn_ends_at: turnEndsAtIso,
  });

  if (error) {
    const mapped = mapEventStateRpcError(error.message);
    throw new EventStateError(mapped.code, mapped.message);
  }

  return parseEventSnapshotPayload(data);
}

export async function setPitchState(
  startupId: string | null,
  stage: PitchStage,
  endsAtIso: string | null
): Promise<EventSnapshot> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("set_pitch_state", {
    p_startup_id: startupId as unknown as string,
    p_stage: stage,
    p_ends_at: endsAtIso as unknown as string,
  });

  if (error) {
    const mapped = mapEventStateRpcError(error.message);
    throw new EventStateError(mapped.code, mapped.message);
  }

  return parseEventSnapshotPayload(data);
}
