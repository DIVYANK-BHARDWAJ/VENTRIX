import { Badge } from "@/components/ui/badge";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import type { RoundOneLeaderboardResponse } from "@/modules/round-one/types";
import { getQualificationLabel } from "@/modules/round-one/utils/helpers";

export function RoundOneLeaderboard({
  results,
}: Readonly<{ results: RoundOneLeaderboardResponse }>) {
  if (!results.finalized || !results.summary) {
    return null;
  }

  return (
    <Card>
      <CardHeader>
        <div className="flex flex-wrap items-center justify-between gap-2">
          <Badge variant="secondary">Round 1 Standings</Badge>
          <Badge variant="outline">
            Qualified: {results.summary.qualified} /{" "}
            {results.summary.advanceLimit}
          </Badge>
        </div>
        <CardTitle>The Genesis — Final Standings</CardTitle>
        <CardDescription>
          Entrants: {results.summary.entrants} | Survivors:{" "}
          {results.summary.survivors} | Bankrupt: {results.summary.bankrupt}
        </CardDescription>
      </CardHeader>
      <CardContent>
        {results.standings.length === 0 ? (
          <p className="text-muted-foreground text-sm">
            No teams participated in Round 1.
          </p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead>
                <tr className="border-b text-xs uppercase">
                  <th className="py-2 pr-3">Rank</th>
                  <th className="py-2 pr-3">Team</th>
                  <th className="py-2 pr-3">Domain</th>
                  <th className="py-2 pr-3">Survival VR1</th>
                  <th className="py-2 pr-3">R1 Score</th>
                  <th className="py-2">Status</th>
                </tr>
              </thead>
              <tbody>
                {results.standings.map((row) => (
                  <tr key={row.teamId} className="border-b last:border-0">
                    <td className="py-2 pr-3 font-medium">
                      {row.rank !== null ? `#${row.rank}` : "—"}
                    </td>
                    <td className="py-2 pr-3 font-semibold">{row.teamName}</td>
                    <td className="py-2 pr-3">{row.domain}</td>
                    <td className="py-2 pr-3">
                      {Number(row.survivalScore).toFixed(2)}
                    </td>
                    <td className="py-2 pr-3">
                      {row.status === "QUALIFIED_R2"
                        ? Number(row.normalizedScore).toFixed(2)
                        : "—"}
                    </td>
                    <td className="py-2">
                      <Badge
                        variant={
                          row.status === "QUALIFIED_R2" ? "default" : "outline"
                        }
                      >
                        {getQualificationLabel(row.status)}
                      </Badge>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </CardContent>
    </Card>
  );
}
