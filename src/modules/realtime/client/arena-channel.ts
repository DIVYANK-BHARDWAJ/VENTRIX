"use client";

import { createBrowserSupabaseClient } from "@/lib/supabase/client";

export const ARENA_BROADCAST_CHANNEL = "ventrix:arena";

export type ArenaBroadcastEvent =
  | "pitch_changed"
  | "market_changed"
  | "offer_changed"
  | "phase_changed"
  | "turn_changed"
  | "results_published";

export type RealtimeConnectionStatus =
  "live" | "reconnecting" | "offline" | "syncing";

export interface ArenaBroadcastPayload {
  readonly event: ArenaBroadcastEvent;
  readonly sentAt: string;
}

/**
 * Subscribes to the Supabase Realtime Broadcast channel for Arena & competition hints.
 * Broadcast messages never carry authoritative balances, roles, or permissions;
 * callers always reconcile authoritative state via PostgreSQL RPCs.
 */
export function subscribeArenaBroadcast(
  onHint: (payload: ArenaBroadcastPayload) => void,
  onStatusChange?: (status: RealtimeConnectionStatus) => void
): () => void {
  const supabase = createBrowserSupabaseClient();
  const channel = supabase.channel(ARENA_BROADCAST_CHANNEL);

  channel
    .on("broadcast", { event: "arena_update" }, (msg) => {
      const data = msg.payload as Partial<ArenaBroadcastPayload> | undefined;
      onHint({
        event: data?.event ?? "market_changed",
        sentAt: data?.sentAt ?? new Date().toISOString(),
      });
    })
    .subscribe((status) => {
      if (!onStatusChange) return;
      if (status === "SUBSCRIBED") {
        onStatusChange("live");
      } else if (status === "CHANNEL_ERROR" || status === "TIMED_OUT") {
        onStatusChange("reconnecting");
      } else if (status === "CLOSED") {
        onStatusChange("offline");
      }
    });

  return () => {
    void supabase.removeChannel(channel);
  };
}

export async function broadcastArenaHint(
  event: ArenaBroadcastEvent
): Promise<void> {
  try {
    const supabase = createBrowserSupabaseClient();
    const channel = supabase.channel(ARENA_BROADCAST_CHANNEL);
    await channel.send({
      type: "broadcast",
      event: "arena_update",
      payload: {
        event,
        sentAt: new Date().toISOString(),
      } satisfies ArenaBroadcastPayload,
    });
    void supabase.removeChannel(channel);
  } catch {
    // Non-fatal: periodic/focus reconciliation guarantees eventual consistency.
  }
}
