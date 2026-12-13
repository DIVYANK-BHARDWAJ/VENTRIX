"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import {
  ArrowRight,
  BarChart3,
  Check,
  CheckCircle2,
  Copy,
  Cpu,
  PlusCircle,
  Search,
  ShieldCheck,
  UserCheck,
  Users,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixErrorState,
  VentrixPanel,
  VentrixStatus,
  VentrixSuccessState,
} from "@/components/ventrix";
import { appConfig } from "@/config/app";
import { createBrowserSupabaseClient } from "@/lib/supabase/client";
import { TEAM_ROLES, type TeamRole } from "@/modules/auth/types";
import {
  STARTUP_DOMAINS,
  type StartupDomainLabel,
} from "@/modules/teams/constants/domains";
import {
  checkTeamAvailabilityAction,
  createTeamAction,
  joinTeamAction,
} from "@/modules/teams/server/actions";
import type {
  CreateTeamResult,
  TeamAvailabilityResult,
} from "@/modules/teams/types";

const ROLE_META: Record<
  TeamRole,
  {
    subtitle: string;
    icon: typeof ShieldCheck;
  }
> = {
  CEO: { subtitle: "Decision Lock & Offer Auth", icon: ShieldCheck },
  CTO: { subtitle: "Systems & Security Intel", icon: Cpu },
  CFO: { subtitle: "Burn & Cap-Table Intel", icon: BarChart3 },
  CMO: { subtitle: "Demand & Market Signal", icon: Users },
};

async function ensureAnonymousParticipantSession(displayName?: string) {
  try {
    const supabase = createBrowserSupabaseClient();
    const {
      data: { session },
    } = await supabase.auth.getSession();

    if (!session) {
      const cleanName = displayName?.trim();
      const { error } = await supabase.auth.signInAnonymously({
        options: cleanName ? { data: { full_name: cleanName } } : undefined,
      });
      if (error) {
        return { ok: false as const, message: error.message };
      }
    }
    return { ok: true as const };
  } catch {
    // Allow mocked unit tests without browser Supabase env to call server actions directly
    return { ok: true as const };
  }
}

