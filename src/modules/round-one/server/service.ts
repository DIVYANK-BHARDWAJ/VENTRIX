import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole } from "@/modules/auth/server/guards";
import type {
  RoundOneDebrief,
  RoundOneLeaderboardResponse,
  RoundOneTurnView,
  RoundOneVitals,
} from "@/modules/round-one/types";
import { mapRoundOneRpcError } from "@/modules/round-one/utils/helpers";

export async function getR1TeamVitals(): Promise<RoundOneVitals> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_r1_team_vitals");

  if (error || !data || typeof data !== "object") {
    throw new Error(mapRoundOneRpcError(error?.message).message);
  }

  const obj = data as Record<string, unknown>;
  return {
    runway: Number(obj.runway ?? 0),
    users: Number(obj.users ?? 0),
    stability: Number(obj.stability ?? 0),
    equity: Number(obj.equity ?? 0),
    teamStatus: String(obj.teamStatus ?? "ACTIVE_R1"),
    currentTurn: Number(obj.currentTurn ?? 0),
    turnEndsAt: typeof obj.turnEndsAt === "string" ? obj.turnEndsAt : null,
    phase: String(obj.phase ?? "LOBBY"),
    serverNow: String(obj.serverNow ?? new Date().toISOString()),
  };
}

export async function getMyTurnView(
  turn: number
): Promise<RoundOneTurnView | null> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_my_turn_view", {
    p_turn: turn,
  });

  if (error || !data || typeof data !== "object") {
    return null;
  }

  return data as unknown as RoundOneTurnView;
}

export async function getR1TurnDebrief(
  turn: number
): Promise<RoundOneDebrief | null> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_r1_turn_debrief", {
    p_turn: turn,
  });

  if (error || !data || typeof data !== "object") {
    return null;
  }

  const payload = data as Record<string, unknown>;
  if (payload.resolved === false || !payload.outcomeDeltas) {
    return null;
  }

  return data as unknown as RoundOneDebrief;
}

export async function getRoundOneResults(): Promise<RoundOneLeaderboardResponse> {
  await requireSystemRole(["PARTICIPANT", "JUDGE", "ADMIN"]);
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_r1_results");

  if (error || !data || typeof data !== "object") {
    return { finalized: false, summary: null, standings: [] };
  }

  return data as unknown as RoundOneLeaderboardResponse;
}
