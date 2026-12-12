"use client";

import { useState } from "react";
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
import { Separator } from "@/components/ui/separator";
import { advanceNextPhaseAction } from "@/modules/event-state/server/actions";
import type { EventSnapshot } from "@/modules/event-state/types";
import {
  getNextEventPhase,
  getPhaseLabel,
} from "@/modules/event-state/utils/transitions";
import {
  adminFinalizeRoundOneAction,
  adminResolveR1TurnAction,
  adminSetR1TurnAction,
} from "@/modules/round-one/server/actions";
import type { RoundOneLeaderboardResponse } from "@/modules/round-one/types";
import { adminSetR2DeadlineAction } from "@/modules/round-two/server/actions";
import type { RoundTwoReadinessSummary } from "@/modules/round-two/types";
import { adminFinalizeRoundTwoAction } from "@/modules/judging/server/actions";
import type { AdminJudgingMatrix } from "@/modules/judging/types";
import { broadcastArenaHint } from "@/modules/realtime/client/arena-channel";
import {
  adminControlArenaPitchAction,
  adminInitializePitchSequenceAction,
} from "@/modules/round-three/server/actions";
import type { ArenaPitchState } from "@/modules/round-three/types";
import { getPitchStageLabel } from "@/modules/round-three/utils/helpers";
import {
  adminFreezeMarketAction,
  adminInitializeWalletsAction,
} from "@/modules/trading/server/actions";
import type { AdminMarketSummary } from "@/modules/trading/types";

