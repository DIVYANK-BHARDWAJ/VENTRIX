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
import type { AdminJudgingMatrix } from "@/modules/judging/types";

export function EventControlCard({
  initialSnapshot,
  initialR1Results,
  initialR2Readiness,
  initialJudgingMatrix,
}: Readonly<{
  initialSnapshot: EventSnapshot;
  initialR1Results?: RoundOneLeaderboardResponse | null;
  initialR2Readiness?: RoundTwoReadinessSummary | null;
  initialJudgingMatrix?: AdminJudgingMatrix | null;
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
          <div className="space-y-2 rounded-lg border p-3">
            <span className="text-sm font-medium">
              Round 2 Judging Matrix (Dynamic)
            </span>
            <p className="text-muted-foreground text-xs">
              Active Judges: {initialJudgingMatrix.activeJudges} | Judgeable
              Startups: {initialJudgingMatrix.judgeableStartups} | Completed
              Scorecards: {initialJudgingMatrix.completedScorecards} /{" "}
              {initialJudgingMatrix.expectedScorecards} | Missing Scorecards:{" "}
              {initialJudgingMatrix.missingScorecards}
            </p>
            <p className="text-xs font-medium text-amber-600 dark:text-amber-400">
              Finalization gated on unresolved organizer rules (OQ-005, OQ-022,
              OQ-023).
            </p>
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
