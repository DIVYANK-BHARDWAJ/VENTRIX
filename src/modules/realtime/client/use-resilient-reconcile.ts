"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import {
  subscribeArenaBroadcast,
  type ArenaBroadcastEvent,
  type RealtimeConnectionStatus,
} from "@/modules/realtime/client/arena-channel";

export type ReconcileReason =
  | "initial"
  | "broadcast"
  | "focus"
  | "visibility"
  | "online"
  | "fallback"
  | "backoff"
  | "manual";

export interface ReconcileCoordinatorOptions {
  readonly onReconcile: (reason: ReconcileReason) => Promise<boolean>;
  readonly onStateChange?: (state: {
    readonly status: RealtimeConnectionStatus;
    readonly lastSyncedAt: string | null;
    readonly lastReason: ReconcileReason | null;
  }) => void;
  readonly baseBackoffMs?: number;
  readonly maxBackoffMs?: number;
  readonly jitterRatio?: number;
  readonly randomFn?: () => number;
}

export function computeServerClockOffsetMs(
  serverNowIso: string | null | undefined,
  localNowMs: number = Date.now()
): number {
  if (!serverNowIso) return 0;
  const parsed = Date.parse(serverNowIso);
  if (!Number.isFinite(parsed)) return 0;
  return parsed - localNowMs;
}

export function isFreshServerTimestamp(
  incomingIso: string | null | undefined,
  currentIso: string | null | undefined
): boolean {
  if (!incomingIso) return false;
  if (!currentIso) return true;
  const incomingMs = Date.parse(incomingIso);
  const currentMs = Date.parse(currentIso);
  if (!Number.isFinite(incomingMs) || !Number.isFinite(currentMs)) return true;
  return incomingMs >= currentMs;
}

export function computeJitteredDelayMs(
  baseMs: number,
  jitterRatio = 0.25,
  randomFn: () => number = Math.random
): number {
  const safeBase = Math.max(0, baseMs);
  const safeRatio = Math.max(0, Math.min(1, jitterRatio));
  const jitter = Math.floor(safeBase * safeRatio * randomFn());
  return safeBase + jitter;
}

/**
 * Pure, testable reconciliation coordinator with:
 * - In-flight coalescing (max 1 active + max 1 trailing queued request)
 * - Exponential backoff with bounded jitter on transient failure
 * - Safe cleanup on dispose
 */
export function createReconcileCoordinator(
  options: ReconcileCoordinatorOptions
) {
  const baseBackoffMs = options.baseBackoffMs ?? 1500;
  const maxBackoffMs = options.maxBackoffMs ?? 15000;
  const jitterRatio = options.jitterRatio ?? 0.25;
  const randomFn = options.randomFn ?? Math.random;

  let active = false;
  let trailingReason: ReconcileReason | null = null;
  let failureCount = 0;
  let disposed = false;
  let retryTimer: ReturnType<typeof setTimeout> | null = null;
  let lastSyncedAt: string | null = null;

  function emit(
    status: RealtimeConnectionStatus,
    lastReason: ReconcileReason | null
  ) {
    options.onStateChange?.({ status, lastSyncedAt, lastReason });
  }

  function clearRetryTimer() {
    if (retryTimer !== null) {
      clearTimeout(retryTimer);
      retryTimer = null;
    }
  }

  async function trigger(reason: ReconcileReason): Promise<void> {
    if (disposed) return;
    if (active) {
      trailingReason = reason;
      return;
    }

    clearRetryTimer();
    active = true;
    emit("syncing", reason);

    let ok = false;
    try {
      ok = await options.onReconcile(reason);
    } catch {
      ok = false;
    } finally {
      active = false;
    }

    if (disposed) return;

    if (ok) {
      failureCount = 0;
      lastSyncedAt = new Date().toISOString();
      emit("live", reason);
    } else {
      failureCount += 1;
      emit("reconnecting", reason);
      const rawDelay = Math.min(
        maxBackoffMs,
        baseBackoffMs * Math.pow(2, failureCount - 1)
      );
      const delay = computeJitteredDelayMs(rawDelay, jitterRatio, randomFn);
      retryTimer = setTimeout(() => {
        void trigger("backoff");
      }, delay);
    }

    if (trailingReason !== null && ok) {
      const nextReason = trailingReason;
      trailingReason = null;
      await trigger(nextReason);
    } else {
      trailingReason = null;
    }
  }

  function dispose() {
    disposed = true;
    clearRetryTimer();
    trailingReason = null;
  }

  return {
    trigger,
    dispose,
    isActive: () => active,
    hasQueuedTrailing: () => trailingReason !== null,
  };
}

