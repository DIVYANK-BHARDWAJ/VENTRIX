"use client";

import { useCallback, useState } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Separator } from "@/components/ui/separator";
import { getAdminControlTowerSnapshotAction } from "@/modules/admin/server/actions";
import type {
  AdminActionKey,
  AdminControlTowerSnapshot,
} from "@/modules/admin/types";
import {
  adminFinalizeCompetitionAction,
  adminSetAssessmentBandAction,
} from "@/modules/leaderboard/server/actions";
import type { JudgeRoundThreeFinalist } from "@/modules/leaderboard/types";
import { advanceNextPhaseAction } from "@/modules/event-state/server/actions";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import { adminFinalizeRoundTwoAction } from "@/modules/judging/server/actions";
import { broadcastArenaHint } from "@/modules/realtime/client/arena-channel";
import {
  isFreshServerTimestamp,
  useResilientReconcile,
} from "@/modules/realtime/client/use-resilient-reconcile";
import {
  adminFinalizeRoundOneAction,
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
    <div className="mx-auto w-full max-w-6xl space-y-6">
      {/* Top: Global Event State + Server Time + Warnings */}
      <Card>
        <CardHeader className="space-y-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex flex-wrap items-center gap-2">
              <Badge variant="secondary">VENTRIX Admin Control Tower</Badge>
              <Badge
                variant={phaseStatus.walletsFrozen ? "destructive" : "outline"}
              >
                Wallets: {phaseStatus.walletsFrozen ? "FROZEN" : "ACTIVE"}
              </Badge>
              <Badge variant="outline">Sync: {connectionStatus}</Badge>
            </div>
            <Button
              variant="outline"
              size="sm"
              disabled={loading}
              onClick={() => void triggerReconcile("manual")}
            >
              Refresh Snapshot
            </Button>
          </div>
          <CardTitle className="text-2xl font-bold">
            {getPhaseLabel(phaseStatus.phase)} ({phaseStatus.phase})
          </CardTitle>
          <CardDescription>
            Server Time: {phaseStatus.serverNow} | Teams:{" "}
            {teamCounts.totalTeams} (R1: {teamCounts.activeR1}, R2:{" "}
            {teamCounts.qualifiedR2}, R3: {teamCounts.qualifiedR3}, Elim R1:{" "}
            {teamCounts.eliminatedR1}, Elim R2: {teamCounts.eliminatedR2})
          </CardDescription>
        </CardHeader>

        {(error || notice || confirmAction || snapshot.warnings.length > 0) && (
          <>
            <Separator />
            <CardContent className="space-y-3 pt-4">
              {error && (
                <div
                  role="alert"
                  className="border-destructive/40 bg-destructive/10 text-destructive rounded-md border px-3 py-2 text-sm"
                >
                  {error}
                </div>
              )}
              {notice && (
                <div className="rounded-md border border-emerald-500/40 bg-emerald-500/10 px-3 py-2 text-sm text-emerald-700 dark:text-emerald-300">
                  {notice}
                </div>
              )}
              {confirmAction && (
                <div className="rounded-md border border-amber-500/50 bg-amber-500/10 p-3 text-sm">
                  <p className="font-medium">
                    {CONFIRM_MESSAGES[confirmAction]}
                  </p>
                  <div className="mt-2 flex gap-2">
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
                    >
                      Cancel
                    </Button>
                  </div>
                </div>
              )}
              {snapshot.warnings.length > 0 && (
                <div className="space-y-2">
                  <p className="text-xs font-semibold tracking-wide uppercase">
                    Operational Warnings ({snapshot.warnings.length})
                  </p>
                  <div className="grid gap-2 md:grid-cols-2">
                    {snapshot.warnings.map((w) => (
                      <div
                        key={w.code}
                        className="rounded-md border p-2.5 text-xs"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span className="font-semibold">{w.title}</span>
                          <Badge
                            variant={
                              w.severity === "critical"
                                ? "destructive"
                                : "secondary"
                            }
                          >
                            {w.code}
                          </Badge>
                        </div>
                        <p className="text-muted-foreground mt-1">
                          {w.message}
                        </p>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </CardContent>
          </>
        )}
      </Card>

      {/* Global Phase Control & Action Matrix */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg">Global Phase Control</CardTitle>
          <CardDescription>
            Next Phase:{" "}
            {phaseStatus.nextPhase
              ? `${getPhaseLabel(phaseStatus.nextPhase)} (${phaseStatus.nextPhase})`
              : "Terminal Phase"}
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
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
              >
                Start Round 1
              </Button>
            )}
            {phaseStatus.phase === "R1_ACTIVE" && (
              <Button
                disabled={loading || !isAvailable("LOCK_ROUND_1")}
                onClick={() => setConfirmAction("LOCK_ROUND_1")}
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
                className="flex items-center justify-between rounded border px-2.5 py-1.5 text-xs"
              >
                <span className="font-medium">{item.label}</span>
                <Badge
                  variant={
                    item.available
                      ? "default"
                      : item.alreadyCompleted
                        ? "secondary"
                        : "outline"
                  }
                >
                  {item.available
                    ? "READY"
                    : item.alreadyCompleted
                      ? "DONE"
                      : "BLOCKED"}
                </Badge>
              </div>
            ))}
          </div>
        </CardContent>
      </Card>

      {/* Primary Grid: Round 1, Round 2, Judging, Round 3 Init */}
      <div className="grid gap-6 md:grid-cols-2">
        {/* Round 1 Control Panel */}
        <Card>
          <CardHeader>
            <div className="flex items-center justify-between">
              <CardTitle className="text-lg">Round 1 — The Genesis</CardTitle>
              <Badge variant={roundOne.finalized ? "secondary" : "outline"}>
                {roundOne.finalized ? "Already Finalized" : "Pending"}
              </Badge>
            </div>
            <CardDescription>
              Turn {roundOne.currentTurn} / 8 | Deadline:{" "}
              {roundOne.turnEndsAt ?? "None"}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            <div className="grid grid-cols-2 gap-2 text-xs">
              <div>Entrants: {roundOne.entrants}</div>
              <div>Advance Limit: {roundOne.advanceLimit}</div>
              <div>Survivors: {roundOne.survivors}</div>
              <div>Bankrupt: {roundOne.bankrupt}</div>
              <div>Qualified R2: {roundOne.qualified}</div>
              <div>Eliminated by Rank: {roundOne.eliminatedByRank}</div>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <Input
                type="number"
                min={1}
                max={8}
                value={r1TurnInput}
                onChange={(e) => setR1TurnInput(e.target.value)}
                className="w-20"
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
              >
                Resolve Turn
              </Button>
              <Button
                size="sm"
                disabled={loading || !isAvailable("FINALIZE_ROUND_1")}
                onClick={() => setConfirmAction("FINALIZE_ROUND_1")}
              >
                {roundOne.finalized ? "Finalized" : "Finalize Round 1"}
              </Button>
            </div>
          </CardContent>
        </Card>

        {/* Round 2 Submission Panel */}
        <Card>
          <CardHeader>
            <div className="flex items-center justify-between">
              <CardTitle className="text-lg">
                Round 2 — Build &amp; Value
              </CardTitle>
              <Badge variant={roundTwo.finalized ? "secondary" : "outline"}>
                {roundTwo.finalized
                  ? "Finalized"
                  : roundTwo.deadlineExpired
                    ? "Window Closed"
                    : roundTwo.deadline
                      ? "Window Open"
                      : "No Deadline"}
              </Badge>
            </div>
            <CardDescription>
              Deadline: {roundTwo.deadline ?? "Not Set"}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            <div className="grid grid-cols-2 gap-2 text-xs">
              <div>Qualified Teams: {roundTwo.qualifiedTeams}</div>
              <div>Startups Created: {roundTwo.startupsCreated}</div>
              <div>READY: {roundTwo.readySubmissions}</div>
              <div>INCOMPLETE: {roundTwo.incompleteSubmissions}</div>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <Input
                value={r2DeadlineInput}
                onChange={(e) => setR2DeadlineInput(e.target.value)}
                aria-label="Round 2 deadline ISO"
                className="flex-1 text-xs"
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
              >
                Set Deadline
              </Button>
            </div>
          </CardContent>
        </Card>

        {/* Judging Control Panel */}
        <Card>
          <CardHeader>
            <div className="flex items-center justify-between">
              <CardTitle className="text-lg">Judging Progress</CardTitle>
              <Badge variant="outline">{judging.progressPct}% Complete</Badge>
            </div>
            <CardDescription>
              {judging.completedScorecards} / {judging.requiredScorecards}{" "}
              scorecards ({judging.missingScorecards} missing)
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            <div className="grid grid-cols-2 gap-2 text-xs">
              <div>Active Judges: {judging.activeJudges}</div>
              <div>Judgeable Startups: {judging.judgeableStartups}</div>
              <div>Qualified R3: {roundTwo.qualifiedR3}</div>
              <div>
                Status: {roundTwo.finalized ? "Already Finalized" : "Open"}
              </div>
            </div>
            <Button
              size="sm"
              disabled={loading || !isAvailable("FINALIZE_ROUND_2")}
              onClick={() => setConfirmAction("FINALIZE_ROUND_2")}
            >
              {roundTwo.finalized ? "Round 2 Finalized" : "Finalize Round 2"}
            </Button>
          </CardContent>
        </Card>

        {/* Round 3 Initialization Panel */}
        <Card>
          <CardHeader>
            <CardTitle className="text-lg">Round 3 Initialization</CardTitle>
            <CardDescription>
              Finalists (QUALIFIED_R3): {roundThree.qualifiedR3}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            <div className="grid grid-cols-2 gap-2 text-xs">
              <div>
                Wallets:{" "}
                {roundThree.walletsInitialized
                  ? `Initialized (${roundThree.walletTotalFundingEc} EC)`
                  : "Not Initialized"}
              </div>
              <div>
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
              >
                {roundThree.pitchSequenceInitialized
                  ? "Pitch Order Initialized"
                  : "Initialize Pitch Order"}
              </Button>
            </div>
          </CardContent>
        </Card>
      </div>

      {/* Secondary: Live Arena + Market Controls */}
      <div className="grid gap-6 md:grid-cols-2">
        <Card>
          <CardHeader>
            <div className="flex items-center justify-between">
              <CardTitle className="text-lg">Live Arena Controls</CardTitle>
              <Badge variant="outline">
                {getPitchStageLabel(roundThree.pitchStage)}
              </Badge>
            </div>
            <CardDescription>
              Slot {roundThree.pitchPosition} / {roundThree.qualifiedR3} |
              Active Startup: {roundThree.activeStartupName ?? "None"} | Time
              Remaining:{" "}
              {pitchRemainingSec !== null ? `${pitchRemainingSec}s` : "—"}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            <p className="text-xs">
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
              >
                Next Pitch
              </Button>
            </div>
          </CardContent>
        </Card>

        <Card>
          <CardHeader>
            <div className="flex items-center justify-between">
              <CardTitle className="text-lg">Market Controls</CardTitle>
              <Badge
                variant={
                  roundThree.market.marketFrozen ? "destructive" : "outline"
                }
              >
                {roundThree.market.marketFrozen ? "FROZEN" : "OPEN"}
              </Badge>
            </div>
            <CardDescription>
              Available EC: {roundThree.market.totalAvailableEc} | Reserved EC:{" "}
              {roundThree.market.totalReservedEc}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            <div className="grid grid-cols-3 gap-2 text-xs">
              <div>Pending: {roundThree.market.pendingOffers}</div>
              <div>Accepted: {roundThree.market.acceptedOffers}</div>
              <div>Expired: {roundThree.market.expiredOffers}</div>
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
          </CardContent>
        </Card>
      </div>

      {/* Final Scoring, Multipliers & Results Panel */}
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <CardTitle className="text-lg">
              Final Scoring &amp; Assessment Bands
            </CardTitle>
            <Badge variant={initialResultsFinalized ? "secondary" : "outline"}>
              {initialResultsFinalized
                ? "Results Finalized"
                : "Pending Finalization"}
            </Badge>
          </div>
          <CardDescription>
            Assign startup performance multipliers (2.0x / 1.5x / 1.0x / 0.75x)
            and finalize/publish results.
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-3 text-xs">
          {initialFinalistBands.length === 0 ? (
            <p className="text-muted-foreground">No QUALIFIED_R3 finalists.</p>
          ) : (
            <div className="space-y-2">
              {initialFinalistBands.map((f) => (
                <div
                  key={f.startupId}
                  className="flex flex-wrap items-center justify-between gap-2 rounded border px-3 py-2"
                >
                  <div>
                    <span className="font-semibold">{f.startupName}</span> (
                    {f.teamName}) — Band:{" "}
                    <span className="font-medium">
                      {f.assessmentBand ?? "UNASSIGNED"} ({f.multiplier}x)
                    </span>
                  </div>
                  <div className="flex flex-wrap gap-1">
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
        </CardContent>
      </Card>

      {/* Audit Timeline */}
      <Card>
        <CardHeader>
          <CardTitle className="text-lg">Audit Timeline</CardTitle>
          <CardDescription>
            Authoritative phase transitions, finalizations, and Round 3
            initializations
          </CardDescription>
        </CardHeader>
        <CardContent>
          {snapshot.auditTimeline.length === 0 ? (
            <p className="text-muted-foreground text-sm">
              No audit events recorded yet.
            </p>
          ) : (
            <div className="space-y-2">
              {snapshot.auditTimeline.map((evt) => (
                <div
                  key={evt.id}
                  className="flex flex-wrap items-center justify-between gap-2 rounded border px-3 py-2 text-xs"
                >
                  <div className="flex items-center gap-2">
                    <Badge variant="outline">{evt.eventType}</Badge>
                    <span className="font-medium">{evt.summary}</span>
                  </div>
                  <div className="text-muted-foreground">
                    {evt.actorLabel} · {evt.occurredAt}
                  </div>
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>
    </div>
  );
}
