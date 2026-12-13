"use client";

import { useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import { Calculator, Database, Save } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixEmptyState,
  VentrixErrorState,
  VentrixMetric,
  VentrixPanel,
  VentrixStatus,
  VentrixSuccessState,
  VentrixWarningBanner,
} from "@/components/ventrix";
import type { RoundTwoResultsResponse } from "@/modules/judging/types";
import { roundTwoStartupInputSchema } from "@/modules/round-two/schemas/startup";
import { saveRoundTwoStartupAction } from "@/modules/round-two/server/actions";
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
      <VentrixPanel
        title={
          myR2
            ? myR2.qualificationStatus === "QUALIFIED_R3"
              ? "Advanced to Equity Arena"
              : "Build & Value Complete"
            : "Round 2 Submission Locked"
        }
        subtitle={`Team ${initialState.teamName} currently has status ${initialState.teamStatus}. Only teams qualified for Round 2 (QUALIFIED_R2) can create or edit a startup submission.`}
        accentTop
        action={
          <div className="flex items-center gap-2">
            <VentrixStatus label="ROUND 2 — THE BUILD & VALUE" tone="neutral" />
            <VentrixStatus
              label={initialState.teamStatus}
              tone={
                myR2?.qualificationStatus === "QUALIFIED_R3"
                  ? "positive"
                  : "negative"
              }
            />
          </div>
        }
      >
        {myR2 ? (
          <div className="grid gap-3 sm:grid-cols-4">
            <VentrixMetric
              label="Round 2 Score"
              value={`${myR2.round2Score.toFixed(2)} / 30.00`}
              tone="accent"
            />
            <VentrixMetric
              label="Cumulative Score"
              value={`${myR2.cumulativeR2.toFixed(2)} / 50.00`}
              tone="positive"
            />
            <VentrixMetric
              label="Rank"
              value={myR2.rank !== null ? `#${myR2.rank}` : "Unranked"}
            />
            <VentrixMetric
              label="Qualification Status"
              value={
                myR2.qualificationStatus === "QUALIFIED_R3"
                  ? "Advanced to Equity Arena"
                  : "Build & Value Complete"
              }
              tone={
                myR2.qualificationStatus === "QUALIFIED_R3"
                  ? "positive"
                  : "neutral"
              }
            />
          </div>
        ) : (
          <VentrixEmptyState
            title="Submission Editing Unavailable"
            description="Your team is not in QUALIFIED_R2 status."
          />
        )}
      </VentrixPanel>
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
      <VentrixPanel
        title={`Startup Submission & Valuation — ${initialState.teamName}`}
        subtitle={`Submission deadline: ${initialState.r2SubmissionEndsAt ?? "Not set yet"} | Server time: ${initialState.serverNow}`}
        accentTop
        action={
          <div className="flex flex-wrap items-center gap-2">
            <VentrixStatus
              label="Round 2 — The Build & Value"
              tone="strategic"
            />
            <VentrixStatus
              label={`Phase: ${initialState.phase}`}
              tone="neutral"
            />
            <VentrixStatus
              label={`Readiness: ${readiness}`}
              tone={readiness === "READY" ? "positive" : "warning"}
            />
          </div>
        }
      >
        {!initialState.isEditable ? (
          <VentrixWarningBanner
            title="Read-Only Window"
            message="Submissions are currently read-only. Editing is permitted only while the event is in R2_BUILD and before the submission deadline."
          />
        ) : null}
      </VentrixPanel>

      <div className="grid gap-6 lg:grid-cols-3">
        <VentrixPanel
          title="Startup Profile & Terms"
          subtitle="All valuation calculations and URL checks are enforced by PostgreSQL."
          className="lg:col-span-2"
        >
          <form onSubmit={handleSubmit} className="space-y-4">
            <div className="space-y-1.5">
              <label
                htmlFor="startup-name"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Startup Name
              </label>
              <Input
                id="startup-name"
                value={name}
                onChange={(e) => setName(e.target.value)}
                disabled={!initialState.isEditable || saving}
                placeholder="e.g. NovaGrid AI"
                required
                className="bg-surface-2 border-border focus-visible:border-primary"
              />
            </div>

            <div className="space-y-1.5">
              <label
                htmlFor="startup-tagline"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Tagline
              </label>
              <Input
                id="startup-tagline"
                value={tagline}
                onChange={(e) => setTagline(e.target.value)}
                disabled={!initialState.isEditable || saving}
                placeholder="One-line value proposition"
                className="bg-surface-2 border-border focus-visible:border-primary"
              />
            </div>

            <div className="space-y-1.5">
              <label
                htmlFor="startup-description"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                className="bg-surface-2 border-border text-foreground placeholder:text-muted-foreground focus-visible:border-primary flex w-full rounded-md border px-3 py-2 text-sm focus-visible:outline-none disabled:cursor-not-allowed disabled:opacity-50"
              />
            </div>

            <div className="grid gap-4 sm:grid-cols-2">
              <div className="space-y-1.5">
                <label
                  htmlFor="demo-url"
                  className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
                >
                  MVP / Demo URL (HTTPS)
                </label>
                <Input
                  id="demo-url"
                  type="url"
                  value={demoUrl}
                  onChange={(e) => setDemoUrl(e.target.value)}
                  disabled={!initialState.isEditable || saving}
                  placeholder="https://demo.example.com"
                  className="bg-surface-2 border-border focus-visible:border-primary font-mono text-xs"
                />
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="deck-url"
                  className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
                >
                  Pitch Deck URL (HTTPS)
                </label>
                <Input
                  id="deck-url"
                  type="url"
                  value={deckUrl}
                  onChange={(e) => setDeckUrl(e.target.value)}
                  disabled={!initialState.isEditable || saving}
                  placeholder="https://deck.example.com"
                  className="bg-surface-2 border-border focus-visible:border-primary font-mono text-xs"
                />
              </div>
            </div>

            <div className="grid gap-4 sm:grid-cols-3">
              <div className="space-y-1.5">
                <label
                  htmlFor="pre-money-val"
                  className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                  className="tabular-financial bg-surface-2 border-border focus-visible:border-primary font-mono"
                />
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="max-equity-pct"
                  className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                  className="tabular-financial bg-surface-2 border-border focus-visible:border-primary font-mono"
                />
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="min-investment-ec"
                  className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                  className="tabular-financial bg-surface-2 border-border focus-visible:border-primary font-mono"
                />
              </div>
            </div>

            {error ? (
              <VentrixErrorState title="Validation Error" message={error} />
            ) : null}
            {successMsg ? <VentrixSuccessState message={successMsg} /> : null}

            <Button
              type="submit"
              disabled={!initialState.isEditable || saving}
              className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
            >
              <Save className="mr-2 h-4 w-4" />
              {saving ? "Saving Startup..." : "Save Startup Submission"}
            </Button>
          </form>
        </VentrixPanel>

        <div className="space-y-6">
          <VentrixPanel
            title="Live Formula Preview (Non-Authoritative)"
            subtitle="Mirrors Vpost = Vpre / (1 - Emax / 100)"
            action={<Calculator className="text-primary h-4 w-4" />}
          >
            {preview ? (
              <div className="space-y-3 text-sm">
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">
                    Post-Money Valuation
                  </span>
                  <span className="tabular-financial text-primary font-mono font-semibold">
                    {preview.postMoneyVal.toFixed(2)} EC
                  </span>
                </div>
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">
                    Target Investment
                  </span>
                  <span className="tabular-financial font-mono font-semibold">
                    {preview.targetInvestment.toFixed(2)} EC
                  </span>
                </div>
                <div className="flex items-center justify-between">
                  <span className="text-muted-foreground text-xs">
                    Founder Equity After Max Pool
                  </span>
                  <span className="tabular-financial font-mono font-semibold">
                    {preview.founderEquityPct.toFixed(2)}%
                  </span>
                </div>
              </div>
            ) : (
              <p className="text-muted-foreground text-xs">
                Enter valid valuation (&gt; 0) and equity (1–49%) to preview.
              </p>
            )}
          </VentrixPanel>

          <VentrixPanel
            title="Authoritative Saved Snapshot"
            subtitle={`Persisted PostgreSQL values for ${initialState.teamName}`}
            action={<Database className="text-positive h-4 w-4" />}
          >
            {savedStartup ? (
              <div className="space-y-3 text-sm">
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">Status</span>
                  <VentrixStatus
                    label={savedStartup.readinessStatus}
                    tone={
                      savedStartup.readinessStatus === "READY"
                        ? "positive"
                        : "warning"
                    }
                  />
                </div>
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">
                    Post-Money Valuation
                  </span>
                  <span className="tabular-financial font-mono font-semibold">
                    {savedStartup.postMoneyVal.toFixed(2)} EC
                  </span>
                </div>
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">
                    Target Investment
                  </span>
                  <span className="tabular-financial font-mono font-semibold">
                    {savedStartup.targetInvestment.toFixed(2)} EC
                  </span>
                </div>
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">
                    Founder Equity
                  </span>
                  <span className="tabular-financial font-mono font-semibold">
                    {savedStartup.founderEquityPct.toFixed(2)}%
                  </span>
                </div>
                <div className="border-border flex items-center justify-between border-b pb-2">
                  <span className="text-muted-foreground text-xs">
                    Remaining Equity Pool
                  </span>
                  <span className="tabular-financial font-mono font-semibold">
                    {savedStartup.remainingEquityPct.toFixed(2)}%
                  </span>
                </div>
                <p className="text-muted-foreground font-mono text-[11px]">
                  Last saved: {savedStartup.updatedAt}
                </p>
              </div>
            ) : (
              <VentrixEmptyState
                title="No Saved Snapshot"
                description="No startup saved yet for this team."
              />
            )}
          </VentrixPanel>
        </div>
      </div>
    </div>
  );
}