export interface UseResilientReconcileOptions {
  readonly enabled?: boolean;
  readonly subscribeBroadcast?: boolean;
  readonly broadcastFilter?: readonly ArenaBroadcastEvent[];
  readonly fallbackIntervalMs?: number;
  readonly jitterRatio?: number;
  readonly onReconcile: (reason: ReconcileReason) => Promise<boolean>;
}

export function useResilientReconcile(options: UseResilientReconcileOptions) {
  const {
    enabled = true,
    subscribeBroadcast = true,
    broadcastFilter,
    fallbackIntervalMs = 20_000,
    jitterRatio = 0.25,
    onReconcile,
  } = options;

  const [status, setStatus] = useState<RealtimeConnectionStatus>("live");
  const [lastSyncedAt, setLastSyncedAt] = useState<string | null>(null);
  const [lastReason, setLastReason] = useState<ReconcileReason | null>(null);

  const onReconcileRef = useRef(onReconcile);
  useEffect(() => {
    onReconcileRef.current = onReconcile;
  }, [onReconcile]);

  const coordinatorRef = useRef<ReturnType<
    typeof createReconcileCoordinator
  > | null>(null);

  useEffect(() => {
    if (!enabled) return;

    const coordinator = createReconcileCoordinator({
      jitterRatio,
      onReconcile: (reason) => onReconcileRef.current(reason),
      onStateChange: (next) => {
        setStatus((prev) =>
          typeof navigator !== "undefined" && !navigator.onLine
            ? "offline"
            : next.status === "live" && prev === "reconnecting"
              ? "live"
              : next.status
        );
        if (next.lastSyncedAt) setLastSyncedAt(next.lastSyncedAt);
        if (next.lastReason) setLastReason(next.lastReason);
      },
    });
    coordinatorRef.current = coordinator;

    let unsubscribeBroadcast: (() => void) | null = null;
    if (subscribeBroadcast) {
      try {
        unsubscribeBroadcast = subscribeArenaBroadcast(
          (payload) => {
            if (broadcastFilter && !broadcastFilter.includes(payload.event)) {
              return;
            }
            void coordinator.trigger("broadcast");
          },
          (socketStatus) => {
            if (socketStatus === "offline" || socketStatus === "reconnecting") {
              setStatus(socketStatus);
            }
          }
        );
      } catch {
        unsubscribeBroadcast = null;
      }
    }

    const handleFocus = () => {
      void coordinator.trigger("focus");
    };
    const handleVisibility = () => {
      if (document.visibilityState === "visible") {
        void coordinator.trigger("visibility");
      }
    };
    const handleOnline = () => {
      const delay = computeJitteredDelayMs(250, 1.0);
      setTimeout(() => {
        void coordinator.trigger("online");
      }, delay);
    };
    const handleOffline = () => {
      setStatus("offline");
    };

    window.addEventListener("focus", handleFocus);
    document.addEventListener("visibilitychange", handleVisibility);
    window.addEventListener("online", handleOnline);
    window.addEventListener("offline", handleOffline);

    let fallbackTimer: ReturnType<typeof setTimeout> | null = null;
    let cancelled = false;

    const scheduleFallback = () => {
      if (cancelled || fallbackIntervalMs <= 0) return;
      const delay = computeJitteredDelayMs(fallbackIntervalMs, jitterRatio);
      fallbackTimer = setTimeout(() => {
        void coordinator.trigger("fallback").finally(() => {
          scheduleFallback();
        });
      }, delay);
    };
    scheduleFallback();

    return () => {
      cancelled = true;
      if (fallbackTimer !== null) clearTimeout(fallbackTimer);
      window.removeEventListener("focus", handleFocus);
      document.removeEventListener("visibilitychange", handleVisibility);
      window.removeEventListener("online", handleOnline);
      window.removeEventListener("offline", handleOffline);
      unsubscribeBroadcast?.();
      coordinator.dispose();
      coordinatorRef.current = null;
    };
  }, [
    enabled,
    subscribeBroadcast,
    fallbackIntervalMs,
    jitterRatio,
    broadcastFilter,
  ]);

  const triggerReconcile = useCallback(
    async (reason: ReconcileReason = "manual") => {
      await coordinatorRef.current?.trigger(reason);
    },
    []
  );

  return {
    connectionStatus: status,
    lastSyncedAt,
    lastReason,
    triggerReconcile,
  };
}
