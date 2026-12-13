import { Button } from "@/components/ui/button";
import { VentrixStatus } from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import { logoutAction } from "@/modules/teams/server/actions";
import type { ParticipantShellData } from "@/modules/teams/types";

const R2_OR_LATER = new Set([
  "R2_BUILD",
  "R2_JUDGING",
  "R3_ARENA_LIVE",
  "R3_MARKET_FROZEN",
  "RESULTS_PUBLISHED",
]);

const R3_OR_LATER = new Set([
  "R3_ARENA_LIVE",
  "R3_MARKET_FROZEN",
  "RESULTS_PUBLISHED",
]);

export function ParticipantShell({
  data,
  activeHref = "/team",
  children,
}: Readonly<{
  data: ParticipantShellData;
  activeHref?: string;
  children: React.ReactNode;
}>) {
  const r1Available = data.currentPhase !== "LOBBY";
  const r2Available = R2_OR_LATER.has(data.currentPhase);
  const r3Available = R3_OR_LATER.has(data.currentPhase);

  const navItems: VentrixNavItem[] = [
    { href: "/team", label: "Team Dashboard", active: activeHref === "/team" },
    {
      href: "/team/gauntlet",
      label: "Founder’s Gauntlet",
      active: activeHref === "/team/gauntlet",
      disabled: !r1Available && activeHref !== "/team/gauntlet",
      disabledReason: "Opens when Round 1 starts",
    },
    {
      href: "/team/build",
      label: "Build & Value",
      active: activeHref === "/team/build",
      disabled: !r2Available && activeHref !== "/team/build",
      disabledReason: "Opens in Round 2",
    },
    {
      href: "/team/arena",
      label: "Equity Arena",
      active: activeHref === "/team/arena",
      disabled: !r3Available && activeHref !== "/team/arena",
      disabledReason: "Opens in Round 3",
    },
    {
      href: "/leaderboard",
      label: "Leaderboard",
      active: activeHref === "/leaderboard",
    },
  ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${getPhaseLabel(data.currentPhase)}`}
      identityLabel={data.teamName}
      rightSlot={
        <div className="flex items-center gap-2">
          <VentrixStatus label={data.teamRole} tone="accent" />
          <form action={logoutAction}>
            <Button
              type="submit"
              variant="outline"
              size="sm"
              className="border-border bg-surface-2 hover:border-border-strong hover:bg-surface-3 h-7 text-xs"
            >
              Log out
            </Button>
          </form>
        </div>
      }
    >
      {children}
    </VentrixShell>
  );
}
