import { redirect } from "next/navigation";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { JudgeRoundThreeWorkspaceView } from "@/modules/leaderboard/components/judge-round-three-workspace";
import { getJudgeRoundThreeWorkspace } from "@/modules/leaderboard/server/service";

export const instant = false;

export default async function JudgeRoundThreePage() {
  try {
    await requireSystemRole(["JUDGE", "ADMIN"]);
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="JUDGE" />;
    }
    throw error;
  }

  const workspace = await getJudgeRoundThreeWorkspace();

  return (
    <main className="bg-background min-h-screen px-4 py-8">
      <JudgeRoundThreeWorkspaceView initialWorkspace={workspace} />
    </main>
  );
}
