"use client";

import { useCallback, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  AlertTriangle,
  ArrowRight,
  RefreshCw,
  ShieldAlert,
  Users,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixErrorState,
  VentrixLiveBadge,
  VentrixMetric,
  VentrixPanel,
  VentrixProgress,
  VentrixStatus,
  VentrixSuccessState,
} from "@/components/ventrix";
import { getAdminControlTowerSnapshotAction } from "@/modules/admin/server/actions";
import type {
  AdminActionKey,
  AdminControlTowerSnapshot,
} from "@/modules/admin/types";
import { advanceNextPhaseAction } from "@/modules/event-state/server/actions";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import { adminFinalizeRoundTwoAction } from "@/modules/judging/server/actions";
import {
  adminFinalizeCompetitionAction,
  adminSetAssessmentBandAction,
} from "@/modules/leaderboard/server/actions";
import type { JudgeRoundThreeFinalist } from "@/modules/leaderboard/types";
import { broadcastArenaHint } from "@/modules/realtime/client/arena-channel";
import {
  isFreshServerTimestamp,
  useResilientReconcile,
} from "@/modules/realtime/client/use-resilient-reconcile";
import {
  adminFinalizeRoundOneAction,
  adminInitializeR1DynamicScenariosAction,
  adminResolveR1TurnAction,
  adminSetR1TurnAction,
} from "@/modules/round-one/server/actions";
import {
  adminControlArenaPitchAction,
  adminInitializePitchSequenceAction,
} from "@/modules/round-three/server/actions";
import { getPitchStageLabel } from "@/modules/round-three/utils/helpers";
import { adminSetR2DeadlineAction } from "@/modules/round-two/server/actions";
import {
  adminFreezeMarketAction,
  adminInitializeWalletsAction,
} from "@/modules/trading/server/actions";

type ConfirmableAction =
  | "LOCK_ROUND_1"
  | "FINALIZE_ROUND_1"
  | "FINALIZE_ROUND_2"
  | "FREEZE_MARKET"
  | "FINALIZE_COMPETITION"
  | "PUBLISH_RESULTS";

const CONFIRM_MESSAGES: Record<ConfirmableAction, string> = {
  LOCK_ROUND_1:
    "Lock Round 1 now? Participants will no longer be able to submit or co-sign Round 1 decisions.",
  FINALIZE_ROUND_1:
    "Finalize Round 1 now? This computes Survival Valuation, marks bankrupt teams, and locks Top-L Round 2 qualifiers.",
  FINALIZE_ROUND_2:
    "Finalize Round 2 now? This locks judge scores, computes cumulative rankings, and promotes Round 3 finalists.",
  FREEZE_MARKET:
    "Freeze & reconcile the market now? All remaining PENDING offers will be expired and refunded to investor wallets.",
  FINALIZE_COMPETITION:
    "Finalize competition results now? This computes portfolio valuations, grand totals, and all 5 awards immutably.",
  PUBLISH_RESULTS:
    "Publish final results now? The /leaderboard will become visible to all participants.",
};

