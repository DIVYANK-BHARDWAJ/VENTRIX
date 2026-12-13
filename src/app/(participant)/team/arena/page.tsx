import { redirect } from "next/navigation";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { LiveArenaWorkspace } from "@/modules/round-three/components/live-arena-workspace";
import { getArenaSnapshot } from "@/modules/round-three/server/service";
import { ParticipantShell } from "@/modules/teams/components/participant-shell";
import {
  getParticipantOnboardingState,
  getParticipantShellData,
} from "@/modules/teams/server/onboarding";
import { getOnboardingRedirectTarget } from "@/modules/teams/utils/errors";
import {
  getMyRoundThreeOffers,
  getMyRoundThreeWallet,
} from "@/modules/trading/server/service";

export const instant = false;

export default async function TeamArenaPage() {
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

  const [shellData, arena, wallet, offers] = await Promise.all([
    getParticipantShellData(ctx),
    getArenaSnapshot(),
    getMyRoundThreeWallet(),
    getMyRoundThreeOffers(),
  ]);

  return (
    <ParticipantShell data={shellData} activeHref="/team/arena">
      <LiveArenaWorkspace
        initialArena={arena}
        initialWallet={wallet}
        initialOffers={offers}
        teamRole={shellData.teamRole}
      />
    </ParticipantShell>
  );
}
