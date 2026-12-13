import { redirect } from "next/navigation";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { GauntletWorkspace } from "@/modules/round-one/components/gauntlet-workspace";
import {
  getMyTurnView,
  getR1TeamVitals,
  getR1TurnDebrief,
  getRoundOneResults,
} from "@/modules/round-one/server/service";
import { ParticipantShell } from "@/modules/teams/components/participant-shell";
import {
  getParticipantOnboardingState,
  getParticipantShellData,
} from "@/modules/teams/server/onboarding";
import { getOnboardingRedirectTarget } from "@/modules/teams/utils/errors";

export const instant = false;

export default async function TeamGauntletPage() {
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

  const [shellData, vitals, results] = await Promise.all([
    getParticipantShellData(ctx),
    getR1TeamVitals(),
    getRoundOneResults(),
  ]);

  const activeTurn =
    vitals.phase === "R1_ACTIVE" && vitals.currentTurn >= 1
      ? vitals.currentTurn
      : null;

  const [turnView, debrief] = activeTurn
    ? await Promise.all([
        getMyTurnView(activeTurn),
        getR1TurnDebrief(activeTurn),
      ])
    : [null, null];

  return (
    <ParticipantShell data={shellData} activeHref="/team/gauntlet">
      <GauntletWorkspace
        vitals={vitals}
        turnView={turnView}
        debrief={debrief}
        results={results}
      />
    </ParticipantShell>
  );
}