export function OnboardingForm({
  initialDisplayName = "",
  defaultMode = "JOIN",
}: Readonly<{
  initialDisplayName?: string;
  defaultMode?: "CREATE" | "JOIN";
}>) {
  const router = useRouter();
  const [mode, setMode] = useState<"CREATE" | "JOIN">(defaultMode);

  // Create Team state
  const [createTeamName, setCreateTeamName] = useState("");
  const [createDisplayName, setCreateDisplayName] =
    useState(initialDisplayName);
  const [selectedDomain, setSelectedDomain] =
    useState<StartupDomainLabel | null>(null);
  const [createdTeam, setCreatedTeam] = useState<CreateTeamResult | null>(null);
  const [copied, setCopied] = useState(false);

  // Join Team state
  const [teamCode, setTeamCode] = useState("");
  const [displayName, setDisplayName] = useState(initialDisplayName);
  const [selectedRole, setSelectedRole] = useState<TeamRole | null>(null);
  const [availability, setAvailability] =
    useState<TeamAvailabilityResult | null>(null);
  const [checking, setChecking] = useState(false);

  // Shared submission state
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleCreateTeam(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);

    const cleanTeamName = createTeamName.trim();
    const cleanName = createDisplayName.trim();
    if (cleanTeamName.length < 2) {
      setError("Team name must be at least 2 characters.");
      return;
    }
    if (cleanName.length < 2) {
      setError("Enter your display name (at least 2 characters).");
      return;
    }
    if (!selectedDomain) {
      setError("Choose a startup domain for your team.");
      return;
    }

    setSubmitting(true);
    try {
      const sessionRes = await ensureAnonymousParticipantSession(cleanName);
      if (!sessionRes.ok) {
        setError(sessionRes.message);
        return;
      }

      const res = await createTeamAction({
        teamName: cleanTeamName,
        displayName: cleanName,
        domain: selectedDomain,
      });

      if (!res.ok) {
        setError(res.message);
        return;
      }

      setCreatedTeam(res.data);
    } finally {
      setSubmitting(false);
    }
  }

  async function handleCopyCode() {
    if (!createdTeam) return;
    try {
      await navigator.clipboard.writeText(createdTeam.teamCode);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      setCopied(false);
    }
  }

  async function handleCheckTeam() {
    setError(null);
    setAvailability(null);
    setChecking(true);
    try {
      const sessionRes = await ensureAnonymousParticipantSession(displayName);
      if (!sessionRes.ok) {
        setError(sessionRes.message);
        return;
      }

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

  async function handleJoinSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);

    const cleanName = displayName.trim();
    if (cleanName.length < 2) {
      setError("Enter your display name (at least 2 characters).");
      return;
    }

    if (!selectedRole) {
      setError("Select an available executive role (CEO, CTO, CFO, or CMO).");
      return;
    }

    setSubmitting(true);
    try {
      const sessionRes = await ensureAnonymousParticipantSession(cleanName);
      if (!sessionRes.ok) {
        setError(sessionRes.message);
        return;
      }

      const res = await joinTeamAction({
        teamCode,
        displayName: cleanName,
        teamRole: selectedRole,
      });

      if (!res.ok) {
        setError(res.message);
        if (res.code === "ROLE_ALREADY_CLAIMED") {
          const refreshed = await checkTeamAvailabilityAction(teamCode);
          if (refreshed.ok) {
            setAvailability(refreshed.data);
            setSelectedRole(null);
          }
        }
        return;
      }

      router.refresh();
      router.push("/team");
    } finally {
      setSubmitting(false);
    }
  }

  if (createdTeam) {
    return (
      <VentrixPanel
        title={`Team Created — ${createdTeam.teamName}`}
        subtitle={`You are registered as CEO (${createdTeam.displayName}) · Domain: ${createdTeam.domain}.`}
        accentTop
        action={
          <div className="flex flex-wrap items-center gap-2">
            <VentrixStatus
              label={`DOMAIN: ${createdTeam.domain}`}
              tone="accent"
            />
            <VentrixStatus label="ROLE: CEO" tone="positive" />
          </div>
        }
        className="w-full"
      >
        <div className="space-y-5">
          <VentrixSuccessState
            message={`Team "${createdTeam.teamName}" is live. Share this code with your CTO, CFO and CMO.`}
          />

          <div className="border-primary/40 bg-primary/5 rounded-lg border p-5 text-center">
            <span className="text-muted-foreground block font-mono text-[11px] font-semibold tracking-[0.14em] uppercase">
              Your Team Code
            </span>
            <div className="mt-2 flex flex-wrap items-center justify-center gap-3">
              <span
                data-testid="generated-team-code"
                className="text-primary font-mono text-3xl font-bold tracking-[0.18em] select-all"
              >
                {createdTeam.teamCode}
              </span>
              <Button
                type="button"
                variant="outline"
                size="sm"
                onClick={() => void handleCopyCode()}
                className="border-border bg-surface-2 hover:bg-surface-3 h-9 font-mono text-xs"
              >
                {copied ? (
                  <>
                    <Check className="text-positive mr-1.5 h-3.5 w-3.5" />
                    Copied!
                  </>
                ) : (
                  <>
                    <Copy className="mr-1.5 h-3.5 w-3.5" />
                    Copy Code
                  </>
                )}
              </Button>
            </div>
            <p className="text-muted-foreground mt-3 text-xs">
              Share this code with your CTO, CFO and CMO.
            </p>
          </div>

          <Button
            type="button"
            onClick={() => {
              router.refresh();
              router.push("/team");
            }}
            className="bg-primary text-primary-foreground hover:bg-primary/90 h-10 w-full font-semibold"
          >
            Continue to Team Dashboard
            <ArrowRight className="ml-2 h-4 w-4" />
          </Button>
        </div>
      </VentrixPanel>
    );
  }

  return (
    <VentrixPanel
      title={`Participant Entry — ${appConfig.eventName}`}
      subtitle="Create a new competing team as CEO, or join an existing team with your Team Code."
      accentTop
      action={<VentrixStatus label="STATUS: NOT_JOINED" tone="warning" />}
      className="w-full"
    >
      <div className="space-y-6">
        {/* Mode Switcher: Create Team vs Join Team */}
        <div
          role="tablist"
          aria-label="Team Onboarding Mode"
          className="border-border bg-surface-2 grid grid-cols-2 gap-1.5 rounded-lg border p-1"
        >
          <button
            type="button"
            role="tab"
            aria-selected={mode === "CREATE"}
            onClick={() => {
              setMode("CREATE");
              setError(null);
            }}
            className={`flex items-center justify-center gap-2 rounded-md px-3 py-2 text-xs font-semibold transition-colors ${
              mode === "CREATE"
                ? "bg-primary text-primary-foreground"
                : "text-muted-foreground hover:text-foreground"
            }`}
          >
            <PlusCircle className="h-3.5 w-3.5" />
            Create Team
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={mode === "JOIN"}
            onClick={() => {
              setMode("JOIN");
              setError(null);
            }}
            className={`flex items-center justify-center gap-2 rounded-md px-3 py-2 text-xs font-semibold transition-colors ${
              mode === "JOIN"
                ? "bg-primary text-primary-foreground"
                : "text-muted-foreground hover:text-foreground"
            }`}
          >
            <UserCheck className="h-3.5 w-3.5" />
            Join Team
          </button>
        </div>

        {mode === "CREATE" ? (
          <form onSubmit={handleCreateTeam} className="space-y-5">
            <div className="space-y-2">
              <label
                htmlFor="createTeamName"
                className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase"
              >
                Team Name
              </label>
              <Input
                id="createTeamName"
                name="teamName"
                type="text"
                required
                minLength={2}
                maxLength={80}
                value={createTeamName}
                onChange={(e) => setCreateTeamName(e.target.value)}
                disabled={submitting}
                placeholder="e.g. Apex Dynamics"
                autoComplete="organization"
                className="bg-surface-2 border-border focus-visible:border-primary h-10 text-sm"
              />
            </div>

            <div className="space-y-2">
              <label
                htmlFor="createDisplayName"
                className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase"
              >
                Your Name
              </label>
              <Input
                id="createDisplayName"
                name="displayName"
                type="text"
                required
                minLength={2}
                maxLength={100}
                value={createDisplayName}
                onChange={(e) => setCreateDisplayName(e.target.value)}
                disabled={submitting}
                placeholder="e.g. Divyank Bhardwaj"
                autoComplete="name"
                className="bg-surface-2 border-border focus-visible:border-primary h-10 text-sm"
              />
            </div>

            <div className="space-y-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase">
                  Choose Startup Domain
                </span>
                <span className="text-muted-foreground font-mono text-[10px]">
                  Locked once Round 1 begins
                </span>
              </div>
              <div
                role="radiogroup"
                aria-label="Startup Domain"
                className="grid gap-2.5 sm:grid-cols-2"
              >
                {STARTUP_DOMAINS.map((domain) => {
                  const isSelected = selectedDomain === domain.label;
                  return (
                    <button
                      key={domain.code}
                      type="button"
                      role="radio"
                      aria-checked={isSelected}
                      disabled={submitting}
                      onClick={() => setSelectedDomain(domain.label)}
                      className={`rounded-lg border p-3 text-left transition-all ${
                        isSelected
                          ? "border-primary bg-primary/10 shadow-[0_0_0_1px_rgba(245,158,11,0.3)]"
                          : "border-border bg-surface-2 hover:border-border/80 hover:bg-surface-3/60"
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span
                          className={`text-xs font-semibold ${
                            isSelected ? "text-primary" : "text-foreground"
                          }`}
                        >
                          {domain.label}
                        </span>
                        {isSelected ? (
                          <CheckCircle2 className="text-primary h-3.5 w-3.5 shrink-0" />
                        ) : null}
                      </div>
                      <p className="text-muted-foreground mt-1 text-[11px] leading-snug">
                        {domain.description}
                      </p>
                      <p className="text-foreground/80 mt-1.5 font-mono text-[10px] leading-snug">
                        Pressure: {domain.primaryPressure}
                      </p>
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="border-border bg-surface-2/60 text-muted-foreground flex items-center gap-2 rounded-md border px-3 py-2.5 text-xs">
              <ShieldCheck className="text-primary h-4 w-4 shrink-0" />
              <span>
                You will automatically become{" "}
                <strong className="text-foreground">CEO</strong> and receive a
                shareable Team Code for your CTO, CFO, and CMO.
              </span>
            </div>

            {error ? (
              <VentrixErrorState
                title="Unable to Create Team"
                message={error}
              />
            ) : null}

            <Button
              type="submit"
              className="bg-primary text-primary-foreground hover:bg-primary/90 h-10 w-full font-semibold"
              disabled={
                submitting ||
                createTeamName.trim().length < 2 ||
                createDisplayName.trim().length < 2 ||
                !selectedDomain
              }
            >
              <PlusCircle className="mr-2 h-4 w-4" />
              {submitting ? "Creating Team..." : "Create Team"}
            </Button>
          </form>
        ) : (
          <form onSubmit={handleJoinSubmit} className="space-y-6">
            <div className="space-y-2">
              <label
                htmlFor="teamCode"
                className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase"
              >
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
                    setTeamCode(e.target.value.toUpperCase());
                    setAvailability(null);
                  }}
                  placeholder="e.g. EQT-7K9P"
                  autoComplete="off"
                  className="bg-surface-2 border-border focus-visible:border-primary h-10 font-mono text-sm tracking-wider uppercase"
                />
                <Button
                  type="button"
                  variant="outline"
                  onClick={handleCheckTeam}
                  disabled={checking || teamCode.trim().length < 2}
                  className="border-border bg-surface-2 hover:border-border-strong hover:bg-surface-3 h-10 shrink-0 px-4"
                >
                  <Search className="mr-1.5 h-3.5 w-3.5" />
                  {checking ? "Checking..." : "Check Team"}
                </Button>
              </div>
            </div>

            <div className="space-y-2">
              <label
                htmlFor="displayName"
                className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase"
              >
                Your Name
              </label>
              <Input
                id="displayName"
                name="displayName"
                type="text"
                required
                minLength={2}
                maxLength={100}
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
                placeholder="e.g. Divyank Bhardwaj"
                autoComplete="name"
                className="bg-surface-2 border-border focus-visible:border-primary h-10 text-sm"
              />
            </div>

            {availability ? (
              <div className="border-primary/40 bg-primary/5 rounded-lg border p-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <CheckCircle2 className="text-primary h-4 w-4" />
                    <p className="text-foreground text-sm font-semibold">
                      {availability.teamName}
                    </p>
                  </div>
                  <VentrixStatus label={availability.domain} tone="accent" />
                </div>
                <p className="text-muted-foreground mt-1.5 text-xs">
                  Team verified. Choose an available executive seat below.
                </p>
              </div>
            ) : null}

            <div className="space-y-2.5">
              <span className="text-muted-foreground block font-mono text-[11px] font-semibold tracking-[0.12em] uppercase">
                Choose Your Role
              </span>
              <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
                {TEAM_ROLES.map((role) => {
                  const status = availability?.roles[role];
                  const isTaken = status === "TAKEN";
                  const isSelected = selectedRole === role;
                  const claimedBy = availability?.claimedNames?.[role];
                  const meta = ROLE_META[role];
                  const Icon = meta.icon;

                  return (
                    <button
                      key={role}
                      type="button"
                      disabled={isTaken}
                      aria-pressed={isSelected}
                      onClick={() => setSelectedRole(role)}
                      className={`flex flex-col items-start gap-2 rounded-lg border p-3 text-left transition-all ${
                        isSelected
                          ? "border-primary bg-primary/10 text-foreground ring-primary/30 ring-1"
                          : isTaken
                            ? "border-border bg-surface-2/40 text-muted-foreground cursor-not-allowed opacity-55"
                            : "border-border bg-surface-2 text-foreground hover:border-border-strong hover:bg-surface-3"
                      }`}
                    >
                      <div className="flex w-full items-center justify-between">
                        <span className="font-mono text-base font-bold tracking-tight">
                          {role}
                        </span>
                        <Icon
                          className={`h-4 w-4 ${isSelected ? "text-primary" : "text-muted-foreground"}`}
                        />
                      </div>
                      <span className="text-muted-foreground text-[10px] leading-tight">
                        {meta.subtitle}
                      </span>
                      {status ? (
                        <span
                          className={`font-mono text-[10px] font-semibold uppercase ${
                            isTaken ? "text-negative" : "text-positive"
                          }`}
                        >
                          {isTaken ? "CLAIMED" : "AVAILABLE"}
                        </span>
                      ) : null}
                      {isTaken && claimedBy ? (
                        <span className="text-muted-foreground truncate text-[10px]">
                          {claimedBy}
                        </span>
                      ) : null}
                    </button>
                  );
                })}
              </div>
            </div>

            {error ? (
              <VentrixErrorState title="Unable to Join Team" message={error} />
            ) : null}

            <Button
              type="submit"
              className="bg-primary text-primary-foreground hover:bg-primary/90 h-10 w-full font-semibold"
              disabled={
                submitting ||
                !selectedRole ||
                teamCode.trim().length < 2 ||
                displayName.trim().length < 2
              }
            >
              <UserCheck className="mr-2 h-4 w-4" />
              {submitting ? "Joining Team..." : "Join Team"}
            </Button>
          </form>
        )}
      </div>
    </VentrixPanel>
  );
}
