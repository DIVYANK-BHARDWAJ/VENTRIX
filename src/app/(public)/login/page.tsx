import Link from "next/link";
import { redirect } from "next/navigation";
import { ArrowLeft, ShieldCheck } from "lucide-react";
import { VentrixStatus, VentrixWordmark } from "@/components/ventrix";
import { appConfig } from "@/config/app";
import { LoginForm } from "@/modules/auth/components/login-form";
import { requireUser } from "@/modules/auth/server/guards";
import { UnauthenticatedError } from "@/modules/auth/types";

export const instant = false;

export default async function LoginPage() {
  try {
    const ctx = await requireUser();
    if (ctx.profile.systemRole === "ADMIN") {
      redirect("/admin");
    }
    if (ctx.profile.systemRole === "JUDGE") {
      redirect("/judge");
    }
    if (ctx.profile.teamId && ctx.profile.teamRole) {
      redirect("/team");
    }
    redirect("/join");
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
            <VentrixStatus
              label="STAFF LOGIN // ADMIN & JUDGE"
              tone="strategic"
            />
          </div>
          <div className="flex items-center gap-4">
            <Link
              href="/join"
              className="text-primary font-mono text-xs font-semibold hover:underline"
            >
              Join as Participant
            </Link>
            <Link
              href="/"
              className="text-muted-foreground hover:text-foreground inline-flex items-center gap-1.5 text-xs font-medium transition-colors"
            >
              <ArrowLeft className="h-3.5 w-3.5" />
              Exchange Overview
            </Link>
          </div>
        </div>
      </header>

      <main className="mx-auto flex w-full max-w-6xl flex-1 items-center justify-center px-4 py-12 sm:px-6">
        <div className="grid w-full max-w-4xl gap-8 lg:grid-cols-12 lg:items-center">
          <div className="hidden space-y-5 lg:col-span-5 lg:block">
            <VentrixStatus
              label={`${appConfig.eventName} // ACCESS`}
              tone="neutral"
            />
            <h1 className="text-foreground text-3xl font-semibold tracking-tight">
              Authenticate to enter the live exchange.
            </h1>
            <p className="text-muted-foreground text-sm leading-relaxed">
              Your session routes directly to your assigned operational
              surface—Judge Panel or Admin Control Tower—enforced by PostgreSQL
              Row-Level Security.
            </p>
            <div className="border-border bg-surface-1/80 space-y-2 rounded-lg border p-4 text-xs">
              <div className="text-foreground flex items-center gap-2 font-semibold">
                <ShieldCheck className="text-primary h-4 w-4" />
                Zero-Trust Session Boundary
              </div>
              <p className="text-muted-foreground leading-relaxed">
                System roles and operational permissions are resolved
                server-side from verified authentication tokens.
              </p>
            </div>
          </div>

          <div className="flex justify-center lg:col-span-7">
            <LoginForm />
          </div>
        </div>
      </main>
    </div>
  );
}
