import Link from "next/link";
import { redirect } from "next/navigation";
import { ArrowRight, ClipboardCheck, Gavel } from "lucide-react";
import { Button } from "@/components/ui/button";
import {
  VentrixMetric,
  VentrixPanel,
  VentrixStatus,
} from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { getEventSnapshot } from "@/modules/event-state/server/service";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import { logoutAction } from "@/modules/teams/server/actions";

export const instant = false;

export default async function JudgePortalPage() {
  let ctx;
  try {
    ctx = await requireSystemRole("JUDGE");
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="JUDGE" />;
    }
    throw error;
  }

  const snapshot = await getEventSnapshot();

  const navItems: VentrixNavItem[] = [
    { href: "/judge", label: "Judge Home", active: true },
    { href: "/judge/round-2", label: "Round 2 Judging" },
    { href: "/judge/round-3", label: "Round 3 Judging" },
    { href: "/leaderboard", label: "Leaderboard" },
  ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${getPhaseLabel(snapshot.phase)}`}
      identityLabel={ctx.email ?? ctx.userId}
      rightSlot={
        <div className="flex items-center gap-2">
          <VentrixStatus label={ctx.profile.systemRole} tone="strategic" />
          <form action={logoutAction}>
            <Button
              type="submit"
              variant="outline"
              size="sm"
              className="border-border bg-surface-2 hover:bg-surface-3 h-7 text-xs"
            >
              Log out
            </Button>
          </form>
        </div>
      }
    >
      <div className="space-y-6">
        <VentrixPanel
          title="Judge Portal"
          subtitle={`Authenticated as ${ctx.email ?? ctx.userId} (${ctx.profile.systemRole})`}
          accentTop
          action={
            <VentrixStatus
              label={`Phase: ${getPhaseLabel(snapshot.phase)}`}
              tone="accent"
            />
          }
        >
          <div className="grid gap-4 md:grid-cols-2">
            <Link
              href="/judge/round-2"
              className="border-border bg-surface-2 hover:border-primary/50 group flex flex-col justify-between rounded-lg border p-5 transition-colors"
            >
              <div className="space-y-2">
                <div className="flex items-center justify-between">
                  <VentrixStatus
                    label="ROUND 2 // BUILD & VALUE"
                    tone="strategic"
                  />
                  <ClipboardCheck className="text-primary h-4 w-4" />
                </div>
                <h2 className="text-foreground text-base font-semibold">
                  Open Round 2 Judging (/judge/round-2)
                </h2>
                <p className="text-muted-foreground text-xs leading-relaxed">
                  Evaluate Round 2 READY startups independently on the 30-point
                  rubric (Prototype, Execution, Business, Finance, Pitch).
                </p>
              </div>
              <span className="text-primary mt-4 inline-flex items-center gap-1.5 font-mono text-xs font-semibold">
                Enter R2 Rubric
                <ArrowRight className="h-3.5 w-3.5 transition-transform group-hover:translate-x-0.5" />
              </span>
            </Link>

            <Link
              href="/judge/round-3"
              className="border-border bg-surface-2 hover:border-primary/50 group flex flex-col justify-between rounded-lg border p-5 transition-colors"
            >
              <div className="space-y-2">
                <div className="flex items-center justify-between">
                  <VentrixStatus
                    label="ROUND 3 // EQUITY ARENA"
                    tone="positive"
                  />
                  <Gavel className="text-positive h-4 w-4" />
                </div>
                <h2 className="text-foreground text-base font-semibold">
                  Open Round 3 Judging (/judge/round-3)
                </h2>
                <p className="text-muted-foreground text-xs leading-relaxed">
                  Score live finalist pitches, operational performance, and
                  anonymized investor dossiers without exposure to live EC bid
                  volumes.
                </p>
              </div>
              <span className="text-primary mt-4 inline-flex items-center gap-1.5 font-mono text-xs font-semibold">
                Enter R3 Rubric
                <ArrowRight className="h-3.5 w-3.5 transition-transform group-hover:translate-x-0.5" />
              </span>
            </Link>
          </div>
        </VentrixPanel>

        <div className="grid gap-3 sm:grid-cols-3">
          <VentrixMetric
            label="Judge Independence"
            value="BLIND"
            subtext="Other judges' scores hidden"
            tone="accent"
          />
          <VentrixMetric
            label="Round 2 Ceiling"
            value="30.00"
            subtext="5-axis weighted rubric"
          />
          <VentrixMetric
            label="Arena Isolation"
            value="ACTIVE"
            subtext="Live EC bids hidden"
            tone="positive"
          />
        </div>
      </div>
    </VentrixShell>
  );
}
