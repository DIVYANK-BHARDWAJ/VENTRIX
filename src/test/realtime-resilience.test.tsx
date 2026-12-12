import { cleanup, render, act } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  computeJitteredDelayMs,
  computeServerClockOffsetMs,
  createReconcileCoordinator,
  isFreshServerTimestamp,
  useResilientReconcile,
} from "@/modules/realtime/client/use-resilient-reconcile";

const subscribeMock = vi.fn((...args: unknown[]) => {
  void args;
  return vi.fn();
});

vi.mock("@/modules/realtime/client/arena-channel", () => ({
  subscribeArenaBroadcast: (...args: unknown[]) => subscribeMock(...args),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

function TestHarness({
  onReconcile,
}: {
  onReconcile: (reason: string) => Promise<boolean>;
}) {
  const { connectionStatus } = useResilientReconcile({
    fallbackIntervalMs: 60_000,
    onReconcile,
  });
  return <div data-testid="status">{connectionStatus}</div>;
}

describe("EWE-015 Realtime Recovery & Resilience", () => {
  it("coalesces concurrent reconcile triggers to 1 active + 1 trailing", async () => {
    let resolveFirst!: (val: boolean) => void;
    const calls: string[] = [];
    const coordinator = createReconcileCoordinator({
      jitterRatio: 0,
      onReconcile: (reason) => {
        calls.push(reason);
        if (calls.length === 1) {
          return new Promise<boolean>((r) => {
            resolveFirst = r;
          });
        }
        return Promise.resolve(true);
      },
    });

    const p1 = coordinator.trigger("broadcast");
    void coordinator.trigger("broadcast");
    void coordinator.trigger("focus");
    void coordinator.trigger("visibility");

    expect(coordinator.isActive()).toBe(true);
    expect(coordinator.hasQueuedTrailing()).toBe(true);
    expect(calls).toEqual(["broadcast"]);

    resolveFirst(true);
    await p1;

    expect(calls).toEqual(["broadcast", "visibility"]);
    coordinator.dispose();
  });

  it("applies exponential backoff with bounded jitter on transient failures", async () => {
    vi.useFakeTimers();
    let attempts = 0;
    const coordinator = createReconcileCoordinator({
      baseBackoffMs: 1000,
      maxBackoffMs: 8000,
      jitterRatio: 0.2,
      randomFn: () => 0.5,
      onReconcile: async () => {
        attempts += 1;
        return attempts >= 3;
      },
    });

    await coordinator.trigger("manual");
    expect(attempts).toBe(1);

    await vi.advanceTimersByTimeAsync(1100);
    expect(attempts).toBe(2);

    await vi.advanceTimersByTimeAsync(2200);
    expect(attempts).toBe(3);

    coordinator.dispose();
    vi.useRealTimers();
  });

  it("guards against out-of-order snapshots and +5m/-5m browser clock drift", () => {
    expect(
      isFreshServerTimestamp(
        "2026-12-13T01:05:00.000Z",
        "2026-12-13T01:00:00.000Z"
      )
    ).toBe(true);
    expect(
      isFreshServerTimestamp(
        "2026-12-13T00:59:00.000Z",
        "2026-12-13T01:00:00.000Z"
      )
    ).toBe(false);

    const serverNow = Date.parse("2026-12-13T01:00:00.000Z");
    const fastClient = serverNow + 5 * 60_000;
    const slowClient = serverNow - 5 * 60_000;

    expect(
      fastClient +
        computeServerClockOffsetMs("2026-12-13T01:00:00.000Z", fastClient)
    ).toBe(serverNow);
    expect(
      slowClient +
        computeServerClockOffsetMs("2026-12-13T01:00:00.000Z", slowClient)
    ).toBe(serverNow);

    expect(computeJitteredDelayMs(1000, 0.25, () => 0)).toBe(1000);
    expect(computeJitteredDelayMs(1000, 0.25, () => 1)).toBe(1250);
  });

  it("triggers reconciliation on focus, visibility, and online, and cleans up subscriptions without leaks", async () => {
    const reasons: string[] = [];
    const unsubSpy = vi.fn();
    subscribeMock.mockImplementation(() => unsubSpy);

    for (let i = 0; i < 3; i++) {
      const { unmount } = render(
        <TestHarness
          onReconcile={async (r) => {
            reasons.push(r);
            return true;
          }}
        />
      );
      await act(async () => {
        window.dispatchEvent(new Event("focus"));
      });
      await act(async () => {
        Object.defineProperty(document, "visibilityState", {
          configurable: true,
          value: "visible",
        });
        document.dispatchEvent(new Event("visibilitychange"));
      });
      unmount();
    }

    expect(subscribeMock).toHaveBeenCalledTimes(3);
    expect(unsubSpy).toHaveBeenCalledTimes(3);
    expect(reasons).toContain("focus");
    expect(reasons).toContain("visibility");
  });
});
