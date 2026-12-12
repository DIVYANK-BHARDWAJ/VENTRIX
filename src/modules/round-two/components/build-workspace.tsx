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
import { roundTwoStartupInputSchema } from "@/modules/round-two/schemas/startup";
import { saveRoundTwoStartupAction } from "@/modules/round-two/server/actions";
import type { RoundTwoResultsResponse } from "@/modules/judging/types";
import type {
  RoundTwoStartupSubmission,
  RoundTwoSubmissionState,
} from "@/modules/round-two/types";
import { computePreviewValuation } from "@/modules/round-two/utils/helpers";

export function BuildWorkspace({
  initialState,
  initialResults,
}: Readonly<{
  initialState: RoundTwoSubmissionState;
  initialResults?: RoundTwoResultsResponse | null;
}>) {
  const router = useRouter();
  const [savedStartup, setSavedStartup] =
    useState<RoundTwoStartupSubmission | null>(initialState.startup);

  const [name, setName] = useState(initialState.startup?.name ?? "");
  const [tagline, setTagline] = useState(initialState.startup?.tagline ?? "");
  const [description, setDescription] = useState(
    initialState.startup?.description ?? ""
  );
  const [demoUrl, setDemoUrl] = useState(initialState.startup?.demoUrl ?? "");
  const [deckUrl, setDeckUrl] = useState(initialState.startup?.deckUrl ?? "");
  const [preMoneyVal, setPreMoneyVal] = useState(
    initialState.startup ? String(initialState.startup.preMoneyVal) : "10000"
  );
  const [maxEquityPct, setMaxEquityPct] = useState(
    initialState.startup ? String(initialState.startup.maxEquityPct) : "20"
  );
  const [minInvestmentEc, setMinInvestmentEc] = useState(
    initialState.startup ? String(initialState.startup.minInvestmentEc) : "100"
  );

  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const preview = useMemo(() => {
    const pre = Number(preMoneyVal);
    const eq = Number(maxEquityPct);
    return computePreviewValuation(pre, eq);
  }, [preMoneyVal, maxEquityPct]);

  if (initialState.teamStatus !== "QUALIFIED_R2") {
    const myR2 = initialResults?.finalized ? initialResults.myTeam : null;
    return (
      <div className="space-y-4">
        <Card>
          <CardHeader>
            <div className="flex items-center justify-between gap-2">
              <Badge variant="outline">Round 2 — The Build &amp; Value</Badge>
              <Badge
                variant={
                  myR2?.qualificationStatus === "QUALIFIED_R3"
                    ? "default"
                    : "destructive"
                }
              >
                {initialState.teamStatus}
              </Badge>
            </div>
            <CardTitle className="text-xl font-bold">
              {myR2
                ? myR2.qualificationStatus === "QUALIFIED_R3"
                  ? "Advanced to Equity Arena"
                  : "Build & Value Complete"
                : "Round 2 Submission Locked"}
            </CardTitle>
            <CardDescription>
              Team {initialState.teamName} currently has status{" "}
              {initialState.teamStatus}. Only teams qualified for Round 2
              (QUALIFIED_R2) can create or edit a startup submission.
            </CardDescription>
          </CardHeader>
          {myR2 ? (
            <CardContent className="grid gap-3 pt-2 text-sm sm:grid-cols-4">
              <div>
                <span className="text-muted-foreground block text-xs">
                  Round 2 Score
                </span>
                <span className="font-semibold">
                  {myR2.round2Score.toFixed(2)} / 30.00
                </span>
              </div>
              <div>
                <span className="text-muted-foreground block text-xs">
                  Cumulative Score
                </span>
                <span className="font-semibold">
                  {myR2.cumulativeR2.toFixed(2)} / 50.00
                </span>
              </div>
              <div>
                <span className="text-muted-foreground block text-xs">
                  Rank
                </span>
                <span className="font-semibold">
                  {myR2.rank !== null ? `#${myR2.rank}` : "Unranked"}
                </span>
              </div>
              <div>
                <span className="text-muted-foreground block text-xs">
                  Qualification Status
                </span>
                <span className="font-semibold">
                  {myR2.qualificationStatus === "QUALIFIED_R3"
                    ? "Advanced to Equity Arena"
                    : "Build & Value Complete"}
                </span>
              </div>
            </CardContent>
          ) : null}
        </Card>
      </div>
    );
  }

  const readiness = savedStartup?.readinessStatus ?? "NOT_STARTED";

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);
    setSuccessMsg(null);

    const parsed = roundTwoStartupInputSchema.safeParse({
      name,
      tagline,
      description,
      demoUrl,
      deckUrl,
      preMoneyVal,
      maxEquityPct,
      minInvestmentEc,
    });

    if (!parsed.success) {
      setError(
        parsed.error.issues[0]?.message ??
          "Please fix the highlighted startup fields."
      );
      return;
    }

    setSaving(true);
    try {
      const res = await saveRoundTwoStartupAction(parsed.data);
      if (!res.ok) {
        setError(res.message);
        return;
      }
      setSavedStartup(res.data);
      setSuccessMsg(
        `Saved startup "${res.data.name}" (${res.data.readinessStatus}).`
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
            <Badge variant="secondary">Round 2 — The Build &amp; Value</Badge>
            <div className="flex items-center gap-2">
              <Badge variant="outline">Phase: {initialState.phase}</Badge>
              <Badge variant={readiness === "READY" ? "default" : "secondary"}>
                Readiness: {readiness}
              </Badge>
            </div>
          </div>
          <CardTitle className="text-2xl font-bold">
            Startup Submission &amp; Valuation — {initialState.teamName}
          </CardTitle>
          <CardDescription>
            Submission deadline:{" "}
            {initialState.r2SubmissionEndsAt ?? "Not set yet"} | Server time:{" "}
            {initialState.serverNow}
          </CardDescription>
        </CardHeader>
        {!initialState.isEditable ? (
          <CardContent>
            <p
              role="status"
              className="rounded-md border border-amber-500/40 bg-amber-500/10 p-3 text-sm font-medium"
            >
              Submissions are currently read-only. Editing is permitted only
              while the event is in R2_BUILD and before the submission deadline.
            </p>
          </CardContent>
        ) : null}
      </Card>

      <div className="grid gap-6 lg:grid-cols-3">
        <Card className="lg:col-span-2">
          <CardHeader>
            <CardTitle className="text-lg">
              Startup Profile &amp; Terms
            </CardTitle>
            <CardDescription>
              All valuation calculations and URL checks are enforced by
              PostgreSQL.
            </CardDescription>
          </CardHeader>
          <Separator />
          <CardContent className="pt-6">
            <form onSubmit={handleSubmit} className="space-y-4">
              <div className="space-y-1.5">
                <label htmlFor="startup-name" className="text-sm font-medium">
                  Startup Name
                </label>
                <Input
                  id="startup-name"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  disabled={!initialState.isEditable || saving}
                  placeholder="e.g. NovaGrid AI"
                  required
                />
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="startup-tagline"
                  className="text-sm font-medium"
                >
                  Tagline
                </label>
                <Input
                  id="startup-tagline"
                  value={tagline}
                  onChange={(e) => setTagline(e.target.value)}
                  disabled={!initialState.isEditable || saving}
                  placeholder="One-line value proposition"
                />
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="startup-description"
                  className="text-sm font-medium"
                >
                  Concept Description
                </label>
                <textarea
                  id="startup-description"
                  rows={4}
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  disabled={!initialState.isEditable || saving}
                  placeholder="Problem, solution, traction, and architecture..."
                  className="border-input bg-background placeholder:text-muted-foreground focus-visible:ring-ring flex w-full rounded-md border px-3 py-2 text-sm shadow-xs focus-visible:ring-1 focus-visible:outline-none disabled:cursor-not-allowed disabled:opacity-50"
                />
              </div>

              <div className="grid gap-4 sm:grid-cols-2">
                <div className="space-y-1.5">
                  <label htmlFor="demo-url" className="text-sm font-medium">
                    MVP / Demo URL (HTTPS)
                  </label>
                  <Input
                    id="demo-url"
                    type="url"
                    value={demoUrl}
                    onChange={(e) => setDemoUrl(e.target.value)}
                    disabled={!initialState.isEditable || saving}
                    placeholder="https://demo.example.com"
                  />
                </div>

                <div className="space-y-1.5">
                  <label htmlFor="deck-url" className="text-sm font-medium">
                    Pitch Deck URL (HTTPS)
                  </label>
                  <Input
                    id="deck-url"
                    type="url"
                    value={deckUrl}
                    onChange={(e) => setDeckUrl(e.target.value)}
                    disabled={!initialState.isEditable || saving}
                    placeholder="https://deck.example.com"
                  />
                </div>
              </div>

              <div className="grid gap-4 sm:grid-cols-3">
                <div className="space-y-1.5">
                  <label
                    htmlFor="pre-money-val"
                    className="text-sm font-medium"
                  >
                    Pre-Money Valuation (EC)
                  </label>
                  <Input
                    id="pre-money-val"
                    type="number"
                    step="0.01"
                    min="1"
                    value={preMoneyVal}
                    onChange={(e) => setPreMoneyVal(e.target.value)}
                    disabled={!initialState.isEditable || saving}
                    required
                  />
                </div>

                <div className="space-y-1.5">
                  <label
                    htmlFor="max-equity-pct"
                    className="text-sm font-medium"
                  >
                    Max Equity Pool (1–49%)
                  </label>
                  <Input
                    id="max-equity-pct"
                    type="number"
                    step="0.01"
                    min="1"
                    max="49"
                    value={maxEquityPct}
                    onChange={(e) => setMaxEquityPct(e.target.value)}
                    disabled={!initialState.isEditable || saving}
                    required
                  />
                </div>

                <div className="space-y-1.5">
                  <label
                    htmlFor="min-investment-ec"
                    className="text-sm font-medium"
                  >
                    Min Investment (&ge; 50 EC)
                  </label>
                  <Input
                    id="min-investment-ec"
                    type="number"
                    step="0.01"
                    min="50"
                    value={minInvestmentEc}
                    onChange={(e) => setMinInvestmentEc(e.target.value)}
                    disabled={!initialState.isEditable || saving}
                    required
                  />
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
                disabled={!initialState.isEditable || saving}
              >
                {saving ? "Saving Startup..." : "Save Startup Submission"}
              </Button>
            </form>
          </CardContent>
        </Card>

        <div className="space-y-6">
          <Card>
            <CardHeader>
              <CardTitle className="text-base">
                Live Formula Preview (Non-Authoritative)
              </CardTitle>
              <CardDescription>
                Mirrors Vpost = Vpre / (1 - Emax / 100)
              </CardDescription>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-3 pt-4 text-sm">
              {preview ? (
                <>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Post-Money Valuation
                    </span>
                    <span className="font-semibold">
                      {preview.postMoneyVal.toFixed(2)} EC
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Target Investment
                    </span>
                    <span className="font-semibold">
                      {preview.targetInvestment.toFixed(2)} EC
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Founder Equity After Max Pool
                    </span>
                    <span className="font-semibold">
                      {preview.founderEquityPct.toFixed(2)}%
                    </span>
                  </div>
                </>
              ) : (
                <p className="text-muted-foreground">
                  Enter valid valuation (&gt; 0) and equity (1–49%) to preview.
                </p>
              )}
            </CardContent>
          </Card>

          <Card>
            <CardHeader>
              <CardTitle className="text-base">
                Authoritative Saved Snapshot
              </CardTitle>
              <CardDescription>
                Persisted PostgreSQL values for {initialState.teamName}
              </CardDescription>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-3 pt-4 text-sm">
              {savedStartup ? (
                <>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">Status</span>
                    <Badge
                      variant={
                        savedStartup.readinessStatus === "READY"
                          ? "default"
                          : "secondary"
                      }
                    >
                      {savedStartup.readinessStatus}
                    </Badge>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Post-Money Valuation
                    </span>
                    <span className="font-semibold">
                      {savedStartup.postMoneyVal.toFixed(2)} EC
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Target Investment
                    </span>
                    <span className="font-semibold">
                      {savedStartup.targetInvestment.toFixed(2)} EC
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Founder Equity
                    </span>
                    <span className="font-semibold">
                      {savedStartup.founderEquityPct.toFixed(2)}%
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-muted-foreground">
                      Remaining Equity Pool
                    </span>
                    <span className="font-semibold">
                      {savedStartup.remainingEquityPct.toFixed(2)}%
                    </span>
                  </div>
                  <p className="text-muted-foreground text-xs">
                    Last saved: {savedStartup.updatedAt}
                  </p>
                </>
              ) : (
                <p className="text-muted-foreground">
                  No startup saved yet for this team.
                </p>
              )}
            </CardContent>
          </Card>
        </div>
      </div>
    </div>
  );
}
