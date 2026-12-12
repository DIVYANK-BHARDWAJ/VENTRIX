"use client";

import { useCallback, useEffect, useState } from "react";
import { useResilientReconcile } from "@/modules/realtime/client/use-resilient-reconcile";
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
import { RoundOneLeaderboard } from "@/modules/round-one/components/r1-leaderboard";
import { validateDecisionForScenario } from "@/modules/round-one/schemas/decision";
import {
  cosignR1DecisionAction,
  submitR1DecisionAction,
} from "@/modules/round-one/server/actions";
import type {
  CeoTurnIntel,
  RoundOneDebrief,
  RoundOneLeaderboardResponse,
  RoundOneTurnView,
  RoundOneVitals,
  SpecialistTurnIntel,
} from "@/modules/round-one/types";
import {
  computeRemainingMs,
  computeServerClockOffsetMs,
  computeSurvivalValuation,
  formatCountdown,
  getQualificationLabel,
} from "@/modules/round-one/utils/helpers";

export function GauntletWorkspace({
  vitals,
  turnView,
  debrief,
  results,
}: Readonly<{
  vitals: RoundOneVitals;
  turnView: RoundOneTurnView | null;
  debrief: RoundOneDebrief | null;
  results?: RoundOneLeaderboardResponse | null;
}>) {
  const router = useRouter();
  const [serverOffsetMs] = useState(() =>
    computeServerClockOffsetMs(vitals.serverNow, Date.now())
  );

  const [nowMs, setNowMs] = useState(() => Date.now());
  const [selectedOption, setSelectedOption] = useState("");
  const [termChoice, setTermChoice] = useState<"ACCEPT" | "REJECT" | "">("");
  const [bidEc, setBidEc] = useState("0");
  const [allocations, setAllocations] = useState<Record<string, number>>({
    infra: 0,
    compliance: 0,
    growth: 0,
    reserve: 0,
  });
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleReconcile = useCallback(async () => {
    router.refresh();
    return true;
  }, [router]);

  useResilientReconcile({
    fallbackIntervalMs: 15_000,
    onReconcile: handleReconcile,
  });

  useEffect(() => {
    const id = setInterval(() => setNowMs(Date.now()), 500);
    return () => clearInterval(id);
  }, []);

  const { remainingMs, expired } = computeRemainingMs(
    turnView?.turnEndsAt ?? vitals.turnEndsAt,
    serverOffsetMs,
    nowMs
  );

  async function handleCeoLock(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!turnView) return;
    setError(null);

    const ceoIntel = turnView.intel as CeoTurnIntel;
    let rawDecision: Record<string, unknown> = {};
    if (turnView.scenarioType === "PLAYBOOK") {
      rawDecision = { option_id: selectedOption };
    } else if (turnView.scenarioType === "TERM_SHEET") {
      rawDecision = { choice: termChoice };
    } else if (turnView.scenarioType === "SLIDER") {
      rawDecision = { allocations };
    } else if (turnView.scenarioType === "AUCTION") {
      rawDecision = { bid_ec: Number(bidEc) };
    }

    const validated = validateDecisionForScenario(
      turnView.scenarioType,
      rawDecision,
      {
        budget: ceoIntel.budget,
        categories: ceoIntel.categories,
        maxBid: ceoIntel.max_bid_ec,
      }
    );

    if (!validated.ok) {
      setError(validated.message);
      return;
    }

    setSubmitting(true);
    try {
      const res = await submitR1DecisionAction(
        turnView.turnNumber,
        validated.data as Record<string, unknown>
      );
      if (!res.ok) {
        setError(res.message);
        return;
      }
      router.refresh();
    } finally {
      setSubmitting(false);
    }
  }

  async function handleCosign() {
    if (!turnView) return;
    setError(null);
    setSubmitting(true);
    try {
      const res = await cosignR1DecisionAction(turnView.turnNumber);
      if (!res.ok) {
        setError(res.message);
        return;
      }
      router.refresh();
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div className="space-y-6">
      {/* Vitals HUD */}
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <Card>
          <CardHeader className="pb-2">
            <CardDescription>Runway</CardDescription>
            <CardTitle className="text-2xl">{vitals.runway} EC</CardTitle>
          </CardHeader>
        </Card>
        <Card>
          <CardHeader className="pb-2">
            <CardDescription>Active Users</CardDescription>
            <CardTitle className="text-2xl">{vitals.users}</CardTitle>
          </CardHeader>
        </Card>
        <Card>
          <CardHeader className="pb-2">
            <CardDescription>System Stability</CardDescription>
            <CardTitle className="text-2xl">{vitals.stability}%</CardTitle>
          </CardHeader>
        </Card>
        <Card>
          <CardHeader className="pb-2">
            <CardDescription>Founder Equity</CardDescription>
            <CardTitle className="text-2xl">{vitals.equity}%</CardTitle>
          </CardHeader>
        </Card>
      </div>

      {!turnView ? (
        <Card>
          <CardHeader>
            <CardTitle>The Genesis — Waiting for Active Turn</CardTitle>
            <CardDescription>
              Current Phase: {vitals.phase}. Waiting for Admin to launch the
              next Round 1 turn.
            </CardDescription>
          </CardHeader>
        </Card>
      ) : (
        <Card>
          <CardHeader className="space-y-2">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <Badge>Turn {turnView.turnNumber} / 8</Badge>
                <Badge variant="outline">{turnView.scenarioType}</Badge>
                <Badge variant="secondary">Role: {turnView.teamRole}</Badge>
              </div>
              <Badge variant={expired ? "destructive" : "default"}>
                Time Remaining: {formatCountdown(remainingMs)}
              </Badge>
            </div>
            <CardTitle className="text-2xl">{turnView.title}</CardTitle>
            <CardDescription>
              Lock Status:{" "}
              {turnView.submission.locked ? "CEO Locked" : "Pending CEO Lock"} |{" "}
              Co-Sign:{" "}
              {turnView.submission.cosigned ? "Co-Signed" : "Awaiting Teammate"}
            </CardDescription>
          </CardHeader>
          <Separator />
          <CardContent className="space-y-4 pt-6">
            {turnView.teamRole === "CEO" ? (
              <form onSubmit={handleCeoLock} className="space-y-4">
                <p className="text-sm font-medium">
                  {(turnView.intel as CeoTurnIntel).brief}
                </p>

                {turnView.scenarioType === "PLAYBOOK" ? (
                  <div className="grid gap-3 sm:grid-cols-2">
                    {(turnView.intel as CeoTurnIntel).options?.map((opt) => (
                      <Button
                        key={opt.id}
                        type="button"
                        variant={
                          selectedOption === opt.id ? "default" : "outline"
                        }
                        disabled={turnView.submission.locked || expired}
                        onClick={() => setSelectedOption(opt.id)}
                        className="flex h-auto flex-col items-start gap-1 p-3 text-left whitespace-normal"
                      >
                        <span className="font-semibold">{opt.label}</span>
                        <span className="text-xs opacity-80">
                          {opt.summary}
                        </span>
                      </Button>
                    ))}
                  </div>
                ) : null}

                {turnView.scenarioType === "TERM_SHEET" ? (
                  <div className="flex gap-3">
                    {(["ACCEPT", "REJECT"] as const).map((choice) => (
                      <Button
                        key={choice}
                        type="button"
                        variant={termChoice === choice ? "default" : "outline"}
                        disabled={turnView.submission.locked || expired}
                        onClick={() => setTermChoice(choice)}
                      >
                        {choice}
                      </Button>
                    ))}
                  </div>
                ) : null}

                {turnView.scenarioType === "SLIDER" ? (
                  <div className="grid gap-3 sm:grid-cols-2">
                    {(
                      (turnView.intel as CeoTurnIntel).categories ?? [
                        "infra",
                        "compliance",
                        "growth",
                        "reserve",
                      ]
                    ).map((cat) => (
                      <div key={cat} className="space-y-1">
                        <label
                          htmlFor={`alloc-${cat}`}
                          className="text-xs font-medium uppercase"
                        >
                          {cat} (EC)
                        </label>
                        <Input
                          id={`alloc-${cat}`}
                          type="number"
                          min={0}
                          disabled={turnView.submission.locked || expired}
                          value={allocations[cat] ?? 0}
                          onChange={(e) =>
                            setAllocations((prev) => ({
                              ...prev,
                              [cat]: Number(e.target.value || 0),
                            }))
                          }
                        />
                      </div>
                    ))}
                  </div>
                ) : null}

                {turnView.scenarioType === "AUCTION" ? (
                  <div className="max-w-xs space-y-1">
                    <label htmlFor="bid-ec" className="text-sm font-medium">
                      Secret Bid (EC)
                    </label>
                    <Input
                      id="bid-ec"
                      type="number"
                      min={0}
                      max={(turnView.intel as CeoTurnIntel).max_bid_ec ?? 500}
                      disabled={turnView.submission.locked || expired}
                      value={bidEc}
                      onChange={(e) => setBidEc(e.target.value)}
                    />
                  </div>
                ) : null}

                <Button
                  type="submit"
                  disabled={submitting || turnView.submission.locked || expired}
                >
                  {turnView.submission.locked
                    ? "Decision Locked"
                    : submitting
                      ? "Locking..."
                      : "Lock Decision"}
                </Button>
              </form>
            ) : (
              <div className="space-y-4">
                <div className="bg-muted/40 rounded-lg border p-4">
                  <p className="text-muted-foreground text-xs font-semibold uppercase">
                    {turnView.teamRole} Classified Intelligence
                  </p>
                  <p className="mt-2 text-sm">
                    {(turnView.intel as SpecialistTurnIntel).clue}
                  </p>
                </div>
                <Button
                  type="button"
                  disabled={
                    submitting ||
                    !turnView.submission.locked ||
                    turnView.submission.cosigned ||
                    expired
                  }
                  onClick={handleCosign}
                >
                  {turnView.submission.cosigned
                    ? "Co-Signed"
                    : !turnView.submission.locked
                      ? "Awaiting CEO Lock"
                      : "Co-Sign Decision"}
                </Button>
              </div>
            )}

            {error ? (
              <p role="alert" className="text-destructive text-sm font-medium">
                {error}
              </p>
            ) : null}
          </CardContent>
        </Card>
      )}

      {debrief ? (
        <Card>
          <CardHeader>
            <Badge variant="secondary" className="w-fit">
              Turn {debrief.turnNumber} Debrief
            </Badge>
            <CardTitle>{debrief.title}</CardTitle>
            <CardDescription>{debrief.debriefSummary}</CardDescription>
          </CardHeader>
          <CardContent className="grid gap-3 sm:grid-cols-4">
            <div className="rounded border p-3 text-sm">
              Runway Δ: <strong>{debrief.outcomeDeltas.runway} EC</strong>
            </div>
            <div className="rounded border p-3 text-sm">
              Users Δ: <strong>{debrief.outcomeDeltas.users}</strong>
            </div>
            <div className="rounded border p-3 text-sm">
              Stability Δ: <strong>{debrief.outcomeDeltas.stability}%</strong>
            </div>
            <div className="rounded border p-3 text-sm">
              Equity Δ: <strong>{debrief.outcomeDeltas.equity}%</strong>
            </div>
          </CardContent>
        </Card>
      ) : null}

      {results?.finalized ? (
        <div className="space-y-6">
          <Card>
            <CardHeader>
              <Badge
                variant={
                  vitals.teamStatus === "QUALIFIED_R2" ? "default" : "outline"
                }
                className="w-fit"
              >
                {getQualificationLabel(vitals.teamStatus)}
              </Badge>
              <CardTitle>Round 1 Final Outcome</CardTitle>
              <CardDescription>
                Implied Survival Valuation (VR1):{" "}
                <strong>
                  {computeSurvivalValuation(
                    vitals.runway,
                    vitals.users,
                    vitals.stability,
                    vitals.equity
                  ).toFixed(2)}
                </strong>
              </CardDescription>
            </CardHeader>
          </Card>
          <RoundOneLeaderboard results={results} />
        </div>
      ) : null}
    </div>
  );
}
