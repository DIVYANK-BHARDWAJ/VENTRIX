import { Badge } from "@/components/ui/badge";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Separator } from "@/components/ui/separator";
import { appConfig } from "@/config/app";

export default function HomePage() {
  return (
    <main className="bg-background flex min-h-screen flex-col items-center justify-center px-4 py-12">
      <Card className="w-full max-w-2xl">
        <CardHeader className="space-y-3">
          <div className="flex items-center justify-between gap-2">
            <Badge variant="secondary">v{appConfig.version}</Badge>
            <Badge variant="outline">Development Foundation</Badge>
          </div>
          <CardTitle className="text-3xl font-bold tracking-tight sm:text-4xl">
            {appConfig.name}
          </CardTitle>
          <CardDescription className="text-foreground text-base font-medium">
            {appConfig.tagline}
          </CardDescription>
        </CardHeader>
        <Separator />
        <CardContent className="space-y-4 pt-6">
          <p className="text-muted-foreground text-sm sm:text-base">
            Powering the{" "}
            <span className="text-foreground font-semibold">
              {appConfig.eventName}
            </span>{" "}
            competition.
          </p>
          <p className="text-muted-foreground text-xs sm:text-sm">
            This is a temporary development landing page confirming the{" "}
            {appConfig.name} application scaffold, design system, and modular
            monolith boundaries. Competition workflows will be enabled in
            subsequent phases.
          </p>
        </CardContent>
      </Card>
    </main>
  );
}
