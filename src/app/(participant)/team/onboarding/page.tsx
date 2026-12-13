import { redirect } from "next/navigation";
import {
  VentrixPanel,
  VentrixStatus,
  VentrixWarningBanner,
} from "@/components/ventrix";
import { VentrixShell } from "@/components/ventrix/shell";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { OnboardingForm } from "@/modules/teams/components/onboarding-form";
import { getParticipantOnboardingState } from "@/modules/teams/server/onboarding";
import { getOnboardingRedirectTarget } from "@/modules/teams/utils/errors";

export const instant = false;

export default async function TeamOnboardingPage() {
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
  const redirectTarget = getOnboardingRedirectTarget("/team/onboarding", state);
  if (redirectTarget) {
    redirect(redirectTarget);
  }

  if (state.inconsistent) {
    return (
      <VentrixShell
        phaseLabel="ONBOARDING"
        identityLabel={ctx.email ?? "PARTICIPANT"}
      >
        <div className="mx-auto max-w-lg py-12">
          <VentrixPanel
            title="Account State Requires Attention"
            subtitle="Your team assignment is partially populated and cannot be self-corrected."
            accentTop
            action={<VentrixStatus label="LOCKED" tone="warning" />}
          >
            <VentrixWarningBanner
              title="Administrative Reset Required"
              message="Please contact an Equity Wars administrator to reset your team slot before continuing."
            />
          </VentrixPanel>
        </div>
      </VentrixShell>
    );
  }

  return (
    <VentrixShell
      phaseLabel="TEAM ONBOARDING"
      identityLabel={ctx.email ?? "PARTICIPANT"}
    >
      <div className="mx-auto flex max-w-2xl justify-center py-8">
        <OnboardingForm />
      </div>
    </VentrixShell>
  );
}
