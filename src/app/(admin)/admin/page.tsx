import { redirect } from "next/navigation";
import { EventControlCard } from "@/modules/admin/components/event-control-card";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { getEventSnapshot } from "@/modules/event-state/server/service";
import { getAdminJudgingMatrix } from "@/modules/judging/server/service";
import { getRoundOneResults } from "@/modules/round-one/server/service";
import { getRoundTwoReadiness } from "@/modules/round-two/server/service";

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

  const [snapshot, r1Results, r2Readiness, judgingMatrix] = await Promise.all([
    getEventSnapshot(),
    getRoundOneResults(),
    getRoundTwoReadiness(),
    getAdminJudgingMatrix(),
  ]);

  return (
    <main className="bg-background flex min-h-screen items-center justify-center px-4 py-12">
      <EventControlCard
        initialSnapshot={snapshot}
        initialR1Results={r1Results}
        initialR2Readiness={r2Readiness}
        initialJudgingMatrix={judgingMatrix}
      />
    </main>
  );
}
