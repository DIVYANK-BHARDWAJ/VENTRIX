import Link from "next/link";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { appConfig } from "@/config/app";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import { logoutAction } from "@/modules/teams/server/actions";
import type { ParticipantShellData } from "@/modules/teams/types";

export function ParticipantShell({
  data,
  children,
}: Readonly<{
  data: ParticipantShellData;
  children: React.ReactNode;
}>) {
  return (
    <div className="bg-background flex min-h-screen flex-col">
      <header className="border-b">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-4 px-4 py-3">
          <div className="flex items-center gap-3">
            <span className="text-lg font-bold tracking-tight">
              {appConfig.name}
            </span>
            <Badge variant="outline">{appConfig.eventName}</Badge>
            <Badge variant="secondary">
              Phase: {getPhaseLabel(data.currentPhase)}
            </Badge>
          </div>

          <nav
            aria-label="Participant navigation"
            className="flex items-center gap-2"
          >
            <Link
              href="/team"
              className="bg-accent text-accent-foreground rounded-md px-3 py-1.5 text-sm font-medium"
            >
              Overview
            </Link>
            <Link
              href="/team/gauntlet"
              className="hover:bg-accent rounded-md px-3 py-1.5 text-sm font-medium"
            >
              The Genesis (R1)
            </Link>
            <Link
              href="/team/build"
              className="hover:bg-accent rounded-md px-3 py-1.5 text-sm font-medium"
            >
              Build &amp; Value (R2)
            </Link>
            <Link
              href="/team/arena"
              className="hover:bg-accent rounded-md px-3 py-1.5 text-sm font-medium"
            >
              Equity Arena (R3)
            </Link>
            <span
              aria-disabled="true"
              className="text-muted-foreground cursor-not-allowed rounded-md px-3 py-1.5 text-sm"
            >
              Leaderboard (Soon)
            </span>
          </nav>

          <div className="flex items-center gap-2">
            <span className="text-sm font-medium">{data.teamName}</span>
            <Badge>{data.teamRole}</Badge>
            <form action={logoutAction}>
              <Button type="submit" variant="outline" size="sm">
                Log out
              </Button>
            </form>
          </div>
        </div>
      </header>
      <main className="mx-auto w-full max-w-6xl flex-1 px-4 py-8">
        {children}
      </main>
    </div>
  );
}
