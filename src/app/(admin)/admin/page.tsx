import { redirect } from "next/navigation";
import { Button } from "@/components/ui/button";
import { VentrixStatus } from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { AdminControlTower } from "@/modules/admin/components/admin-control-tower";
import { getAdminControlTowerSnapshot } from "@/modules/admin/server/service";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import {
  getFinalLeaderboard,
  getJudgeRoundThreeWorkspace,
} from "@/modules/leaderboard/server/service";
import { logoutAction } from "@/modules/teams/server/actions";

export const instant = false;

export default async function AdminControlPage() {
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

  const [snapshot, leaderboard, r3Workspace] = await Promise.all([
    getAdminControlTowerSnapshot(),
    getFinalLeaderboard(),
    getJudgeRoundThreeWorkspace(),
  ]);

  const navItems: VentrixNavItem[] = [
    { href: "/admin", label: "Overview", active: true },
    { href: "/admin/teams", label: "Teams & Participants" },
    { href: "/admin/staff", label: "Staff & Access" },
    { href: "/judge/round-3", label: "R3 Judging" },
    { href: "/leaderboard", label: "Leaderboard" },
  ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${snapshot.phaseStatus.phase}`}
      identityLabel={ctx.email ?? "ADMIN"}
      rightSlot={
        <div className="flex items-center gap-2">
          <VentrixStatus label="ADMIN // COMMAND" tone="negative" />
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
      <AdminControlTower
        initialSnapshot={snapshot}
        initialResultsFinalized={leaderboard.finalized}
        initialFinalistBands={r3Workspace.finalists}
      />
    </VentrixShell>
  );
}
