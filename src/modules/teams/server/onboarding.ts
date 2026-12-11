import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { ForbiddenError, type AuthContext } from "@/modules/auth/types";
import { getEventSnapshot } from "@/modules/event-state/server/service";
import type {
  OnboardingState,
  ParticipantShellData,
} from "@/modules/teams/types";
import { evaluateOnboardingState } from "@/modules/teams/utils/errors";

export function getParticipantOnboardingState(
  ctx: AuthContext
): OnboardingState {
  return evaluateOnboardingState(ctx.profile);
}

export async function getParticipantShellData(
  ctx: AuthContext
): Promise<ParticipantShellData> {
  const state = evaluateOnboardingState(ctx.profile);
  if (!state.onboarded || !state.teamId || !state.teamRole) {
    throw new ForbiddenError("Participant has not completed team onboarding");
  }

  const supabase = await createServerSupabaseClient();
  const [teamRes, snapshot] = await Promise.all([
    supabase
      .from("teams")
      .select("id, name, domain, status")
      .eq("id", state.teamId)
      .single(),
    getEventSnapshot(),
  ]);

  if (teamRes.error || !teamRes.data) {
    throw new ForbiddenError("Assigned team record could not be loaded");
  }

  return {
    userEmail: ctx.email,
    fullName: ctx.profile.fullName,
    systemRole: ctx.profile.systemRole,
    teamId: teamRes.data.id,
    teamName: teamRes.data.name,
    domain: teamRes.data.domain,
    teamStatus: teamRes.data.status,
    teamRole: state.teamRole,
    currentPhase: snapshot.phase,
  };
}
