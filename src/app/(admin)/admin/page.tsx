import { redirect } from "next/navigation";
import { AdminControlTower } from "@/modules/admin/components/admin-control-tower";
import { getAdminControlTowerSnapshot } from "@/modules/admin/server/service";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import {
  getFinalLeaderboard,
  getJudgeRoundThreeWorkspace,
} from "@/modules/leaderboard/server/service";

export const instant = false;

export default async function AdminControlPage() {
  try {
    await requireSystemRole("ADMIN");
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="ADMIN" />;
    }
    throw error;
  }

  const [snapshot, leaderboard, r3Workspace] = await Promise.all([
    getAdminControlTowerSnapshot(),
    getFinalLeaderboard(),
    getJudgeRoundThreeWorkspace(),
  ]);

  return (
    <main className="bg-background min-h-screen px-4 py-8">
      <AdminControlTower
        initialSnapshot={snapshot}
        initialResultsFinalized={leaderboard.finalized}
        initialFinalistBands={r3Workspace.finalists}
      />
    </main>
  );
}
