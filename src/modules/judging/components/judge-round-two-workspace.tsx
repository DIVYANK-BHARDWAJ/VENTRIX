"use client";

import { useMemo, useState } from "react";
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
import { roundTwoRubricSchema } from "@/modules/judging/schemas/rubric";
import { submitRoundTwoScoreAction } from "@/modules/judging/server/actions";
import type {
  JudgeRoundTwoWorkspace,
  JudgeWorkspaceStartup,
} from "@/modules/judging/types";
import { computeRubricPreviewTotal } from "@/modules/judging/utils/helpers";

export function JudgeRoundTwoWorkspace({
  initialWorkspace,
}: Readonly<{
  initialWorkspace: JudgeRoundTwoWorkspace;
}>) {
  const router = useRouter();
  const [startups, setStartups] = useState<readonly JudgeWorkspaceStartup[]>(
    initialWorkspace.startups
  );
  const [selectedTeamId, setSelectedTeamId] = useState<string>(
    initialWorkspace.startups[0]?.teamId ?? ""
  );

  const selectedStartup =
    startups.find((s) => s.teamId === selectedTeamId) ?? startups[0] ?? null;

  const [prototype, setPrototype] = useState(
    selectedStartup?.myScore ? String(selectedStartup.myScore.prototype) : "0"
  );
  const [execution, setExecution] = useState(
    selectedStartup?.myScore ? String(selectedStartup.myScore.execution) : "0"
  );
  const [business, setBusiness] = useState(
    selectedStartup?.myScore ? String(selectedStartup.myScore.business) : "0"
  );
  const [finance, setFinance] = useState(
    selectedStartup?.myScore ? String(selectedStartup.myScore.finance) : "0"
  );
  const [pitch, setPitch] = useState(
    selectedStartup?.myScore ? String(selectedStartup.myScore.pitch) : "0"
  );

  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  function selectStartup(startup: JudgeWorkspaceStartup) {
    setSelectedTeamId(startup.teamId);
    setError(null);
    setSuccessMsg(null);
    setPrototype(startup.myScore ? String(startup.myScore.prototype) : "0");
    setExecution(startup.myScore ? String(startup.myScore.execution) : "0");
    setBusiness(startup.myScore ? String(startup.myScore.business) : "0");
    setFinance(startup.myScore ? String(startup.myScore.finance) : "0");
    setPitch(startup.myScore ? String(startup.myScore.pitch) : "0");
  }

  const previewTotal = useMemo(() => {
    return computeRubricPreviewTotal({
      prototype: Number(prototype),
      execution: Number(execution),
      business: Number(business),
      finance: Number(finance),
      pitch: Number(pitch),
    });
  }, [prototype, execution, business, finance, pitch]);

  const scoredCount = startups.filter((s) => s.myScore !== null).length;

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!selectedStartup) return;

    setError(null);
    setSuccessMsg(null);

    const parsed = roundTwoRubricSchema.safeParse({
      teamId: selectedStartup.teamId,
      prototype,
      execution,
      business,
      finance,
      pitch,
    });

    if (!parsed.success) {
      setError(
        parsed.error.issues[0]?.message ??
          "Please enter valid scores for all 5 rubric categories."
      );
      return;
    }

    setSaving(true);
    try {
      const res = await submitRoundTwoScoreAction(parsed.data);
      if (!res.ok) {
        setError(res.message);
        return;
      }

      setStartups((prev) =>
        prev.map((item) =>
          item.teamId === selectedStartup.teamId
            ? {
                ...item,
                myScore: {
                  prototype: res.data.prototype,
                  execution: res.data.execution,
                  business: res.data.business,
                  finance: res.data.finance,
                  pitch: res.data.pitch,
                  totalScore: res.data.totalScore,
                  updatedAt: res.data.updatedAt,
                },
              }
            : item
        )
      );
      setSuccessMsg(
        `Saved scorecard for "${selectedStartup.name}" (${res.data.totalScore.toFixed(2)} / 30.00).`
      );
      router.refresh();
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="space-y-6">
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Badge variant="secondary">Judge Portal — Round 2</Badge>
            <div className="flex items-center gap-2">
              <Badge variant="outline">Phase: {initialWorkspace.phase}</Badge>
              <Badge>
                Scored: {scoredCount} / {startups.length}
              </Badge>
            </div>
          </div>
          <CardTitle className="text-2xl font-bold">
            Round 2 Evaluation — The Build &amp; Value
          </CardTitle>
          <CardDescription>
            Independent 30-point rubric. You only see your own scorecards; other
            judges&apos; unpublished scores are isolated.
          </CardDescription>
        </CardHeader>
      </Card>

      {!initialWorkspace.isScoringActive ? (
        <Card>
          <CardContent className="pt-6">
            <p role="status" className="text-muted-foreground text-sm">
              {initialWorkspace.isFinalized
                ? "Round 2 Finalized — Scorecards Locked. You may review your historical scorecards read-only below."
                : `Round 2 judging is currently closed (Phase: ${initialWorkspace.phase}). Score submission is active only during R2_JUDGING.`}
            </p>
          </CardContent>
        </Card>
      ) : null}

      {startups.length === 0 ? (
        <Card>
          <CardContent className="pt-6">
            <p role="status" className="text-muted-foreground text-sm">
              Zero READY judgeable startups are currently available.
            </p>
          </CardContent>
        </Card>
      ) : (
        <div className="grid gap-6 lg:grid-cols-3">
          <Card>
            <CardHeader>
              <CardTitle className="text-base">
                Judgeable Startups ({startups.length})
              </CardTitle>
              <CardDescription>
                Only READY submissions appear here.
              </CardDescription>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-2 pt-4">
              {startups.map((startup) => {
                const isSelected = startup.teamId === selectedStartup?.teamId;
                return (
                  <button
                    key={startup.teamId}
                    type="button"
                    onClick={() => selectStartup(startup)}
                    className={`w-full rounded-md border p-3 text-left transition-colors ${
                      isSelected
                        ? "border-primary bg-accent"
                        : "hover:bg-accent/50"
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-medium">{startup.name}</span>
                      <Badge
                        variant={startup.myScore ? "default" : "outline"}
                        className="text-xs"
                      >
                        {startup.myScore
                          ? `${startup.myScore.totalScore.toFixed(1)} / 30`
                          : "Unscored"}
                      </Badge>
                    </div>
                    <p className="text-muted-foreground mt-1 text-xs">
                      {startup.teamName} &middot; {startup.domain}
                    </p>
                  </button>
                );
              })}
            </CardContent>
          </Card>

          {selectedStartup ? (
            <Card className="lg:col-span-2">
              <CardHeader>
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <CardTitle className="text-xl">
                      {selectedStartup.name}
                    </CardTitle>
                    <CardDescription>
                      {selectedStartup.teamName} ({selectedStartup.domain})
                      {selectedStartup.tagline
                        ? ` — ${selectedStartup.tagline}`
                        : ""}
                    </CardDescription>
                  </div>
                  <Badge variant="outline">
                    Post-Money: {selectedStartup.postMoneyVal.toFixed(2)} EC
                  </Badge>
                </div>
              </CardHeader>
              <Separator />
              <CardContent className="space-y-6 pt-6">
                <div className="space-y-2 text-sm">
                  <p className="text-muted-foreground">
                    {selectedStartup.description}
                  </p>
                  <div className="grid gap-2 pt-2 sm:grid-cols-2">
                    <div className="rounded-md border p-2.5 text-xs">
                      <span className="text-muted-foreground block">
                        Valuation Terms
                      </span>
                      <span className="font-medium">
                        Pre: {selectedStartup.preMoneyVal.toFixed(2)} EC | Max
                        Pool: {selectedStartup.maxEquityPct}% | Target:{" "}
                        {selectedStartup.targetInvestment.toFixed(2)} EC | Min
                        Ticket: {selectedStartup.minInvestmentEc.toFixed(2)} EC
                      </span>
                    </div>
                    <div className="flex flex-wrap items-center gap-3 rounded-md border p-2.5 text-xs">
                      {selectedStartup.demoUrl ? (
                        <a
                          href={selectedStartup.demoUrl}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="text-primary font-medium underline"
                        >
                          Open MVP / Demo
                        </a>
                      ) : null}
                      {selectedStartup.deckUrl ? (
                        <a
                          href={selectedStartup.deckUrl}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="text-primary font-medium underline"
                        >
                          Open Pitch Deck
                        </a>
                      ) : null}
                    </div>
                  </div>
                </div>

                <Separator />

                <form onSubmit={handleSubmit} className="space-y-4">
                  <div className="grid gap-4 sm:grid-cols-2">
                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-prototype"
                        className="text-sm font-medium"
                      >
                        Prototype (0–10)
                      </label>
                      <Input
                        id="rubric-prototype"
                        type="number"
                        step="0.25"
                        min="0"
                        max="10"
                        value={prototype}
                        onChange={(e) => setPrototype(e.target.value)}
                        disabled={!initialWorkspace.isScoringActive || saving}
                        required
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-execution"
                        className="text-sm font-medium"
                      >
                        Execution (0–5)
                      </label>
                      <Input
                        id="rubric-execution"
                        type="number"
                        step="0.25"
                        min="0"
                        max="5"
                        value={execution}
                        onChange={(e) => setExecution(e.target.value)}
                        disabled={!initialWorkspace.isScoringActive || saving}
                        required
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-business"
                        className="text-sm font-medium"
                      >
                        Business (0–5)
                      </label>
                      <Input
                        id="rubric-business"
                        type="number"
                        step="0.25"
                        min="0"
                        max="5"
                        value={business}
                        onChange={(e) => setBusiness(e.target.value)}
                        disabled={!initialWorkspace.isScoringActive || saving}
                        required
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-finance"
                        className="text-sm font-medium"
                      >
                        Finance (0–5)
                      </label>
                      <Input
                        id="rubric-finance"
                        type="number"
                        step="0.25"
                        min="0"
                        max="5"
                        value={finance}
                        onChange={(e) => setFinance(e.target.value)}
                        disabled={!initialWorkspace.isScoringActive || saving}
                        required
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-pitch"
                        className="text-sm font-medium"
                      >
                        Pitch (0–5)
                      </label>
                      <Input
                        id="rubric-pitch"
                        type="number"
                        step="0.25"
                        min="0"
                        max="5"
                        value={pitch}
                        onChange={(e) => setPitch(e.target.value)}
                        disabled={!initialWorkspace.isScoringActive || saving}
                        required
                      />
                    </div>

                    <div className="flex flex-col justify-end rounded-md border p-3">
                      <span className="text-muted-foreground text-xs">
                        Total Preview (Max 30)
                      </span>
                      <span className="text-lg font-bold">
                        {previewTotal !== null
                          ? `${previewTotal.toFixed(2)} / 30.00`
                          : "Invalid"}
                      </span>
                    </div>
                  </div>

                  {error ? (
                    <p
                      role="alert"
                      className="text-destructive text-sm font-medium"
                    >
                      {error}
                    </p>
                  ) : null}

                  {successMsg ? (
                    <p
                      role="status"
                      className="text-sm font-medium text-emerald-600 dark:text-emerald-400"
                    >
                      {successMsg}
                    </p>
                  ) : null}

                  <Button
                    type="submit"
                    disabled={!initialWorkspace.isScoringActive || saving}
                  >
                    {saving
                      ? "Saving Scorecard..."
                      : selectedStartup.myScore
                        ? "Update Scorecard"
                        : "Save Scorecard"}
                  </Button>
                </form>
              </CardContent>
            </Card>
          ) : null}
        </div>
      )}
    </div>
  );
}
