"use client";

import { useCallback } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { useResilientReconcile } from "@/modules/realtime/client/use-resilient-reconcile";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Separator } from "@/components/ui/separator";
import type { FinalLeaderboardSnapshot } from "@/modules/leaderboard/types";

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
      <Card className="mx-auto w-full max-w-4xl">
        <CardHeader>
          <Badge variant="secondary" className="w-fit">
            Equity Wars Final Leaderboard
          </Badge>
          <CardTitle className="text-2xl font-bold">
            Results Pending Publication
          </CardTitle>
          <CardDescription>
            Current phase: {snapshot.phase}. Final standings and awards will
            appear once results are finalized and published.
          </CardDescription>
        </CardHeader>
      </Card>
    );
  }

  return (
    <div className="mx-auto w-full max-w-6xl space-y-6">
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Badge variant="secondary">Equity Wars Final Leaderboard</Badge>
            <Badge variant={snapshot.published ? "default" : "outline"}>
              {snapshot.published ? "RESULTS PUBLISHED" : "ADMIN PREVIEW"}
            </Badge>
          </div>
          <CardTitle className="text-2xl font-bold">
            Final Standings &amp; Awards (100-Point Rubric)
          </CardTitle>
          <CardDescription>
            Round 1 (20) + Round 2 (30) + Round 3 Pitch (20) + Investment
            Strategy (20) + Performance (10)
          </CardDescription>
        </CardHeader>
      </Card>

      {snapshot.awards.length > 0 && (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
          {snapshot.awards.map((award) => (
            <Card key={award.awardKey}>
              <CardHeader className="pb-2">
                <Badge variant="outline" className="w-fit text-xs">
                  {award.awardTitle}
                </Badge>
                <CardTitle className="text-base">{award.teamName}</CardTitle>
                <CardDescription className="text-xs">
                  {award.startupName}
                </CardDescription>
              </CardHeader>
              <CardContent className="text-xs font-semibold">
                Score: {award.metricValue.toFixed(2)}
              </CardContent>
            </Card>
          ))}
        </div>
      )}

      <Card>
        <CardHeader>
          <CardTitle className="text-lg">Finalist Rankings</CardTitle>
        </CardHeader>
        <Separator />
        <CardContent className="overflow-x-auto pt-4">
          {snapshot.standings.length === 0 ? (
            <p className="text-muted-foreground text-sm">
              No finalists ranked.
            </p>
          ) : (
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b font-semibold">
                  <th className="py-2 pr-3">Rank</th>
                  <th className="py-2 pr-3">Team / Startup</th>
                  <th className="py-2 pr-3">R1 (20)</th>
                  <th className="py-2 pr-3">R2 (30)</th>
                  <th className="py-2 pr-3">Pitch (20)</th>
                  <th className="py-2 pr-3">Strategy (20)</th>
                  <th className="py-2 pr-3">Perf (10)</th>
                  <th className="py-2 pr-3">Portfolio (EC)</th>
                  <th className="py-2 pr-3">Mult</th>
                  <th className="py-2">Total (100)</th>
                </tr>
              </thead>
              <tbody>
                {snapshot.standings.map((row) => (
                  <tr key={row.teamId} className="border-b last:border-none">
                    <td className="py-2 pr-3 font-bold">#{row.finalRank}</td>
                    <td className="py-2 pr-3">
                      <div className="font-medium">{row.teamName}</div>
                      <div className="text-muted-foreground">
                        {row.startupName} · {row.domain}
                      </div>
                    </td>
                    <td className="py-2 pr-3">{row.round1Score.toFixed(2)}</td>
                    <td className="py-2 pr-3">{row.round2Score.toFixed(2)}</td>
                    <td className="py-2 pr-3">
                      {row.round3PitchScore.toFixed(2)}
                    </td>
                    <td className="py-2 pr-3">
                      {row.investmentStrategyScore.toFixed(2)}
                    </td>
                    <td className="py-2 pr-3">
                      {row.performanceScore.toFixed(2)}
                    </td>
                    <td className="py-2 pr-3">
                      {row.portfolioValue.toFixed(2)} (+
                      {row.portfolioBonus.toFixed(2)})
                    </td>
                    <td className="py-2 pr-3">
                      {row.performanceMultiplier.toFixed(2)}x
                    </td>
                    <td className="py-2 font-bold">
                      {row.grandTotal.toFixed(2)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </CardContent>
      </Card>
    </div>
  );
}
