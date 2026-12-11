"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Separator } from "@/components/ui/separator";
import { appConfig } from "@/config/app";
import { TEAM_ROLES, type TeamRole } from "@/modules/auth/types";
import {
  checkTeamAvailabilityAction,
  joinTeamAction,
} from "@/modules/teams/server/actions";
import type { TeamAvailabilityResult } from "@/modules/teams/types";

export function OnboardingForm() {
  const router = useRouter();
  const [teamCode, setTeamCode] = useState("");
  const [selectedRole, setSelectedRole] = useState<TeamRole | null>(null);
  const [availability, setAvailability] =
    useState<TeamAvailabilityResult | null>(null);
  const [checking, setChecking] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleCheckTeam() {
    setError(null);
    setAvailability(null);
    setChecking(true);
    try {
      const res = await checkTeamAvailabilityAction(teamCode);
      if (!res.ok) {
        setError(res.message);
        return;
      }
      setAvailability(res.data);
      if (selectedRole && res.data.roles[selectedRole] === "TAKEN") {
        setSelectedRole(null);
      }
    } finally {
      setChecking(false);
    }
  }

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);

    if (!selectedRole) {
      setError("Select an available executive role (CEO, CTO, CFO, or CMO).");
      return;
    }

    setSubmitting(true);
    try {
      const res = await joinTeamAction({
        teamCode,
        teamRole: selectedRole,
      });

      if (!res.ok) {
        setError(res.message);
        return;
      }

      router.refresh();
      router.push("/team");
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <Card className="w-full max-w-xl">
      <CardHeader className="space-y-2">
        <div className="flex items-center justify-between gap-2">
          <Badge variant="secondary">{appConfig.name}</Badge>
          <Badge variant="outline">Status: NOT_JOINED</Badge>
        </div>
        <CardTitle className="text-2xl font-bold">
          Team Onboarding — {appConfig.eventName}
        </CardTitle>
        <CardDescription>
          Enter your official team code and claim one unique executive role to
          enter the competition workspace.
        </CardDescription>
      </CardHeader>
      <Separator />
      <CardContent className="pt-6">
        <form onSubmit={handleSubmit} className="space-y-6">
          <div className="space-y-2">
            <label htmlFor="teamCode" className="text-sm font-medium">
              Team Code
            </label>
            <div className="flex gap-2">
              <Input
                id="teamCode"
                name="teamCode"
                type="text"
                required
                value={teamCode}
                onChange={(e) => {
                  setTeamCode(e.target.value);
                  setAvailability(null);
                }}
                placeholder="e.g. ALPHA7"
                autoComplete="off"
              />
              <Button
                type="button"
                variant="outline"
                onClick={handleCheckTeam}
                disabled={checking || teamCode.trim().length < 2}
              >
                {checking ? "Checking..." : "Check Team"}
              </Button>
            </div>
          </div>

          {availability ? (
            <div className="bg-muted/40 rounded-lg border p-4">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="text-sm font-semibold">{availability.teamName}</p>
                <Badge variant="secondary">{availability.domain}</Badge>
              </div>
              <p className="text-muted-foreground mt-1 text-xs">
                Live slot availability (member identities remain private).
              </p>
            </div>
          ) : null}

          <div className="space-y-2">
            <span className="text-sm font-medium">Executive Role</span>
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
              {TEAM_ROLES.map((role) => {
                const status = availability?.roles[role];
                const isTaken = status === "TAKEN";
                const isSelected = selectedRole === role;

                return (
                  <Button
                    key={role}
                    type="button"
                    variant={isSelected ? "default" : "outline"}
                    disabled={isTaken}
                    aria-pressed={isSelected}
                    onClick={() => setSelectedRole(role)}
                    className="flex h-auto flex-col gap-1 py-3"
                  >
                    <span className="font-bold">{role}</span>
                    {status ? (
                      <span className="text-[11px] opacity-80">{status}</span>
                    ) : null}
                  </Button>
                );
              })}
            </div>
          </div>

          {error ? (
            <p role="alert" className="text-destructive text-sm font-medium">
              {error}
            </p>
          ) : null}

          <Button
            type="submit"
            className="w-full"
            disabled={submitting || !selectedRole || teamCode.trim().length < 2}
          >
            {submitting ? "Joining Team..." : "Join Team"}
          </Button>
        </form>
      </CardContent>
    </Card>
  );
}
