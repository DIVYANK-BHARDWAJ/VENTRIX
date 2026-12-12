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
import { Input } from "@/components/ui/input";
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
    <div className="mx-auto w-full max-w-5xl space-y-6">
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Badge variant="secondary">Round 3 Judge Portal</Badge>
            <Badge variant={workspace.finalized ? "secondary" : "outline"}>
              {workspace.finalized ? "FINALIZED (LOCKED)" : workspace.phase}
            </Badge>
          </div>
          <CardTitle className="text-2xl font-bold">
            Live Pitch, Performance &amp; Investor Dossier Evaluation
          </CardTitle>
          <CardDescription>
            Live investor bid volumes and total EC raised are isolated from the
            Judge Portal.
          </CardDescription>
        </CardHeader>
      </Card>

      {workspace.finalists.length === 0 ? (
        <Card>
          <CardContent className="pt-6 text-sm">
            No QUALIFIED_R3 finalists available yet.
          </CardContent>
        </Card>
      ) : (
        <div className="grid gap-6 md:grid-cols-3">
          <Card>
            <CardHeader>
              <CardTitle className="text-base">Finalists</CardTitle>
            </CardHeader>
            <CardContent className="space-y-2">
              {workspace.finalists.map((f) => (
                <Button
                  key={f.teamId}
                  variant={f.teamId === selectedTeamId ? "default" : "outline"}
                  className="w-full justify-between text-xs"
                  onClick={() => selectFinalist(f.teamId)}
                >
                  <span>{f.teamName}</span>
                  <span>{f.myPitchScore !== null ? "Scored" : "Pending"}</span>
                </Button>
              ))}
            </CardContent>
          </Card>

          {current && (
            <Card className="md:col-span-2">
              <CardHeader>
                <CardTitle className="text-lg">
                  {current.startupName} ({current.teamName})
                </CardTitle>
                <CardDescription>
                  {current.domain} · {current.tagline ?? "No tagline"}
                </CardDescription>
              </CardHeader>
              <CardContent className="space-y-4">
                <div className="rounded border p-3 text-xs">
                  <p className="font-semibold">
                    Investor Dossier Summary (Anonymized)
                  </p>
                  <p className="mt-1">
                    Accepted Deals: {current.dossierDealCount} | Unique Sectors:{" "}
                    {current.dossierUniqueSectors}
                  </p>
                  {current.dossierRationales.length > 0 && (
                    <ul className="mt-2 list-disc space-y-1 pl-4">
                      {current.dossierRationales.map((r, i) => (
                        <li key={i}>
                          [{r.targetDomain}] {r.rationale}
                        </li>
                      ))}
                    </ul>
                  )}
                </div>

                {error && (
                  <div
                    role="alert"
                    className="border-destructive/40 bg-destructive/10 text-destructive rounded border px-3 py-2 text-xs"
                  >
                    {error}
                  </div>
                )}
                {notice && (
                  <div className="rounded border border-emerald-500/40 bg-emerald-500/10 px-3 py-2 text-xs text-emerald-700">
                    {notice}
                  </div>
                )}

                <div className="grid gap-3 sm:grid-cols-3">
                  <div>
                    <label className="text-xs font-medium">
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
                    />
                  </div>
                  <div>
                    <label className="text-xs font-medium">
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
                    />
                  </div>
                  <div>
                    <label className="text-xs font-medium">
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
                    />
                  </div>
                </div>

                <Button
                  disabled={!canScore || saving}
                  onClick={() => void handleSubmit()}
                >
                  {saving ? "Saving..." : "Save Round 3 Scorecard"}
                </Button>
              </CardContent>
            </Card>
          )}
        </div>
      )}
    </div>
  );
}
