import { redirect } from "next/navigation";
import { UnauthenticatedError } from "@/modules/auth/types";
import { FinalLeaderboardView } from "@/modules/leaderboard/components/final-leaderboard-view";
import { getFinalLeaderboard } from "@/modules/leaderboard/server/service";

export const instant = false;

export default async function LeaderboardPage() {
  let snapshot;
  try {
    snapshot = await getFinalLeaderboard();
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    throw error;
  }

  return (
    <main className="bg-background min-h-screen px-4 py-8">
      <FinalLeaderboardView snapshot={snapshot} />
    </main>
  );
}
