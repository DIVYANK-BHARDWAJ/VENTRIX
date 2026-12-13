"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Lock, Save } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixEmptyState,
  VentrixErrorState,
  VentrixPanel,
  VentrixStatus,
  VentrixSuccessState,
} from "@/components/ventrix";
import { submitRoundThreeScoreAction } from "@/modules/leaderboard/server/actions";
import type { JudgeRoundThreeWorkspace } from "@/modules/leaderboard/types";

export function JudgeRoundThreeWorkspaceView({
  initialWorkspace,
}: Readonly<{
  initialWorkspace: JudgeRoundThreeWorkspace;
}>) {
  const router = useRouter();
  const [workspace] = useState(initialWorkspace);
  const [selectedTeamId, setSelectedTeamId] = useState<string>(
    initialWorkspace.finalists[0]?.teamId ?? ""
  );
  const current = workspace.finalists.find((f) => f.teamId === selectedTeamId);

  const [pitch, setPitch] = useState<string>(
    current?.myPitchScore !== null && current?.myPitchScore !== undefined
      ? String(current.myPitchScore)
      : "0"
  );
  const [perf, setPerf] = useState<string>(
    current?.myPerformanceScore !== null &&
      current?.myPerformanceScore !== undefined
      ? String(current.myPerformanceScore)
      : "0"
  );
  const [dossier, setDossier] = useState<string>(
    current?.myDossierScore !== null && current?.myDossierScore !== undefined
      ? String(current.myDossierScore)
      : "0"
  );
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  function selectFinalist(teamId: string) {
    setSelectedTeamId(teamId);
    const f = workspace.finalists.find((item) => item.teamId === teamId);
    setPitch(
      f?.myPitchScore !== null && f?.myPitchScore !== undefined
        ? String(f.myPitchScore)
        : "0"
    );
    setPerf(
      f?.myPerformanceScore !== null && f?.myPerformanceScore !== undefined
        ? String(f.myPerformanceScore)
        : "0"
    );
    setDossier(
      f?.myDossierScore !== null && f?.myDossierScore !== undefined
        ? String(f.myDossierScore)
        : "0"
    );
    setError(null);
    setNotice(null);
  }

  async function handleSubmit() {
    if (!current) return;
    setError(null);
    setNotice(null);
    setSaving(true);
    try {
      const res = await submitRoundThreeScoreAction({
        teamId: current.teamId,
        pitchScore: Number(pitch),
        performanceScore: Number(perf),
        dossierScore: Number(dossier),
      });
      if (!res.ok) {
        setError(res.message);
        return;
      }
      setNotice(`Saved Round 3 scores for ${current.teamName}.`);
      router.refresh();
    } finally {
      setSaving(false);
    }
  }

  const canScore =
    !workspace.finalized &&
    (workspace.phase === "R3_ARENA_LIVE" ||
      workspace.phase === "R3_MARKET_FROZEN");

  return (
    <div className="space-y-6">
      <VentrixPanel
        title="Live Pitch, Performance & Investor Dossier Evaluation"
        subtitle="Live investor bid volumes and total EC raised are isolated from the Judge Portal."
        accentTop
        action={
          <div className="flex items-center gap-2">
            <VentrixStatus label="Round 3 Judge Portal" tone="strategic" />
            <VentrixStatus
              label={
                workspace.finalized ? "FINALIZED (LOCKED)" : workspace.phase
              }
              tone={workspace.finalized ? "neutral" : "positive"}
            />
          </div>
        }
      >
        <div className="border-border bg-surface-2/60 text-muted-foreground flex items-center gap-2 rounded-md border px-3 py-2 text-xs">
          <Lock className="text-primary h-3.5 w-3.5 shrink-0" />
          <span>
            Blind evaluation boundary active: EC orderbooks and bid counts are
            excluded from this view.
          </span>
        </div>
      </VentrixPanel>

      {workspace.finalists.length === 0 ? (
        <VentrixPanel title="Finalists">
          <VentrixEmptyState
            title="No Finalists Yet"
            description="No QUALIFIED_R3 finalists available yet."
          />
        </VentrixPanel>
      ) : (
        <div className="grid gap-6 md:grid-cols-3">
          <VentrixPanel
            title="Finalists"
            subtitle="Select a finalist to score."
          >
            <div className="space-y-2">
              {workspace.finalists.map((f) => {
                const isSelected = f.teamId === selectedTeamId;
                return (
                  <button
                    key={f.teamId}
                    type="button"
                    onClick={() => selectFinalist(f.teamId)}
                    className={`flex w-full items-center justify-between rounded-lg border px-3 py-2.5 text-left text-xs transition-all ${
                      isSelected
                        ? "border-primary bg-primary/10 ring-primary/30 ring-1"
                        : "border-border bg-surface-2 hover:border-border-strong hover:bg-surface-3"
                    }`}
                  >
                    <span className="text-foreground font-semibold">
                      {f.teamName}
                    </span>
                    <VentrixStatus
                      label={f.myPitchScore !== null ? "Scored" : "Pending"}
                      tone={f.myPitchScore !== null ? "positive" : "neutral"}
                    />
                  </button>
                );
              })}
            </div>
          </VentrixPanel>

          {current ? (
            <VentrixPanel
              title={`${current.startupName} (${current.teamName})`}
              subtitle={`${current.domain} · ${current.tagline ?? "No tagline"}`}
              accentTop
              className="md:col-span-2"
            >
              <div className="space-y-4">
                <div className="border-border bg-surface-2 rounded-lg border p-3.5 text-xs">
                  <p className="text-foreground font-semibold">
                    Investor Dossier Summary (Anonymized)
                  </p>
                  <p className="text-muted-foreground mt-1 font-mono">
                    Accepted Deals: {current.dossierDealCount} | Unique Sectors:{" "}
                    {current.dossierUniqueSectors}
                  </p>
                  {current.dossierRationales.length > 0 ? (
                    <ul className="text-muted-foreground mt-2 list-disc space-y-1 pl-4">
                      {current.dossierRationales.map((r, i) => (
                        <li key={i}>
                          <span className="text-primary font-mono">
                            [{r.targetDomain}]
                          </span>{" "}
                          {r.rationale}
                        </li>
                      ))}
                    </ul>
                  ) : null}
                </div>

                {error ? (
                  <VentrixErrorState title="Score Error" message={error} />
                ) : null}
                {notice ? <VentrixSuccessState message={notice} /> : null}

                <div className="grid gap-3 sm:grid-cols-3">
                  <div className="space-y-1.5">
                    <label className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase">
                      Live Pitch (0–20)
                    </label>
                    <Input
                      type="number"
                      min={0}
                      max={20}
                      step={0.5}
                      value={pitch}
                      disabled={!canScore || saving}
                      onChange={(e) => setPitch(e.target.value)}
                      className="tabular-financial bg-surface-2 border-border font-mono"
                    />
                  </div>
                  <div className="space-y-1.5">
                    <label className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase">
                      Performance (0–10)
                    </label>
                    <Input
                      type="number"
                      min={0}
                      max={10}
                      step={0.5}
                      value={perf}
                      disabled={!canScore || saving}
                      onChange={(e) => setPerf(e.target.value)}
                      className="tabular-financial bg-surface-2 border-border font-mono"
                    />
                  </div>
                  <div className="space-y-1.5">
                    <label className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase">
                      Investor Dossier (0–12)
                    </label>
                    <Input
                      type="number"
                      min={0}
                      max={12}
                      step={0.5}
                      value={dossier}
                      disabled={!canScore || saving}
                      onChange={(e) => setDossier(e.target.value)}
                      className="tabular-financial bg-surface-2 border-border font-mono"
                    />
                  </div>
                </div>

                <Button
                  disabled={!canScore || saving}
                  onClick={() => void handleSubmit()}
                  className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
                >
                  <Save className="mr-2 h-4 w-4" />
                  {saving ? "Saving..." : "Save Round 3 Scorecard"}
                </Button>
              </div>
            </VentrixPanel>
          ) : null}
        </div>
      )}
    </div>
  );
}
