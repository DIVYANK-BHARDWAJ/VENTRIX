import { redirect } from "next/navigation";
import { Button } from "@/components/ui/button";
import { VentrixStatus } from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { JudgeRoundTwoWorkspace } from "@/modules/judging/components/judge-round-two-workspace";
import { getJudgeRoundTwoWorkspace } from "@/modules/judging/server/service";
import { logoutAction } from "@/modules/teams/server/actions";

export const instant = false;

export default async function JudgeRoundTwoPage() {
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

  const workspace = await getJudgeRoundTwoWorkspace();

  const navItems: VentrixNavItem[] = [
    { href: "/judge", label: "Judge Home" },
    { href: "/judge/round-2", label: "Round 2 Judging", active: true },
    { href: "/judge/round-3", label: "Round 3 Judging" },
    { href: "/leaderboard", label: "Leaderboard" },
  ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${workspace.phase}`}
      identityLabel={ctx.email ?? ctx.userId}
      rightSlot={
        <div className="flex items-center gap-2">
          <VentrixStatus label="JUDGE // R2" tone="strategic" />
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
      <JudgeRoundTwoWorkspace initialWorkspace={workspace} />
    </VentrixShell>
  );
}
