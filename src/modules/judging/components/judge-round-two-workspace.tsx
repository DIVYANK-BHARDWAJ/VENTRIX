"use client";

import { useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import { ExternalLink, Save } from "lucide-react";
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
          "Please fix the invalid score inputs."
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
        prev.map((s) =>
          s.teamId === selectedStartup.teamId ? { ...s, myScore: res.data } : s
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
      <VentrixPanel
        title="Round 2 Evaluation — The Build & Value"
        subtitle="Independent 30-point rubric. You only see your own scorecards; other judges' unpublished scores are isolated."
        accentTop
        action={
          <div className="flex flex-wrap items-center gap-2">
            <VentrixStatus
              label={`Phase: ${initialWorkspace.phase}`}
              tone="neutral"
            />
            <VentrixStatus
              label={`Scored: ${scoredCount} / ${startups.length}`}
              tone={
                scoredCount === startups.length && startups.length > 0
                  ? "positive"
                  : "accent"
              }
            />
          </div>
        }
      >
        {!initialWorkspace.isScoringActive ? (
          <VentrixWarningBanner
            title={
              initialWorkspace.isFinalized
                ? "Scorecards Locked"
                : "Judging Closed"
            }
            message={
              initialWorkspace.isFinalized
                ? "Round 2 Finalized — Scorecards Locked. You may review your historical scorecards read-only below."
                : `Round 2 judging is currently closed (Phase: ${initialWorkspace.phase}). Score submission is active only during R2_JUDGING.`
            }
          />
        ) : null}
      </VentrixPanel>

      {startups.length === 0 ? (
        <VentrixPanel title="Judgeable Queue">
          <VentrixEmptyState
            title="Zero READY Judgeable Startups"
            description="Zero READY judgeable startups are currently available."
          />
        </VentrixPanel>
      ) : (
        <div className="grid gap-6 lg:grid-cols-3">
          <VentrixPanel
            title={`Judgeable Startups (${startups.length})`}
            subtitle="Only READY submissions appear here."
          >
            <div className="space-y-2">
              {startups.map((startup) => {
                const isSelected = startup.teamId === selectedStartup?.teamId;
                return (
                  <button
                    key={startup.teamId}
                    type="button"
                    onClick={() => selectStartup(startup)}
                    className={`w-full rounded-lg border p-3 text-left transition-all ${
                      isSelected
                        ? "border-primary bg-primary/10 ring-primary/30 ring-1"
                        : "border-border bg-surface-2 hover:border-border-strong hover:bg-surface-3"
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-foreground text-sm font-semibold">
                        {startup.name}
                      </span>
                      <VentrixStatus
                        label={
                          startup.myScore
                            ? `${startup.myScore.totalScore.toFixed(1)} / 30`
                            : "Unscored"
                        }
                        tone={startup.myScore ? "positive" : "neutral"}
                      />
                    </div>
                    <p className="text-muted-foreground mt-1 text-xs">
                      {startup.teamName} &middot; {startup.domain}
                    </p>
                  </button>
                );
              })}
            </div>
          </VentrixPanel>

          {selectedStartup ? (
            <VentrixPanel
              title={selectedStartup.name}
              subtitle={`${selectedStartup.teamName} (${selectedStartup.domain})${selectedStartup.tagline ? ` — ${selectedStartup.tagline}` : ""}`}
              accentTop
              action={
                <VentrixStatus
                  label={`Post-Money: ${selectedStartup.postMoneyVal.toFixed(2)} EC`}
                  tone="accent"
                />
              }
              className="lg:col-span-2"
            >
              <div className="space-y-6">
                <div className="space-y-3 text-sm">
                  <p className="text-muted-foreground leading-relaxed">
                    {selectedStartup.description}
                  </p>
                  <div className="grid gap-3 sm:grid-cols-2">
                    <div className="border-border bg-surface-2 rounded-lg border p-3 text-xs">
                      <span className="text-muted-foreground block font-mono text-[10px] uppercase">
                        Valuation Terms
                      </span>
                      <span className="tabular-financial text-foreground mt-1 block font-mono font-medium">
                        Pre: {selectedStartup.preMoneyVal.toFixed(2)} EC | Max
                        Pool: {selectedStartup.maxEquityPct}% | Target:{" "}
                        {selectedStartup.targetInvestment.toFixed(2)} EC | Min
                        Ticket: {selectedStartup.minInvestmentEc.toFixed(2)} EC
                      </span>
                    </div>
                    <div className="border-border bg-surface-2 flex flex-wrap items-center gap-4 rounded-lg border p-3 text-xs">
                      {selectedStartup.demoUrl ? (
                        <a
                          href={selectedStartup.demoUrl}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="text-primary inline-flex items-center gap-1 font-medium hover:underline"
                        >
                          Open MVP / Demo
                          <ExternalLink className="h-3 w-3" />
                        </a>
                      ) : null}
                      {selectedStartup.deckUrl ? (
                        <a
                          href={selectedStartup.deckUrl}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="text-primary inline-flex items-center gap-1 font-medium hover:underline"
                        >
                          Open Pitch Deck
                          <ExternalLink className="h-3 w-3" />
                        </a>
                      ) : null}
                    </div>
                  </div>
                </div>

                <form
                  onSubmit={handleSubmit}
                  className="border-border space-y-4 border-t pt-5"
                >
                  <div className="grid gap-4 sm:grid-cols-2">
                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-prototype"
                        className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                        className="tabular-financial bg-surface-2 border-border font-mono"
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-execution"
                        className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                        className="tabular-financial bg-surface-2 border-border font-mono"
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-business"
                        className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                        className="tabular-financial bg-surface-2 border-border font-mono"
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-finance"
                        className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                        className="tabular-financial bg-surface-2 border-border font-mono"
                      />
                    </div>

                    <div className="space-y-1.5">
                      <label
                        htmlFor="rubric-pitch"
                        className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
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
                        className="tabular-financial bg-surface-2 border-border font-mono"
                      />
                    </div>

                    <VentrixMetric
                      label="Total Preview (Max 30)"
                      value={
                        previewTotal !== null
                          ? `${previewTotal.toFixed(2)} / 30.00`
                          : "Invalid"
                      }
                      tone={previewTotal !== null ? "accent" : "negative"}
                    />
                  </div>

                  {error ? (
                    <VentrixErrorState
                      title="Scorecard Error"
                      message={error}
                    />
                  ) : null}
                  {successMsg ? (
                    <VentrixSuccessState message={successMsg} />
                  ) : null}

                  <Button
                    type="submit"
                    disabled={!initialWorkspace.isScoringActive || saving}
                    className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
                  >
                    <Save className="mr-2 h-4 w-4" />
                    {saving
                      ? "Saving Scorecard..."
                      : selectedStartup.myScore
                        ? "Update Scorecard"
                        : "Save Scorecard"}
                  </Button>
                </form>
              </div>
            </VentrixPanel>
          ) : null}
        </div>
      )}
    </div>
  );
}