export function EventControlCard({
  initialSnapshot,
  initialR1Results,
  initialR2Readiness,
  initialJudgingMatrix,
  initialMarketSummary,
  initialArenaState,
}: Readonly<{
  initialSnapshot: EventSnapshot;
  initialR1Results?: RoundOneLeaderboardResponse | null;
  initialR2Readiness?: RoundTwoReadinessSummary | null;
  initialJudgingMatrix?: AdminJudgingMatrix | null;
  initialMarketSummary?: AdminMarketSummary | null;
  initialArenaState?: ArenaPitchState | null;
}>) {
  const router = useRouter();
  const [snapshot, setSnapshot] = useState<EventSnapshot>(initialSnapshot);
  const [loading, setLoading] = useState(false);
  const [r1TurnInput, setR1TurnInput] = useState(() =>
    String(Math.max(1, initialSnapshot.r1CurrentTurn))
  );
  const [error, setError] = useState<string | null>(null);

  const nextPhase = getNextEventPhase(snapshot.phase);

  async function handleAdvance() {
    setError(null);
    setLoading(true);
    try {
      const res = await advanceNextPhaseAction();
      if (!res.ok) {
        setError(res.message);
        return;
      }
      setSnapshot(res.snapshot);
      router.refresh();
    } finally {
      setLoading(false);
    }
  }

  return (
    <Card className="w-full max-w-2xl">
      <CardHeader className="space-y-2">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <Badge variant="secondary">Global Event State</Badge>
          <Badge variant={snapshot.walletsFrozen ? "destructive" : "outline"}>
            Wallets: {snapshot.walletsFrozen ? "FROZEN" : "ACTIVE"}
          </Badge>
        </div>
        <CardTitle className="text-2xl font-bold">
          {getPhaseLabel(snapshot.phase)} ({snapshot.phase})
        </CardTitle>
        <CardDescription>
          Authoritative server time: {snapshot.serverNow}
        </CardDescription>
      </CardHeader>
      <Separator />
      <CardContent className="space-y-6 pt-6">
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="rounded-lg border p-3">
            <p className="text-muted-foreground text-xs uppercase">
              Round 1 Turn
            </p>
            <p className="mt-1 font-semibold">{snapshot.r1CurrentTurn} / 8</p>
          </div>
          <div className="rounded-lg border p-3">
            <p className="text-muted-foreground text-xs uppercase">
              Round 1 Deadline
            </p>
            <p className="mt-1 text-sm font-medium">
              {snapshot.turnEndsAt ?? "None"}
            </p>
          </div>
          <div className="rounded-lg border p-3">
            <p className="text-muted-foreground text-xs uppercase">
              Pitch Stage
            </p>
            <p className="mt-1 font-semibold">{snapshot.pitchStage}</p>
          </div>
          <div className="rounded-lg border p-3">
            <p className="text-muted-foreground text-xs uppercase">
              Pitch Deadline
            </p>
            <p className="mt-1 text-sm font-medium">
              {snapshot.pitchEndsAt ?? "None"}
            </p>
          </div>
        </div>

        {snapshot.phase === "R1_ACTIVE" ? (
          <div className="flex flex-wrap items-center gap-2 rounded-lg border p-3">
            <span className="text-sm font-medium">Round 1 Turn Control:</span>
            <input
              aria-label="Round 1 Turn Number"
              type="number"
              min={1}
              max={8}
              value={r1TurnInput}
              onChange={(e) => setR1TurnInput(e.target.value)}
              className="w-16 rounded border px-2 py-1 text-sm"
            />
            <Button
              type="button"
              size="sm"
              variant="outline"
              disabled={loading}
              onClick={async () => {
                setError(null);
                setLoading(true);
                try {
                  const res = await adminSetR1TurnAction(
                    Number(r1TurnInput),
                    90
                  );
                  if (!res.ok) setError(res.message);
                  else router.refresh();
                } finally {
                  setLoading(false);
                }
              }}
            >
              Launch Turn (90s)
            </Button>
            <Button
              type="button"
              size="sm"
              variant="secondary"
              disabled={loading || snapshot.r1CurrentTurn < 1}
              onClick={async () => {
                setError(null);
                setLoading(true);
                try {
                  const res = await adminResolveR1TurnAction(
                    snapshot.r1CurrentTurn
                  );
                  if (!res.ok) setError(res.message);
                  else router.refresh();
                } finally {
                  setLoading(false);
                }
              }}
            >
              Resolve Turn
            </Button>
          </div>
        ) : null}

        {snapshot.phase === "R1_ACTIVE" ||
        snapshot.phase === "R1_ELIMINATION_LOCKED" ? (
          <div className="space-y-3 rounded-lg border p-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="text-sm font-medium">
                Round 1 Finalization:{" "}
                {initialR1Results?.finalized ? "FINALIZED" : "PENDING"}
              </span>
              {!initialR1Results?.finalized ? (
                <Button
                  type="button"
                  size="sm"
                  disabled={loading || snapshot.r1CurrentTurn < 8}
                  onClick={async () => {
                    setError(null);
                    setLoading(true);
                    try {
                      const res = await adminFinalizeRoundOneAction();
                      if (!res.ok) setError(res.message);
                      else router.refresh();
                    } finally {
                      setLoading(false);
                    }
                  }}
                >
                  Finalize Round 1
                </Button>
              ) : null}
            </div>
            {initialR1Results?.summary ? (
              <p className="text-muted-foreground text-xs">
                Entrants: {initialR1Results.summary.entrants} | Survivors:{" "}
                {initialR1Results.summary.survivors} | Bankrupt:{" "}
                {initialR1Results.summary.bankrupt} | Advance Limit:{" "}
                {initialR1Results.summary.advanceLimit} | Qualified:{" "}
                {initialR1Results.summary.qualified} | Eliminated by Rank:{" "}
                {initialR1Results.summary.eliminatedByRank}
              </p>
            ) : null}
          </div>
        ) : null}

        {snapshot.phase === "R2_BUILD" ? (
          <div className="space-y-3 rounded-lg border p-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="text-sm font-medium">
                Round 2 Readiness (The Build &amp; Value)
              </span>
              <Button
                type="button"
                size="sm"
                variant="secondary"
                disabled={loading}
                onClick={async () => {
                  setError(null);
                  setLoading(true);
                  try {
                    const endsAt = new Date(
                      Date.now() + 60 * 60 * 1000
                    ).toISOString();
                    const res = await adminSetR2DeadlineAction(endsAt);
                    if (!res.ok) setError(res.message);
                    else router.refresh();
                  } finally {
                    setLoading(false);
                  }
                }}
              >
                Set 60m Submission Window
              </Button>
            </div>
            <p className="text-muted-foreground text-xs">
              Deadline: {snapshot.r2SubmissionEndsAt ?? "Not set"}
            </p>
            {initialR2Readiness ? (
              <>
                <p className="text-muted-foreground text-xs">
                  Qualified Teams: {initialR2Readiness.qualifiedTeams} |
                  Startups Created: {initialR2Readiness.startupsCreated} |
                  Ready: {initialR2Readiness.readySubmissions} |
                  Incomplete/Missing: {initialR2Readiness.incompleteSubmissions}
                </p>
                {initialR2Readiness.readySubmissions === 0 ? (
                  <p className="text-xs font-medium text-amber-600 dark:text-amber-400">
                    Warning: 0 READY startup submissions currently available for
                    judging.
                  </p>
                ) : null}
              </>
            ) : null}
          </div>
        ) : null}

        {snapshot.phase === "R2_JUDGING" && initialJudgingMatrix ? (
          <div className="space-y-3 rounded-lg border p-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="text-sm font-medium">
                Round 2 Finalization:{" "}
                {initialJudgingMatrix.isFinalized ? "FINALIZED" : "PENDING"}
              </span>
              {!initialJudgingMatrix.isFinalized ? (
                <Button
                  type="button"
                  size="sm"
                  disabled={
                    loading ||
                    initialJudgingMatrix.activeJudges < 1 ||
                    initialJudgingMatrix.missingScorecards > 0
                  }
                  onClick={async () => {
                    setError(null);
                    setLoading(true);
                    try {
                      const res = await adminFinalizeRoundTwoAction();
                      if (!res.ok) setError(res.message);
                      else router.refresh();
                    } finally {
                      setLoading(false);
                    }
                  }}
                >
                  Finalize Round 2
                </Button>
              ) : null}
            </div>
            <p className="text-muted-foreground text-xs">
              Active Judges: {initialJudgingMatrix.activeJudges} | READY Teams:{" "}
              {initialJudgingMatrix.judgeableStartups} | Required Scorecards:{" "}
              {initialJudgingMatrix.expectedScorecards} | Completed:{" "}
              {initialJudgingMatrix.completedScorecards} | Missing:{" "}
              {initialJudgingMatrix.missingScorecards} | Advance Limit:{" "}
              {initialJudgingMatrix.advanceLimit}
              {initialJudgingMatrix.qualifiedCount !== null
                ? ` | Qualified: ${initialJudgingMatrix.qualifiedCount}`
                : ""}
            </p>
            {initialJudgingMatrix.judgeableStartups === 0 ? (
              <p className="text-xs font-medium text-amber-600 dark:text-amber-400">
                Warning: 0 READY judgeable startups. Finalizing will advance 0
                teams to Round 3.
              </p>
            ) : null}
          </div>
        ) : null}

        {snapshot.phase === "R3_ARENA_LIVE" ||
        snapshot.phase === "R3_MARKET_FROZEN" ? (
          <div className="space-y-3 rounded-lg border p-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="text-sm font-medium">
                Round 3 Market Foundation:{" "}
                {initialMarketSummary?.walletsFrozen ? "FROZEN" : "ACTIVE"}
              </span>
              <div className="flex flex-wrap gap-2">
                {!initialMarketSummary?.walletsInitialized ? (
                  <Button
                    type="button"
                    size="sm"
                    variant="secondary"
                    disabled={loading}
                    onClick={async () => {
                      setError(null);
                      setLoading(true);
                      try {
                        const res = await adminInitializeWalletsAction();
                        if (!res.ok) setError(res.message);
                        else router.refresh();
                      } finally {
                        setLoading(false);
                      }
                    }}
                  >
                    Initialize Wallets
                  </Button>
                ) : null}
                {!initialMarketSummary?.walletsFrozen ? (
                  <Button
                    type="button"
                    size="sm"
                    variant="destructive"
                    disabled={loading}
                    onClick={async () => {
                      setError(null);
                      setLoading(true);
                      try {
                        const res = await adminFreezeMarketAction();
                        if (!res.ok) setError(res.message);
                        else {
                          await broadcastArenaHint("market_changed");
                          router.refresh();
                        }
                      } finally {
                        setLoading(false);
                      }
                    }}
                  >
                    Freeze &amp; Reconcile
                  </Button>
                ) : null}
              </div>
            </div>
            {initialArenaState && snapshot.phase === "R3_ARENA_LIVE" ? (
              <div className="space-y-2 rounded-md border p-2.5">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-xs font-medium">
                    Pitch:{" "}
                    {initialArenaState.currentStartup
                      ? `${initialArenaState.currentStartup.name} (${getPitchStageLabel(initialArenaState.pitchStage)})`
                      : "Standby / Idle"}{" "}
                    | Slot {initialArenaState.pitchSequencePosition} /{" "}
                    {initialArenaState.totalFinalists}
                  </span>
                  <div className="flex flex-wrap gap-2">
                    <Button
                      type="button"
                      size="sm"
                      variant="outline"
                      disabled={loading}
                      onClick={async () => {
                        setError(null);
                        setLoading(true);
                        try {
                          const res =
                            await adminInitializePitchSequenceAction();
                          if (!res.ok) setError(res.message);
                          else {
                            await broadcastArenaHint("pitch_changed");
                            router.refresh();
                          }
                        } finally {
                          setLoading(false);
                        }
                      }}
                    >
                      Init Pitch Order
                    </Button>
                    <Button
                      type="button"
                      size="sm"
                      variant="outline"
                      disabled={
                        loading || initialArenaState.pitchStage !== "IDLE"
                      }
                      onClick={async () => {
                        setError(null);
                        setLoading(true);
                        try {
                          const res =
                            await adminControlArenaPitchAction("START_PITCH");
                          if (!res.ok) setError(res.message);
                          else {
                            await broadcastArenaHint("pitch_changed");
                            router.refresh();
                          }
                        } finally {
                          setLoading(false);
                        }
                      }}
                    >
                      Start Pitch
                    </Button>
                    <Button
                      type="button"
                      size="sm"
                      variant="outline"
                      disabled={
                        loading || initialArenaState.pitchStage === "IDLE"
                      }
                      onClick={async () => {
                        setError(null);
                        setLoading(true);
                        try {
                          const res =
                            await adminControlArenaPitchAction("ADVANCE_STAGE");
                          if (!res.ok) setError(res.message);
                          else {
                            await broadcastArenaHint("pitch_changed");
                            router.refresh();
                          }
                        } finally {
                          setLoading(false);
                        }
                      }}
                    >
                      Advance Stage
                    </Button>
                    <Button
                      type="button"
                      size="sm"
                      variant="secondary"
                      disabled={loading}
                      onClick={async () => {
                        setError(null);
                        setLoading(true);
                        try {
                          const res =
                            await adminControlArenaPitchAction("NEXT_PITCH");
                          if (!res.ok) setError(res.message);
                          else {
                            await broadcastArenaHint("pitch_changed");
                            router.refresh();
                          }
                        } finally {
                          setLoading(false);
                        }
                      }}
                    >
                      Next Startup
                    </Button>
                  </div>
                </div>
                {initialArenaState.currentStartup ? (
                  <p className="text-muted-foreground text-xs">
                    Current Startup Remaining Equity:{" "}
                    {initialArenaState.currentStartup.remainingEquityPct.toFixed(
                      2
                    )}
                    % | Ends at: {initialArenaState.pitchEndsAt ?? "N/A"}
                  </p>
                ) : null}
              </div>
            ) : null}
            {initialMarketSummary ? (
              <p className="text-muted-foreground text-xs">
                Wallets Initialized:{" "}
                {initialMarketSummary.walletsInitialized ? "YES" : "NO"} |
                Finalists: {initialMarketSummary.finalistCount} | Available EC:{" "}
                {initialMarketSummary.totalAvailableEc.toFixed(2)} | Reserved
                EC: {initialMarketSummary.totalReservedEc.toFixed(2)} | Pending
                Offers: {initialMarketSummary.pendingOfferCount} | Accepted
                Offers: {initialMarketSummary.acceptedOfferCount}
              </p>
            ) : null}
          </div>
        ) : null}

        {error ? (
          <p role="alert" className="text-destructive text-sm font-medium">
            {error}
          </p>
        ) : null}

        <div className="flex items-center justify-between gap-4">
          <span className="text-muted-foreground text-sm">
            Next Legal Phase:{" "}
            <strong className="text-foreground">
              {nextPhase
                ? `${getPhaseLabel(nextPhase)} (${nextPhase})`
                : "None (Final)"}
            </strong>
          </span>
          <Button
            type="button"
            disabled={!nextPhase || loading}
            onClick={handleAdvance}
          >
            {loading
              ? "Transitioning..."
              : nextPhase
                ? `Next Phase (${nextPhase})`
                : "Results Published"}
          </Button>
        </div>
      </CardContent>
    </Card>
  );
}
