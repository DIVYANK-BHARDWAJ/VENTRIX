import { Badge } from "@/components/ui/badge";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Separator } from "@/components/ui/separator";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import type { ParticipantShellData } from "@/modules/teams/types";

export function TeamOverview({
  data,
}: Readonly<{ data: ParticipantShellData }>) {
  return (
    <Card>
      <CardHeader className="space-y-2">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <Badge variant="secondary">Onboarding: JOINED</Badge>
          <Badge variant="outline">System Role: {data.systemRole}</Badge>
        </div>
        <CardTitle className="text-2xl font-bold">{data.teamName}</CardTitle>
        <CardDescription>
          Authenticated participant workspace for{" "}
          {data.userEmail ?? "team member"}.
        </CardDescription>
      </CardHeader>
      <Separator />
      <CardContent className="grid gap-4 pt-6 sm:grid-cols-2 lg:grid-cols-4">
        <div className="rounded-lg border p-4">
          <p className="text-muted-foreground text-xs uppercase">
            Problem Domain
          </p>
          <p className="mt-1 text-base font-semibold">{data.domain}</p>
        </div>
        <div className="rounded-lg border p-4">
          <p className="text-muted-foreground text-xs uppercase">
            Executive Role
          </p>
          <p className="mt-1 text-base font-semibold">{data.teamRole}</p>
        </div>
        <div className="rounded-lg border p-4">
          <p className="text-muted-foreground text-xs uppercase">
            Competition Status
          </p>
          <p className="mt-1 text-base font-semibold">{data.teamStatus}</p>
        </div>
        <div className="rounded-lg border p-4">
          <p className="text-muted-foreground text-xs uppercase">
            Current Phase
          </p>
          <p className="mt-1 text-base font-semibold">
            {getPhaseLabel(data.currentPhase)}
          </p>
        </div>
      </CardContent>
    </Card>
  );
}
