import { redirect } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { ForbiddenView } from "@/modules/auth/components/forbidden-view";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import { getEventSnapshot } from "@/modules/event-state/server/service";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";

export const instant = false;

export default async function JudgePlaceholderPage() {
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

  return (
    <main className="bg-background flex min-h-screen items-center justify-center px-4 py-12">
      <Card className="w-full max-w-lg">
        <CardHeader className="space-y-2">
          <Badge variant="secondary" className="w-fit">
            Phase: {getPhaseLabel(snapshot.phase)}
          </Badge>
          <CardTitle>Judge Portal (Placeholder)</CardTitle>
          <CardDescription>
            Authenticated as {ctx.email ?? ctx.userId} ({ctx.profile.systemRole}
            )
          </CardDescription>
        </CardHeader>
        <CardContent className="text-muted-foreground text-sm">
          Digital evaluation rubrics and Investor Dossiers will be implemented
          in Phase 10.
        </CardContent>
      </Card>
    </main>
  );
}
