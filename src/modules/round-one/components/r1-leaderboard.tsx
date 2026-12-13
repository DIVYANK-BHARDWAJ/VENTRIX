import {
  VentrixEmptyState,
  VentrixPanel,
  VentrixStatus,
} from "@/components/ventrix";
import type { RoundOneLeaderboardResponse } from "@/modules/round-one/types";
import { getQualificationLabel } from "@/modules/round-one/utils/helpers";

export function RoundOneLeaderboard({
  results,
}: Readonly<{ results: RoundOneLeaderboardResponse }>) {
  if (!results.finalized || !results.summary) {
    return null;
  }

  return (
    <VentrixPanel
      title="The Genesis — Final Standings"
      subtitle={`Entrants: ${results.summary.entrants} | Survivors: ${results.summary.survivors} | Bankrupt: ${results.summary.bankrupt}`}
      accentTop
      action={
        <div className="flex items-center gap-2">
          <VentrixStatus label="ROUND 1 STANDINGS" tone="neutral" />
          <VentrixStatus
            label={`Qualified: ${results.summary.qualified} / ${results.summary.advanceLimit}`}
            tone="positive"
          />
        </div>
      }
    >
      {results.standings.length === 0 ? (
        <VentrixEmptyState
          title="No Round 1 Entrants"
          description="No teams participated in Round 1."
        />
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs sm:text-sm">
            <thead>
              <tr className="border-border text-muted-foreground border-b font-mono text-[10px] tracking-[0.12em] uppercase">
                <th className="py-2.5 pr-3">Rank</th>
                <th className="py-2.5 pr-3">Team</th>
                <th className="py-2.5 pr-3">Domain</th>
                <th className="py-2.5 pr-3 text-right">Survival VR1</th>
                <th className="py-2.5 pr-3 text-right">R1 Score</th>
                <th className="py-2.5 text-right">Status</th>
              </tr>
            </thead>
            <tbody className="divide-border/60 divide-y">
              {results.standings.map((row) => (
                <tr
                  key={row.teamId}
                  className="hover:bg-surface-2/40 transition-colors"
                >
                  <td className="tabular-financial py-2.5 pr-3 font-mono font-semibold">
                    {row.rank !== null ? `#${row.rank}` : "—"}
                  </td>
                  <td className="text-foreground py-2.5 pr-3 font-semibold">
                    {row.teamName}
                  </td>
                  <td className="text-muted-foreground py-2.5 pr-3">
                    {row.domain}
                  </td>
                  <td className="tabular-financial py-2.5 pr-3 text-right font-mono">
                    {Number(row.survivalScore).toFixed(2)}
                  </td>
                  <td className="tabular-financial text-primary py-2.5 pr-3 text-right font-mono font-semibold">
                    {row.status === "QUALIFIED_R2"
                      ? Number(row.normalizedScore).toFixed(2)
                      : "—"}
                  </td>
                  <td className="py-2.5 text-right">
                    <VentrixStatus
                      label={getQualificationLabel(row.status)}
                      tone={
                        row.status === "QUALIFIED_R2" ? "positive" : "negative"
                      }
                    />
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </VentrixPanel>
  );
}
