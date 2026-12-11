import { redirect } from "next/navigation";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { JudgeRoundTwoWorkspace } from "@/modules/judging/components/judge-round-two-workspace";
import { getJudgeRoundTwoWorkspace } from "@/modules/judging/server/service";

export const instant = false;

export default async function JudgeRoundTwoPage() {
  try {
    await requireSystemRole("JUDGE");
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="JUDGE" />;
    }
    throw error;
  }

  const workspace = await getJudgeRoundTwoWorkspace();

  return (
    <main className="bg-background mx-auto min-h-screen max-w-6xl px-4 py-8">
      <JudgeRoundTwoWorkspace initialWorkspace={workspace} />
    </main>
  );
}
