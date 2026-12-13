import Link from "next/link";
import {
  VentrixEmptyState,
  VentrixPanel,
  VentrixStatus,
} from "@/components/ventrix";
import { VentrixShell, type VentrixNavItem } from "@/components/ventrix/shell";
import { requireUser } from "@/modules/auth/server/guards";
import { UnauthenticatedError } from "@/modules/auth/types";
import { FinalLeaderboardView } from "@/modules/leaderboard/components/final-leaderboard-view";
import { getFinalLeaderboard } from "@/modules/leaderboard/server/service";

export const instant = false;

export default async function LeaderboardPage() {
  let homeHref = "/";
  let homeLabel = "Overview";
  try {
    const ctx = await requireUser();
    if (ctx.profile.systemRole === "ADMIN") {
      homeHref = "/admin";
      homeLabel = "Control Tower";
    } else if (ctx.profile.systemRole === "JUDGE") {
      homeHref = "/judge";
      homeLabel = "Judge Home";
    } else if (ctx.profile.teamId) {
      homeHref = "/team";
      homeLabel = "Team Dashboard";
    } else {
      homeHref = "/join";
      homeLabel = "Join Team";
    }
  } catch (error) {
    if (!(error instanceof UnauthenticatedError)) {
      throw error;
    }
  }

  let snapshot;
  try {
    snapshot = await getFinalLeaderboard();
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      const publicNav: VentrixNavItem[] = [
        { href: "/", label: "Overview" },
        { href: "/join", label: "Join as Participant" },
        { href: "/login", label: "Staff Login" },
        { href: "/leaderboard", label: "Leaderboard", active: true },
      ];
      return (
        <VentrixShell
          navItems={publicNav}
          phaseLabel="STANDINGS"
          identityLabel="EQUITY WARS"
        >
          <VentrixPanel
            title="Equity Wars Final Leaderboard"
            subtitle="Sign in or join your team to view live competition standings."
            accentTop
            action={<VentrixStatus label="AUTH REQUIRED" tone="warning" />}
          >
            <div className="space-y-4">
              <VentrixEmptyState
                title="Participant or Staff Session Required"
                description="Join your team with a Team Code or sign in as Staff to view the official standings."
              />
              <div className="flex flex-wrap gap-3">
                <Link
                  href="/join"
                  className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex items-center rounded-md px-4 py-2 text-xs font-semibold"
                >
                  Join as Participant (/join)
                </Link>
                <Link
                  href="/login"
                  className="border-border bg-surface-2 hover:bg-surface-3 inline-flex items-center rounded-md border px-4 py-2 text-xs font-medium"
                >
                  Staff Login (/login)
                </Link>
              </div>
            </div>
          </VentrixPanel>
        </VentrixShell>
      );
    }
    throw error;
  }

  const navItems: VentrixNavItem[] = [
    { href: homeHref, label: homeLabel },
    { href: "/leaderboard", label: "Leaderboard", active: true },
  ];

  return (
    <VentrixShell
      navItems={navItems}
      phaseLabel={`Phase: ${snapshot.phase}`}
      identityLabel="EQUITY WARS"
      rightSlot={
        <VentrixStatus
          label={snapshot.published ? "RESULTS PUBLISHED" : "PENDING"}
          tone={snapshot.published ? "positive" : "warning"}
        />
      }
    >
      <FinalLeaderboardView snapshot={snapshot} />
    </VentrixShell>
  );
}