export function AdminControlTower({
  initialSnapshot,
  initialResultsFinalized = false,
  initialFinalistBands = [],
}: Readonly<{
  initialSnapshot: AdminControlTowerSnapshot;
  initialResultsFinalized?: boolean;
  initialFinalistBands?: readonly JudgeRoundThreeFinalist[];
}>) {
  const router = useRouter();
  const [snapshot, setSnapshot] =
    useState<AdminControlTowerSnapshot>(initialSnapshot);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [confirmAction, setConfirmAction] = useState<ConfirmableAction | null>(
    null
  );
  const [r1TurnInput, setR1TurnInput] = useState(() =>
    String(Math.max(1, initialSnapshot.roundOne.currentTurn))
  );
  const [r2DeadlineInput, setR2DeadlineInput] = useState(
    () =>
      initialSnapshot.roundTwo.deadline ??
      new Date(Date.now() + 30 * 60_000).toISOString()
  );

  const actionMap = new Map(snapshot.actions.map((a) => [a.action, a]));
  const isAvailable = (key: AdminActionKey): boolean =>
    actionMap.get(key)?.available ?? false;

  const refreshSnapshot = useCallback(async () => {
    const res = await getAdminControlTowerSnapshotAction();
    if (res.ok) {
      setSnapshot((prev) =>
        isFreshServerTimestamp(
          res.snapshot.phaseStatus.serverNow,
          prev.phaseStatus.serverNow
        )
          ? res.snapshot
          : prev
      );
      return true;
    }
    setError(res.message);
    return false;
  }, []);

  const { connectionStatus, triggerReconcile } = useResilientReconcile({
    fallbackIntervalMs: 15_000,
    onReconcile: refreshSnapshot,
  });

  async function runAdminAction(
    fn: () => Promise<{ ok: boolean; message?: string }>,
    successMsg: string,
    broadcastHint?: "pitch_changed" | "market_changed"
  ) {
    setError(null);
    setNotice(null);
    setConfirmAction(null);
    setLoading(true);
    try {
      const res = await fn();
      if (!res.ok) {
        setError(res.message ?? "Unable to complete operation.");
        await refreshSnapshot();
        return;
      }
      if (broadcastHint) {
        await broadcastArenaHint(broadcastHint);
      }
      await refreshSnapshot();
      setNotice(successMsg);
      router.refresh();
    } finally {
      setLoading(false);
    }
  }

  const { phaseStatus, teamCounts, roundOne, roundTwo, judging, roundThree } =
    snapshot;

  const pitchRemainingSec =
    roundThree.pitchEndsAt !== null
      ? Math.max(
          0,
          Math.floor(
            (Date.parse(roundThree.pitchEndsAt) -
              Date.parse(phaseStatus.serverNow)) /
              1000
          )
        )
      : null;

  return (
    <div id="overview" className="space-y-6">
      {/* Control Tower Quick Navigation Bar */}
      <nav
        aria-label="Admin Control Tower Sections"
        className="border-border bg-surface-1 flex flex-wrap items-center gap-2 rounded-lg border px-3 py-2 text-xs"
      >
        <a
          href="#overview"
          className="bg-surface-3 text-primary rounded px-2.5 py-1 font-medium"
        >
          Overview
        </a>
        <Link
          href="/admin/teams"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Teams &amp; Participants
        </Link>
        <Link
          href="/admin/staff"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Staff &amp; Access
        </Link>
        <a
          href="#r1-operations"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Round 1 Operations
        </a>
        <a
          href="#r2-judging"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Round 2 / Judging
        </a>
        <a
          href="#r3-arena"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Equity Arena Controls
        </a>
        <a
          href="#results-scoring"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Results &amp; Bands
        </a>
        <Link
          href="/leaderboard"
          className="text-muted-foreground hover:bg-surface-2 hover:text-foreground rounded px-2.5 py-1 font-medium"
        >
          Results / Leaderboard
        </Link>
      </nav>

      {/* Top Broadcast Command Header */}
      <VentrixPanel
        title={`${getPhaseLabel(phaseStatus.phase)} (${phaseStatus.phase})`}
        subtitle={`Server Time: ${phaseStatus.serverNow} | Teams: ${teamCounts.totalTeams} (R1: ${teamCounts.activeR1}, R2: ${teamCounts.qualifiedR2}, R3: ${teamCounts.qualifiedR3}, Elim R1: ${teamCounts.eliminatedR1}, Elim R2: ${teamCounts.eliminatedR2})`}
        accentTop
        action={
          <div className="flex flex-wrap items-center gap-2">
            <VentrixLiveBadge label="VENTRIX Admin Control Tower" active />
            <VentrixStatus
              label={`Wallets: ${phaseStatus.walletsFrozen ? "FROZEN" : "ACTIVE"}`}
              tone={phaseStatus.walletsFrozen ? "negative" : "positive"}
            />
            <VentrixStatus label={`Sync: ${connectionStatus}`} tone="neutral" />
            <Button
              variant="outline"
              size="sm"
              disabled={loading}
              onClick={() => void triggerReconcile("manual")}
              className="border-border bg-surface-2 hover:bg-surface-3 h-7 text-xs"
            >
              <RefreshCw className="mr-1.5 h-3 w-3" />
              Refresh Snapshot
            </Button>
          </div>
        }
      >
        {error || notice || confirmAction || snapshot.warnings.length > 0 ? (
          <div className="space-y-3">
            {error ? (
              <VentrixErrorState title="Operation Rejected" message={error} />
            ) : null}
            {notice ? <VentrixSuccessState message={notice} /> : null}

            {confirmAction ? (
              <div className="border-warning/50 bg-warning/10 rounded-lg border p-4 text-sm">
                <div className="text-warning flex items-center gap-2 font-semibold">
                  <AlertTriangle className="h-4 w-4" />
                  Confirm Irreversible Operator Action
                </div>
                <p className="text-foreground mt-1.5 text-xs">
                  {CONFIRM_MESSAGES[confirmAction]}
                </p>
                <div className="mt-3 flex gap-2">
                  <Button
                    size="sm"
                    variant="destructive"
                    disabled={loading}
                    onClick={() => {
                      if (confirmAction === "LOCK_ROUND_1") {
                        void runAdminAction(
                          () => advanceNextPhaseAction(),
                          "Transitioned to R1_ELIMINATION_LOCKED."
                        );
                      } else if (confirmAction === "FINALIZE_ROUND_1") {
                        void runAdminAction(
                          () => adminFinalizeRoundOneAction(),
                          "Round 1 finalized."
                        );
                      } else if (confirmAction === "FINALIZE_ROUND_2") {
                        void runAdminAction(
                          () => adminFinalizeRoundTwoAction(),
                          "Round 2 finalized."
                        );
                      } else if (confirmAction === "FREEZE_MARKET") {
                        void runAdminAction(
                          () => adminFreezeMarketAction(),
                          "Market frozen and reconciled.",
                          "market_changed"
                        );
                      } else if (confirmAction === "FINALIZE_COMPETITION") {
                        void runAdminAction(
                          () => adminFinalizeCompetitionAction(),
                          "Competition results finalized."
                        );
                      } else if (confirmAction === "PUBLISH_RESULTS") {
                        void runAdminAction(
                          () => advanceNextPhaseAction(),
                          "Published final competition results (RESULTS_PUBLISHED)."
                        );
                      }
                    }}
                  >
                    Confirm Action
                  </Button>
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={loading}
                    onClick={() => setConfirmAction(null)}
                    className="border-border bg-surface-1"
                  >
                    Cancel
                  </Button>
                </div>
              </div>
            ) : null}

            {snapshot.warnings.length > 0 ? (
              <div className="space-y-2">
                <p className="text-warning flex items-center gap-1.5 font-mono text-[11px] font-semibold tracking-wider uppercase">
                  <ShieldAlert className="h-3.5 w-3.5" />
                  Operational Warnings ({snapshot.warnings.length})
                </p>
                <div className="grid gap-2 md:grid-cols-2">
                  {snapshot.warnings.map((w) => (
                    <div
                      key={w.code}
                      className="border-border bg-surface-2 rounded-lg border p-3 text-xs"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-foreground font-semibold">
                          {w.title}
                        </span>
                        <VentrixStatus
                          label={w.code}
                          tone={
                            w.severity === "critical" ? "negative" : "warning"
                          }
                        />
                      </div>
                      <p className="text-muted-foreground mt-1">{w.message}</p>
                    </div>
                  ))}
                </div>
              </div>
            ) : null}
          </div>
        ) : (
          <div className="grid gap-3 sm:grid-cols-4">
            <VentrixMetric label="Total Teams" value={teamCounts.totalTeams} />
            <VentrixMetric
              label="Active R1"
              value={teamCounts.activeR1}
              tone="accent"
            />
            <VentrixMetric
              label="Qualified R2"
              value={teamCounts.qualifiedR2}
              tone="strategic"
            />
            <VentrixMetric
              label="Qualified R3"
              value={teamCounts.qualifiedR3}
              tone="positive"
            />
          </div>
        )}
      </VentrixPanel>

      {/* Global Phase Control & Action Matrix */}
      <VentrixPanel
        title="Global Phase Control"
        subtitle={`Next Phase: ${
          phaseStatus.nextPhase
            ? `${getPhaseLabel(phaseStatus.nextPhase)} (${phaseStatus.nextPhase})`
            : "Terminal Phase"
        }`}
      >
        <div className="space-y-4">
          <div className="flex flex-wrap items-center gap-2">
            {phaseStatus.phase === "LOBBY" && (
              <Button
                disabled={loading || !isAvailable("START_ROUND_1")}
                onClick={() =>
                  void runAdminAction(
                    () => advanceNextPhaseAction(),
                    "Started Round 1 (R1_ACTIVE)."
                  )
                }
                className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
              >
                Start Round 1
              </Button>
            )}
            {phaseStatus.phase === "R1_ACTIVE" && (
              <Button
                disabled={loading || !isAvailable("LOCK_ROUND_1")}
                onClick={() => setConfirmAction("LOCK_ROUND_1")}
                className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
              >
                Lock Round 1
              </Button>
            )}
            {phaseStatus.phase === "R1_ELIMINATION_LOCKED" && (
              <Button
                disabled={loading || !isAvailable("MOVE_TO_R2_BUILD")}
                onClick={() =>
                  void runAdminAction(
                    () => advanceNextPhaseAction(),
                    "Transitioned to R2_BUILD."
                  )
                }
                className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
              >
                Move to R2 Build
              </Button>
            )}
            {phaseStatus.phase === "R2_BUILD" && (
              <Button
                disabled={loading || !isAvailable("MOVE_TO_R2_JUDGING")}
                onClick={() =>
                  void runAdminAction(
                    () => advanceNextPhaseAction(),
                    "Transitioned to R2_JUDGING."
                  )
                }
                className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
              >
                Move to R2 Judging
              </Button>
            )}
            {phaseStatus.phase === "R2_JUDGING" && (
              <Button
                disabled={loading || !isAvailable("MOVE_TO_R3_ARENA")}
                onClick={() =>
                  void runAdminAction(
                    () => advanceNextPhaseAction(),
                    "Transitioned to R3_ARENA_LIVE."
                  )
                }
                className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
              >
                Move to R3 Arena
              </Button>
            )}
            <Button
              variant="outline"
              disabled={
                loading ||
                phaseStatus.phase !== "R3_MARKET_FROZEN" ||
                initialResultsFinalized
              }
              onClick={() => setConfirmAction("FINALIZE_COMPETITION")}
              className="border-border bg-surface-2 hover:bg-surface-3"
            >
              {initialResultsFinalized
                ? "Results Finalized"
                : "Finalize Results"}
            </Button>
            <Button
              variant="outline"
              disabled={
                loading ||
                phaseStatus.phase !== "R3_MARKET_FROZEN" ||
                !initialResultsFinalized
              }
              onClick={() => setConfirmAction("PUBLISH_RESULTS")}
              className="border-border bg-surface-2 hover:bg-surface-3"
            >
              {phaseStatus.phase === "RESULTS_PUBLISHED"
                ? "Results Published"
                : "Publish Results"}
            </Button>
          </div>

          <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
            {snapshot.actions.map((item) => (
              <div
                key={item.action}
                className="border-border bg-surface-2 flex items-center justify-between rounded-md border px-3 py-2 text-xs"
              >
                <span className="text-foreground font-medium">
                  {item.label}
                </span>
                <VentrixStatus
                  label={
                    item.available
                      ? "READY"
                      : item.alreadyCompleted
                        ? "DONE"
                        : "BLOCKED"
                  }
                  tone={
                    item.available
                      ? "positive"
                      : item.alreadyCompleted
                        ? "accent"
                        : "neutral"
                  }
                />
              </div>
            ))}
          </div>
        </div>
      </VentrixPanel>

      {/* Primary Grid: Round 1, Round 2, Judging, Round 3 Init */}
      <div id="r1-operations" className="grid gap-6 md:grid-cols-2">
        <VentrixPanel
          title="Round 1 — The Genesis"
          subtitle={`Turn ${roundOne.currentTurn} / 8 | Deadline: ${roundOne.turnEndsAt ?? "None"}`}
          action={
            <VentrixStatus
              label={roundOne.finalized ? "Already Finalized" : "Pending"}
              tone={roundOne.finalized ? "positive" : "neutral"}
            />
          }
        >
          <div className="space-y-4 text-sm">
            <div className="tabular-financial grid grid-cols-2 gap-2 font-mono text-xs">
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Entrants: {roundOne.entrants}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Advance Limit: {roundOne.advanceLimit}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Survivors: {roundOne.survivors}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Bankrupt: {roundOne.bankrupt}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Qualified R2: {roundOne.qualified}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Eliminated by Rank: {roundOne.eliminatedByRank}
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <Button
                size="sm"
                variant="outline"
                disabled={loading || phaseStatus.phase !== "LOBBY"}
                onClick={() =>
                  void runAdminAction(
                    () => adminInitializeR1DynamicScenariosAction(),
                    "Initialized dynamic Round 1 scenarios (R1_DYNAMIC_V1)."
                  )
                }
                className="border-border bg-surface-2"
              >
                Init Dynamic R1 Scenarios
              </Button>
              <Input
                type="number"
                min={1}
                max={8}
                value={r1TurnInput}
                onChange={(e) => setR1TurnInput(e.target.value)}
                className="tabular-financial bg-surface-2 border-border w-20 font-mono"
              />
              <Button
                size="sm"
                variant="outline"
                disabled={loading || phaseStatus.phase !== "R1_ACTIVE"}
                onClick={() =>
                  void runAdminAction(
                    () =>
                      adminSetR1TurnAction(
                        Math.min(8, Math.max(1, Number(r1TurnInput) || 1)),
                        90
                      ),
                    `Opened Round 1 Turn ${r1TurnInput}.`
                  )
                }
                className="border-border bg-surface-2"
              >
                Open Turn (90s)
              </Button>
              <Button
                size="sm"
                variant="outline"
                disabled={loading || phaseStatus.phase !== "R1_ACTIVE"}
                onClick={() =>
                  void runAdminAction(
                    () =>
                      adminResolveR1TurnAction(
                        Math.max(1, roundOne.currentTurn || 1)
                      ),
                    `Resolved Round 1 Turn ${roundOne.currentTurn}.`
                  )
                }
                className="border-border bg-surface-2"
              >
                Resolve Turn
              </Button>
              <Button
                size="sm"
                disabled={loading || !isAvailable("FINALIZE_ROUND_1")}
                onClick={() => setConfirmAction("FINALIZE_ROUND_1")}
                className="bg-primary text-primary-foreground hover:bg-primary/90"
              >
                {roundOne.finalized ? "Finalized" : "Finalize Round 1"}
              </Button>
            </div>
          </div>
        </VentrixPanel>

        <div id="r2-judging" className="contents">
          <VentrixPanel
            title="Round 2 — Build & Value"
            subtitle={`Deadline: ${roundTwo.deadline ?? "Not Set"}`}
            action={
              <VentrixStatus
                label={
                  roundTwo.finalized
                    ? "Finalized"
                    : roundTwo.deadlineExpired
                      ? "Window Closed"
                      : roundTwo.deadline
                        ? "Window Open"
                        : "No Deadline"
                }
                tone={
                  roundTwo.finalized
                    ? "positive"
                    : roundTwo.deadlineExpired
                      ? "warning"
                      : "accent"
                }
              />
            }
          >
            <div className="space-y-4 text-sm">
              <div className="tabular-financial grid grid-cols-2 gap-2 font-mono text-xs">
                <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                  Qualified Teams: {roundTwo.qualifiedTeams}
                </div>
                <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                  Startups Created: {roundTwo.startupsCreated}
                </div>
                <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                  READY: {roundTwo.readySubmissions}
                </div>
                <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                  INCOMPLETE: {roundTwo.incompleteSubmissions}
                </div>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <Input
                  value={r2DeadlineInput}
                  onChange={(e) => setR2DeadlineInput(e.target.value)}
                  aria-label="Round 2 deadline ISO"
                  className="bg-surface-2 border-border flex-1 font-mono text-xs"
                />
                <Button
                  size="sm"
                  variant="outline"
                  disabled={loading || !isAvailable("SET_R2_DEADLINE")}
                  onClick={() =>
                    void runAdminAction(
                      () => adminSetR2DeadlineAction(r2DeadlineInput),
                      "Updated Round 2 deadline."
                    )
                  }
                  className="border-border bg-surface-2"
                >
                  Set Deadline
                </Button>
              </div>
            </div>
          </VentrixPanel>
        </div>

        {/* Judging Progress */}
        <VentrixPanel
          title="Judging Progress"
          subtitle={`${judging.completedScorecards} / ${judging.requiredScorecards} scorecards (${judging.missingScorecards} missing)`}
          action={
            <VentrixStatus
              label={`${judging.progressPct}% Complete`}
              tone="accent"
            />
          }
        >
          <div className="space-y-4 text-sm">
            <VentrixProgress
              value={judging.progressPct}
              max={100}
              tone="accent"
            />
            <div className="tabular-financial grid grid-cols-2 gap-2 font-mono text-xs">
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Active Judges: {judging.activeJudges}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Judgeable Startups: {judging.judgeableStartups}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Qualified R3: {roundTwo.qualifiedR3}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Status: {roundTwo.finalized ? "Already Finalized" : "Open"}
              </div>
            </div>
            <Button
              size="sm"
              disabled={loading || !isAvailable("FINALIZE_ROUND_2")}
              onClick={() => setConfirmAction("FINALIZE_ROUND_2")}
              className="bg-primary text-primary-foreground hover:bg-primary/90"
            >
              {roundTwo.finalized ? "Round 2 Finalized" : "Finalize Round 2"}
            </Button>
          </div>
        </VentrixPanel>

        <VentrixPanel
          title="Round 3 Initialization"
          subtitle={`Finalists (QUALIFIED_R3): ${roundThree.qualifiedR3}`}
        >
          <div className="space-y-4 text-sm">
            <div className="grid grid-cols-2 gap-2 font-mono text-xs">
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Wallets:{" "}
                {roundThree.walletsInitialized
                  ? `Initialized (${roundThree.walletTotalFundingEc} EC)`
                  : "Not Initialized"}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Pitch Order:{" "}
                {roundThree.pitchSequenceInitialized
                  ? `Initialized (${roundThree.pitchSequenceCount})`
                  : "Not Initialized"}
              </div>
            </div>
            <div className="flex flex-wrap gap-2">
              <Button
                size="sm"
                variant="outline"
                disabled={loading || !isAvailable("INITIALIZE_WALLETS")}
                onClick={() =>
                  void runAdminAction(
                    () => adminInitializeWalletsAction(),
                    "Initialized Round 3 wallets."
                  )
                }
                className="border-border bg-surface-2"
              >
                {roundThree.walletsInitialized
                  ? "Wallets Initialized"
                  : "Initialize Wallets"}
              </Button>
              <Button
                size="sm"
                variant="outline"
                disabled={loading || !isAvailable("INITIALIZE_PITCH_ORDER")}
                onClick={() =>
                  void runAdminAction(
                    () => adminInitializePitchSequenceAction(),
                    "Initialized deterministic pitch order.",
                    "pitch_changed"
                  )
                }
                className="border-border bg-surface-2"
              >
                {roundThree.pitchSequenceInitialized
                  ? "Pitch Order Initialized"
                  : "Initialize Pitch Order"}
              </Button>
            </div>
          </div>
        </VentrixPanel>
      </div>

      {/* Secondary: Live Arena + Market Controls */}
      <div id="r3-arena" className="grid gap-6 md:grid-cols-2">
        <VentrixPanel
          title="Live Arena Controls"
          subtitle={`Slot ${roundThree.pitchPosition} / ${roundThree.qualifiedR3} | Active Startup: ${roundThree.activeStartupName ?? "None"} | Time Remaining: ${pitchRemainingSec !== null ? `${pitchRemainingSec}s` : "—"}`}
          action={
            <VentrixStatus
              label={getPitchStageLabel(roundThree.pitchStage)}
              tone="accent"
            />
          }
        >
          <div className="space-y-3 text-sm">
            <p className="text-muted-foreground font-mono text-xs">
              Completed Pitches: {roundThree.completedPitches} /{" "}
              {roundThree.qualifiedR3}
            </p>
            <div className="flex flex-wrap gap-2">
              <Button
                size="sm"
                disabled={loading || !isAvailable("START_PITCH")}
                onClick={() =>
                  void runAdminAction(
                    () => adminControlArenaPitchAction("START_PITCH"),
                    "Started pitch slot.",
                    "pitch_changed"
                  )
                }
                className="bg-primary text-primary-foreground hover:bg-primary/90"
              >
                Start Pitch
              </Button>
              <Button
                size="sm"
                variant="outline"
                disabled={loading || !isAvailable("ADVANCE_PITCH")}
                onClick={() =>
                  void runAdminAction(
                    () => adminControlArenaPitchAction("ADVANCE_STAGE"),
                    "Advanced pitch stage.",
                    "pitch_changed"
                  )
                }
                className="border-border bg-surface-2"
              >
                Advance Stage
              </Button>
              <Button
                size="sm"
                variant="outline"
                disabled={loading || !isAvailable("NEXT_PITCH")}
                onClick={() =>
                  void runAdminAction(
                    () => adminControlArenaPitchAction("NEXT_PITCH"),
                    "Moved to next pitch slot.",
                    "pitch_changed"
                  )
                }
                className="border-border bg-surface-2"
              >
                Next Pitch
              </Button>
            </div>
          </div>
        </VentrixPanel>

        <VentrixPanel
          title="Market Controls"
          subtitle={`Available EC: ${roundThree.market.totalAvailableEc} | Reserved EC: ${roundThree.market.totalReservedEc}`}
          action={
            <VentrixStatus
              label={roundThree.market.marketFrozen ? "FROZEN" : "OPEN"}
              tone={roundThree.market.marketFrozen ? "negative" : "positive"}
            />
          }
        >
          <div className="space-y-3 text-sm">
            <div className="tabular-financial grid grid-cols-3 gap-2 font-mono text-xs">
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Pending: {roundThree.market.pendingOffers}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Accepted: {roundThree.market.acceptedOffers}
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-1.5">
                Expired: {roundThree.market.expiredOffers}
              </div>
            </div>
            <Button
              size="sm"
              variant="destructive"
              disabled={loading || !isAvailable("FREEZE_MARKET")}
              onClick={() => setConfirmAction("FREEZE_MARKET")}
            >
              {roundThree.market.marketFrozen
                ? "Market Frozen"
                : "Freeze & Reconcile"}
            </Button>
          </div>
        </VentrixPanel>
      </div>

      {/* Final Scoring, Multipliers & Results Panel */}
      <div id="results-scoring">
        <VentrixPanel
          title="Final Scoring & Assessment Bands"
          subtitle="Assign startup performance multipliers (2.0x / 1.5x / 1.0x / 0.75x) and finalize/publish results."
          action={
            <VentrixStatus
              label={
                initialResultsFinalized
                  ? "Results Finalized"
                  : "Pending Finalization"
              }
              tone={initialResultsFinalized ? "positive" : "warning"}
            />
          }
        >
          {initialFinalistBands.length === 0 ? (
            <p className="text-muted-foreground text-xs">
              No QUALIFIED_R3 finalists.
            </p>
          ) : (
            <div className="space-y-2 text-xs">
              {initialFinalistBands.map((f) => (
                <div
                  key={f.startupId}
                  className="border-border bg-surface-2 flex flex-wrap items-center justify-between gap-2 rounded-lg border px-3 py-2.5"
                >
                  <div>
                    <span className="text-foreground font-semibold">
                      {f.startupName}
                    </span>{" "}
                    ({f.teamName}) — Band:{" "}
                    <span className="text-primary font-mono font-semibold">
                      {f.assessmentBand ?? "UNASSIGNED"} ({f.multiplier}x)
                    </span>
                  </div>
                  <div className="flex flex-wrap gap-1.5">
                    {(["EXCEPTIONAL", "STRONG", "MEETS", "WEAK"] as const).map(
                      (band) => (
                        <Button
                          key={band}
                          size="sm"
                          variant={
                            f.assessmentBand === band ? "default" : "outline"
                          }
                          disabled={
                            loading ||
                            initialResultsFinalized ||
                            (phaseStatus.phase !== "R3_ARENA_LIVE" &&
                              phaseStatus.phase !== "R3_MARKET_FROZEN")
                          }
                          onClick={() =>
                            void runAdminAction(
                              () =>
                                adminSetAssessmentBandAction(f.startupId, band),
                              `Assigned ${band} band to ${f.startupName}.`
                            )
                          }
                          className={
                            f.assessmentBand === band
                              ? "bg-primary text-primary-foreground h-7 text-[11px]"
                              : "border-border bg-surface-1 h-7 text-[11px]"
                          }
                        >
                          {band}
                        </Button>
                      )
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </VentrixPanel>
      </div>

      {/* Staff & Access + Teams & Participants Navigation */}
      <div className="grid gap-6 md:grid-cols-2">
        <VentrixPanel
          title="Staff & Access"
          subtitle="Provision and govern ADMIN and JUDGE accounts without Supabase Studio."
          action={<Users className="text-primary h-4 w-4" />}
        >
          <div className="flex flex-wrap items-center justify-between gap-4">
            <div className="text-muted-foreground text-xs">
              Create Judges or additional Admins, manage role transitions with
              Last-Admin Protection, deactivate/reactivate accounts, and reset
              temporary credentials.
            </div>
            <Link
              href="/admin/staff"
              className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex items-center gap-1.5 rounded-md px-4 py-2 text-xs font-semibold transition-colors"
            >
              Open Staff &amp; Access (/admin/staff)
              <ArrowRight className="h-3.5 w-3.5" />
            </Link>
          </div>
        </VentrixPanel>

        <VentrixPanel
          title="Teams & Participants"
          subtitle="Generate unpredictable team codes, inspect 4/4 rosters, and recover lost participant seats."
          action={<Users className="text-positive h-4 w-4" />}
        >
          <div className="flex flex-wrap items-center justify-between gap-4">
            <div className="text-muted-foreground text-xs">
              Provision competing teams with server-generated codes, track
              CEO/CTO/CFO/CMO onboarding coverage, and perform audited role
              recovery.
            </div>
            <Link
              href="/admin/teams"
              className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex items-center gap-1.5 rounded-md px-4 py-2 text-xs font-semibold transition-colors"
            >
              Open Teams &amp; Participants (/admin/teams)
              <ArrowRight className="h-3.5 w-3.5" />
            </Link>
          </div>
        </VentrixPanel>
      </div>

      {/* Audit Timeline */}
      <VentrixPanel
        title="Audit Timeline"
        subtitle="Authoritative phase transitions, finalizations, and Round 3 initializations"
      >
        {snapshot.auditTimeline.length === 0 ? (
          <p className="text-muted-foreground text-sm">
            No audit events recorded yet.
          </p>
        ) : (
          <div className="space-y-2">
            {snapshot.auditTimeline.map((evt) => (
              <div
                key={evt.id}
                className="border-border bg-surface-2 flex flex-wrap items-center justify-between gap-2 rounded-lg border px-3 py-2 text-xs"
              >
                <div className="flex items-center gap-2">
                  <VentrixStatus label={evt.eventType} tone="accent" />
                  <span className="text-foreground font-medium">
                    {evt.summary}
                  </span>
                </div>
                <div className="text-muted-foreground font-mono text-[11px]">
                  {evt.actorLabel} · {evt.occurredAt}
                </div>
              </div>
            ))}
          </div>
        )}
      </VentrixPanel>
    </div>
  );
}
