import Link from "next/link";
import { redirect } from "next/navigation";
import { ArrowLeft, ShieldCheck } from "lucide-react";
import { VentrixStatus, VentrixWordmark } from "@/components/ventrix";
import { appConfig } from "@/config/app";
import { requireUser } from "@/modules/auth/server/guards";
import { UnauthenticatedError } from "@/modules/auth/types";
import { OnboardingForm } from "@/modules/teams/components/onboarding-form";
import { getParticipantOnboardingState } from "@/modules/teams/server/onboarding";

export const instant = false;

export default async function JoinTeamPage() {
  let initialName = "";

  try {
    const ctx = await requireUser();
    if (ctx.profile.systemRole === "ADMIN") {
      redirect("/admin");
    }
    if (ctx.profile.systemRole === "JUDGE") {
      redirect("/judge");
    }
    const onboarding = getParticipantOnboardingState(ctx);
    if (onboarding.onboarded) {
      redirect("/team");
    }
    initialName = ctx.profile.fullName ?? "";
  } catch (err) {
    if (!(err instanceof UnauthenticatedError)) {
      throw err;
    }
  }

  return (
    <div className="bg-background text-foreground ventrix-grid-bg flex min-h-screen flex-col">
      <header className="border-border/80 bg-background/90 border-b backdrop-blur-md">
        <div className="mx-auto flex h-14 max-w-6xl items-center justify-between px-4 sm:px-6">
          <div className="flex items-center gap-4">
            <VentrixWordmark compact />
            <VentrixStatus label="PARTICIPANT ENTRY" tone="accent" />
          </div>
          <div className="flex items-center gap-4">
            <Link
              href="/login"
              className="text-muted-foreground hover:text-foreground font-mono text-xs transition-colors"
            >
              Staff Login
            </Link>
            <Link
              href="/"
              className="text-muted-foreground hover:text-foreground inline-flex items-center gap-1.5 text-xs font-medium transition-colors"
            >
              <ArrowLeft className="h-3.5 w-3.5" />
              Overview
            </Link>
          </div>
        </div>
      </header>

      <main className="mx-auto flex w-full max-w-6xl flex-1 items-center justify-center px-4 py-10 sm:px-6">
        <div className="grid w-full max-w-5xl gap-8 lg:grid-cols-12 lg:items-center">
          <div className="hidden space-y-4 lg:col-span-4 lg:block">
            <VentrixStatus label={appConfig.eventName} tone="positive" />
            <h1 className="text-foreground text-3xl font-semibold tracking-tight">
              Create your team or join with a Team Code.
            </h1>
            <p className="text-muted-foreground text-sm leading-relaxed">
              No email or password required. The founder creates the team and
              receives a shareable Team Code as CEO; teammates join with that
              code as CTO, CFO, or CMO.
            </p>
            <div className="border-border bg-surface-1/80 space-y-2 rounded-lg border p-4 text-xs">
              <div className="text-foreground flex items-center gap-2 font-semibold">
                <ShieldCheck className="text-primary h-4 w-4" />
                One Executive Per Role
              </div>
              <p className="text-muted-foreground leading-relaxed">
                Each role can only be claimed once per team. Your session stays
                active across page refreshes.
              </p>
            </div>
          </div>

          <div className="lg:col-span-8">
            <OnboardingForm initialDisplayName={initialName} />
          </div>
        </div>
      </main>
    </div>
  );
}
