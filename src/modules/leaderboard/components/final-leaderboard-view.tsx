"use client";

import { useCallback } from "react";
import { useRouter } from "next/navigation";
import { Award, Trophy } from "lucide-react";
import {
  VentrixEmptyState,
  VentrixPanel,
  VentrixStatus,
} from "@/components/ventrix";
import type { FinalLeaderboardSnapshot } from "@/modules/leaderboard/types";
import { useResilientReconcile } from "@/modules/realtime/client/use-resilient-reconcile";

export function FinalLeaderboardView({
  snapshot,
}: Readonly<{
  snapshot: FinalLeaderboardSnapshot;
}>) {
  const router = useRouter();
  const handleReconcile = useCallback(async () => {
    router.refresh();
    return true;
  }, [router]);

  useResilientReconcile({
    enabled: !snapshot.published,
    fallbackIntervalMs: 30_000,
    onReconcile: handleReconcile,
  });

  if (!snapshot.published && snapshot.standings.length === 0) {
    return (
      <VentrixPanel
        title="Results Pending Publication"
        subtitle={`Current phase: ${snapshot.phase}. Final standings and awards will appear once results are finalized and published.`}
        accentTop
        action={
          <VentrixStatus label="Equity Wars Final Leaderboard" tone="warning" />
        }
      >
        <VentrixEmptyState
          title="Standings Not Yet Published"
          description="Final portfolio valuations, grand totals, and competition awards will unlock automatically upon publication."
        />
      </VentrixPanel>
    );
  }

  const podium = snapshot.standings.slice(0, 3);

  return (
    <div className="space-y-6">
      <VentrixPanel
        title="Final Standings & Awards (100-Point Rubric)"
        subtitle="Round 1 (20) + Round 2 (30) + Round 3 Pitch (20) + Investment Strategy (20) + Performance (10)"
        accentTop
        action={
          <div className="flex items-center gap-2">
            <VentrixStatus
              label="Equity Wars Final Leaderboard"
              tone="neutral"
            />
            <VentrixStatus
              label={snapshot.published ? "RESULTS PUBLISHED" : "ADMIN PREVIEW"}
              tone={snapshot.published ? "positive" : "warning"}
            />
          </div>
        }
      >
        {podium.length > 0 ? (
          <div className="grid gap-4 md:grid-cols-3">
            {podium.map((row, idx) => (
              <div
                key={row.teamId}
                className={`rounded-lg border p-4 ${
                  idx === 0
                    ? "border-primary/60 bg-primary/5"
                    : "border-border bg-surface-2"
                }`}
              >
                <div className="flex items-center justify-between">
                  <span className="text-primary font-mono text-xs font-bold uppercase">
                    RANK #{row.finalRank}
                  </span>
                  <Trophy
                    className={`h-4 w-4 ${
                      idx === 0 ? "text-primary" : "text-muted-foreground"
                    }`}
                  />
                </div>
                <div className="text-foreground mt-2 text-base font-semibold">
                  {row.teamName}
                </div>
                <div className="text-muted-foreground text-xs">
                  {row.startupName} · {row.domain}
                </div>
                <div className="border-border mt-3 flex items-baseline justify-between border-t pt-3">
                  <span className="text-muted-foreground font-mono text-[10px] uppercase">
                    Grand Total
                  </span>
                  <span className="tabular-financial text-primary font-mono text-xl font-bold">
                    {row.grandTotal.toFixed(2)}
                  </span>
                </div>
              </div>
            ))}
          </div>
        ) : null}
      </VentrixPanel>

      {snapshot.awards.length > 0 ? (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
          {snapshot.awards.map((award) => (
            <div
              key={award.awardKey}
              className="border-border bg-surface-1 flex flex-col justify-between rounded-lg border p-4"
            >
              <div className="space-y-2">
                <div className="flex items-center justify-between gap-2">
                  <VentrixStatus label={award.awardTitle} tone="strategic" />
                  <Award className="text-primary h-4 w-4 shrink-0" />
                </div>
                <div className="text-foreground text-sm font-semibold">
                  {award.teamName}
                </div>
                <div className="text-muted-foreground text-xs">
                  {award.startupName}
                </div>
              </div>
              <div className="border-border tabular-financial text-foreground mt-3 border-t pt-2 font-mono text-xs font-semibold">
                Score: {award.metricValue.toFixed(2)}
              </div>
            </div>
          ))}
        </div>
      ) : null}

      <VentrixPanel
        title="Finalist Rankings"
        subtitle="Complete breakdown across all five evaluation pillars."
      >
        {snapshot.standings.length === 0 ? (
          <VentrixEmptyState
            title="No Finalists Ranked"
            description="No finalists ranked."
          />
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-border text-muted-foreground border-b font-mono text-[10px] tracking-[0.1em] uppercase">
                  <th className="py-2.5 pr-3">Rank</th>
                  <th className="py-2.5 pr-3">Team / Startup</th>
                  <th className="py-2.5 pr-3 text-right">R1 (20)</th>
                  <th className="py-2.5 pr-3 text-right">R2 (30)</th>
                  <th className="py-2.5 pr-3 text-right">Pitch (20)</th>
                  <th className="py-2.5 pr-3 text-right">Strategy (20)</th>
                  <th className="py-2.5 pr-3 text-right">Perf (10)</th>
                  <th className="py-2.5 pr-3 text-right">Portfolio (EC)</th>
                  <th className="py-2.5 pr-3 text-right">Mult</th>
                  <th className="py-2.5 text-right">Total (100)</th>
                </tr>
              </thead>
              <tbody className="divide-border/60 divide-y">
                {snapshot.standings.map((row) => (
                  <tr
                    key={row.teamId}
                    className="hover:bg-surface-2/40 transition-colors"
                  >
                    <td className="tabular-financial text-primary py-2.5 pr-3 font-mono font-bold">
                      #{row.finalRank}
                    </td>
                    <td className="py-2.5 pr-3">
                      <div className="text-foreground font-semibold">
                        {row.teamName}
                      </div>
                      <div className="text-muted-foreground">
                        {row.startupName} · {row.domain}
                      </div>
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.round1Score.toFixed(2)}
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.round2Score.toFixed(2)}
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.round3PitchScore.toFixed(2)}
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.investmentStrategyScore.toFixed(2)}
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.performanceScore.toFixed(2)}
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.portfolioValue.toFixed(2)} (+
                      {row.portfolioBonus.toFixed(2)})
                    </td>
                    <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                      {row.performanceMultiplier.toFixed(2)}x
                    </td>
                    <td className="tabular-financial text-primary py-2.5 text-right font-mono font-bold">
                      {row.grandTotal.toFixed(2)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </VentrixPanel>
    </div>
  );
}
