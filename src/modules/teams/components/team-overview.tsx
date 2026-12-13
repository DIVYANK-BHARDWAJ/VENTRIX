"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  ArrowRight,
  Flame,
  Layers,
  Lock,
  ShieldCheck,
  TrendingUp,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import {
  VentrixErrorState,
  VentrixMetric,
  VentrixPanel,
  VentrixStatus,
  VentrixSuccessState,
} from "@/components/ventrix";
import { getPhaseLabel } from "@/modules/event-state/utils/transitions";
import { STARTUP_DOMAINS } from "@/modules/teams/constants/domains";
import { updateTeamDomainAction } from "@/modules/teams/server/actions";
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

export function TeamOverview({
  data,
}: Readonly<{ data: ParticipantShellData }>) {
  const router = useRouter();
  const [selectedDomain, setSelectedDomain] = useState(data.domain);
  const [savingDomain, setSavingDomain] = useState(false);
  const [domainError, setDomainError] = useState<string | null>(null);
  const [domainNotice, setDomainNotice] = useState<string | null>(null);

  const canChangeDomain =
    data.currentPhase === "LOBBY" && data.teamRole === "CEO";

  async function handleSaveDomain() {
    setDomainError(null);
    setDomainNotice(null);
    setSavingDomain(true);
    try {
      const res = await updateTeamDomainAction({ domain: selectedDomain });
      if (!res.ok) {
        setDomainError(res.message);
        return;
      }
      setDomainNotice(`Startup domain updated to ${res.data.domain}.`);
      router.refresh();
    } finally {
      setSavingDomain(false);
    }
  }
  const statusTone =
    data.teamStatus === "QUALIFIED_R3" || data.teamStatus === "QUALIFIED_R2"
      ? ("positive" as const)
      : data.teamStatus === "ELIMINATED" || data.teamStatus === "BANKRUPT"
        ? ("negative" as const)
        : ("accent" as const);

  const stageCards = [
    {
      href: "/team/gauntlet",
      code: "ROUND 01",
      title: "Founder’s Gauntlet",
      description:
        "8 timed turns of asymmetric role intel, CEO decision locking, and Turn 8 market auction.",
      icon: Flame,
      available: data.currentPhase !== "LOBBY",
      lockedReason: "Locked until Admin starts Round 1",
    },
    {
      href: "/team/build",
      code: "ROUND 02",
      title: "Build & Value",
      description:
        "Submit your venture cap table, pre-money valuation, equity pool, MVP, and pitch deck.",
      icon: Layers,
      available: R2_OR_LATER.has(data.currentPhase),
      lockedReason: "Locked until Round 2 (Build & Value)",
    },
    {
      href: "/team/arena",
      code: "ROUND 03",
      title: "Equity Arena",
      description:
        "Pitch to the room, evaluate rival startups, and trade Equity Credits in atomic negotiation windows.",
      icon: TrendingUp,
      available: R3_OR_LATER.has(data.currentPhase),
      lockedReason: "Locked until Round 3 (Equity Arena)",
    },
  ];

  return (
    <div className="space-y-6">
      <VentrixPanel
        title={data.teamName}
        subtitle={`Executive workspace for ${data.fullName ?? "Participant"} (${data.teamRole}).`}
        accentTop
        action={
          <div className="flex flex-wrap items-center gap-2">
            <VentrixStatus label="ONBOARDING: JOINED" tone="positive" />
            <VentrixStatus
              label={`SYSTEM: ${data.systemRole}`}
              tone="neutral"
            />
          </div>
        }
      >
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          <VentrixMetric
            label="Startup Domain"
            value={data.domain}
            subtext={
              data.currentPhase === "LOBBY"
                ? data.teamRole === "CEO"
                  ? "Editable by CEO in Lobby"
                  : "Set by CEO"
                : "Locked for competition"
            }
          />
          <VentrixMetric
            label="Executive Role"
            value={data.teamRole}
            tone="accent"
          />
          <VentrixMetric
            label="Competition Status"
            value={data.teamStatus}
            tone={
              statusTone === "positive"
                ? "positive"
                : statusTone === "negative"
                  ? "negative"
                  : "neutral"
            }
          />
          <VentrixMetric
            label="Current Phase"
            value={getPhaseLabel(data.currentPhase)}
            tone="accent"
          />
        </div>

        {canChangeDomain ? (
          <div className="border-border bg-surface-2/60 mt-4 space-y-3 rounded-lg border p-3.5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="text-foreground text-xs font-semibold">
                  Startup Domain Configuration (CEO Pre-Round Control)
                </p>
                <p className="text-muted-foreground text-[11px]">
                  Your selected domain shapes Round 1 market signals and role
                  intelligence. Locks permanently when Round 1 starts.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <select
                  aria-label="Startup Domain"
                  value={selectedDomain}
                  disabled={savingDomain}
                  onChange={(e) => setSelectedDomain(e.target.value)}
                  className="border-border bg-surface-1 text-foreground h-8 rounded-md border px-2.5 text-xs font-medium"
                >
                  {STARTUP_DOMAINS.map((d) => (
                    <option key={d.code} value={d.label}>
                      {d.label}
                    </option>
                  ))}
                </select>
                <Button
                  type="button"
                  size="sm"
                  disabled={savingDomain || selectedDomain === data.domain}
                  onClick={() => void handleSaveDomain()}
                  className="h-8 text-xs font-semibold"
                >
                  {savingDomain ? "Saving..." : "Update Domain"}
                </Button>
              </div>
            </div>
            {domainError ? (
              <VentrixErrorState
                title="Domain Update Blocked"
                message={domainError}
              />
            ) : null}
            {domainNotice ? (
              <VentrixSuccessState message={domainNotice} />
            ) : null}
          </div>
        ) : null}
      </VentrixPanel>

      <div className="grid gap-4 md:grid-cols-3">
        {stageCards.map((card) => {
          const Icon = card.icon;
          if (!card.available) {
            return (
              <div
                key={card.href}
                aria-disabled="true"
                className="border-border bg-surface-1/60 flex flex-col justify-between rounded-lg border p-5 opacity-70"
              >
                <div className="space-y-3">
                  <div className="flex items-center justify-between">
                    <span className="text-muted-foreground font-mono text-[10px] font-semibold tracking-[0.14em] uppercase">
                      {card.code}
                    </span>
                    <Lock className="text-muted-foreground h-4 w-4" />
                  </div>
                  <div>
                    <h3 className="text-foreground text-sm font-semibold">
                      {card.title}
                    </h3>
                    <p className="text-muted-foreground mt-1 text-xs leading-relaxed">
                      {card.description}
                    </p>
                  </div>
                </div>
                <div className="text-muted-foreground mt-4 flex items-center gap-1.5 font-mono text-[11px]">
                  <Lock className="h-3 w-3 shrink-0" />
                  {card.lockedReason}
                </div>
              </div>
            );
          }

          return (
            <Link
              key={card.href}
              href={card.href}
              className="border-border bg-surface-1 hover:border-primary/50 hover:bg-surface-2/60 group flex flex-col justify-between rounded-lg border p-5 transition-colors"
            >
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <span className="text-primary font-mono text-[10px] font-semibold tracking-[0.14em] uppercase">
                    {card.code}
                  </span>
                  <Icon className="text-muted-foreground group-hover:text-primary h-4 w-4 transition-colors" />
                </div>
                <div>
                  <h3 className="text-foreground text-sm font-semibold">
                    {card.title}
                  </h3>
                  <p className="text-muted-foreground mt-1 text-xs leading-relaxed">
                    {card.description}
                  </p>
                </div>
              </div>
              <div className="text-primary mt-4 flex items-center gap-1.5 font-mono text-xs font-medium">
                Open Surface
                <ArrowRight className="h-3.5 w-3.5 transition-transform group-hover:translate-x-0.5" />
              </div>
            </Link>
          );
        })}
      </div>

      <div className="border-border bg-surface-1/70 flex flex-wrap items-center justify-between gap-3 rounded-lg border px-4 py-3 text-xs">
        <div className="text-muted-foreground flex items-center gap-2">
          <ShieldCheck className="text-primary h-4 w-4 shrink-0" />
          <span>
            Role-locked authority: only your team&apos;s{" "}
            <strong className="text-foreground">CEO</strong> can lock Round 1
            decisions or accept/reject Round 3 offers.
          </span>
        </div>
        <Link
          href="/leaderboard"
          className="text-primary font-mono text-[11px] hover:underline"
        >
          VIEW STANDINGS →
        </Link>
      </div>
    </div>
  );
}
