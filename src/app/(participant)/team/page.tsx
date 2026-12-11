import { redirect } from "next/navigation";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { ParticipantShell } from "@/modules/teams/components/participant-shell";
import { TeamOverview } from "@/modules/teams/components/team-overview";
import {
  getParticipantOnboardingState,
  getParticipantShellData,
} from "@/modules/teams/server/onboarding";
import { getOnboardingRedirectTarget } from "@/modules/teams/utils/errors";

export const instant = false;

export default async function TeamOverviewPage() {
  let ctx;
  try {
    ctx = await requireSystemRole("PARTICIPANT");
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="PARTICIPANT" />;
    }
    throw error;
  }

  const state = getParticipantOnboardingState(ctx);
  const redirectTarget = getOnboardingRedirectTarget("/team", state);
  if (redirectTarget) {
    redirect(redirectTarget);
  }

  const shellData = await getParticipantShellData(ctx);

  return (
    <ParticipantShell data={shellData}>
      <TeamOverview data={shellData} />
    </ParticipantShell>
  );
}
