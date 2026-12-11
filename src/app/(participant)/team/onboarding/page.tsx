import { redirect } from "next/navigation";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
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
      redirect("/login");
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
      <main className="bg-background flex min-h-screen items-center justify-center px-4 py-12">
        <Card className="w-full max-w-md">
          <CardHeader>
            <CardTitle>Account State Requires Attention</CardTitle>
            <CardDescription>
              Your team assignment is partially populated and cannot be
              self-corrected.
            </CardDescription>
          </CardHeader>
          <CardContent className="text-muted-foreground text-sm">
            Please contact an Equity Wars administrator to reset your team slot
            before continuing.
          </CardContent>
        </Card>
      </main>
    );
  }

  return (
    <main className="bg-background flex min-h-screen items-center justify-center px-4 py-12">
      <OnboardingForm />
    </main>
  );
}
