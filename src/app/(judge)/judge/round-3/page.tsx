import { redirect } from "next/navigation";
import { Button } from "@/components/ui/button";
import { VentrixStatus } from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { JudgeRoundThreeWorkspaceView } from "@/modules/leaderboard/components/judge-round-three-workspace";
import { getJudgeRoundThreeWorkspace } from "@/modules/leaderboard/server/service";
import { logoutAction } from "@/modules/teams/server/actions";

export const instant = false;

export default async function JudgeRoundThreePage() {
  let ctx;
  try {
    ctx = await requireSystemRole(["JUDGE", "ADMIN"]);
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      redirect("/login");
    }
    if (error instanceof ForbiddenError) {
      return <ForbiddenView requiredRole="JUDGE" />;
    }
    throw error;
  }

  const workspace = await getJudgeRoundThreeWorkspace();

  const navItems: VentrixNavItem[] =
    ctx.profile.systemRole === "ADMIN"
      ? [
          { href: "/admin", label: "Overview" },
          { href: "/admin/teams", label: "Teams & Participants" },
          { href: "/admin/staff", label: "Staff & Access" },
          { href: "/judge/round-3", label: "Round 3 Judging", active: true },
          { href: "/leaderboard", label: "Leaderboard" },
        ]
      : [
          { href: "/judge", label: "Judge Home" },
          { href: "/judge/round-2", label: "Round 2 Judging" },
          { href: "/judge/round-3", label: "Round 3 Judging", active: true },
          { href: "/leaderboard", label: "Leaderboard" },
        ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${workspace.phase}`}
      identityLabel={ctx.email ?? ctx.userId}
      rightSlot={
        <div className="flex items-center gap-2">
          <VentrixStatus label="JUDGE // R3" tone="positive" />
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
      <JudgeRoundThreeWorkspaceView initialWorkspace={workspace} />
    </VentrixShell>
  );
}
