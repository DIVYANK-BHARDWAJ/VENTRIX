import { redirect } from "next/navigation";
import { Button } from "@/components/ui/button";
import { VentrixStatus } from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { getEventSnapshot } from "@/modules/event-state/server/service";
import { AdminTeamsWorkspace } from "@/modules/teams/components/admin-teams-workspace";
import { adminGetTeamsAndRostersSnapshot } from "@/modules/teams/server/admin-actions";
import { logoutAction } from "@/modules/teams/server/actions";

export const instant = false;

export default async function AdminTeamsPage() {
  let ctx;
  try {
    ctx = await requireSystemRole("ADMIN");
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="ADMIN" />;
    }
    throw error;
  }

  const [snapshot, eventSnapshot] = await Promise.all([
    adminGetTeamsAndRostersSnapshot(),
    getEventSnapshot(),
  ]);

  const navItems: VentrixNavItem[] = [
    { href: "/admin", label: "Overview" },
    { href: "/admin/teams", label: "Teams & Participants", active: true },
    { href: "/admin/staff", label: "Staff & Access" },
    { href: "/judge/round-3", label: "R3 Judging" },
    { href: "/leaderboard", label: "Leaderboard" },
  ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${eventSnapshot.phase}`}
      identityLabel={ctx.email ?? "ADMIN"}
      rightSlot={
        <div className="flex items-center gap-2">
          <VentrixStatus label="ADMIN // TEAMS" tone="accent" />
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
      <AdminTeamsWorkspace
        initialSnapshot={snapshot}
        currentPhase={eventSnapshot.phase}
      />
    </VentrixShell>
  );
}
