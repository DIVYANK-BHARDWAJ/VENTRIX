import { redirect } from "next/navigation";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { getRoundTwoResults } from "@/modules/judging/server/service";
import { BuildWorkspace } from "@/modules/round-two/components/build-workspace";
import { getMyRoundTwoStartup } from "@/modules/round-two/server/service";
import { ParticipantShell } from "@/modules/teams/components/participant-shell";
import {
  getParticipantOnboardingState,
  getParticipantShellData,
} from "@/modules/teams/server/onboarding";
import { getOnboardingRedirectTarget } from "@/modules/teams/utils/errors";

export const instant = false;

export default async function TeamBuildPage() {
  let ctx;
  try {
    ctx = await requireSystemRole("PARTICIPANT");
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/join");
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

  const [shellData, r2State, r2Results] = await Promise.all([
    getParticipantShellData(ctx),
    getMyRoundTwoStartup(),
    getRoundTwoResults(),
  ]);

  return (
    <ParticipantShell data={shellData} activeHref="/team/build">
      <BuildWorkspace initialState={r2State} initialResults={r2Results} />
    </ParticipantShell>
  );
}
