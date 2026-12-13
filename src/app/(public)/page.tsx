import Link from "next/link";
import {
  Activity,
  ArrowRight,
  Award,
  BarChart3,
  Cpu,
  Flame,
  Layers,
  Lock,
  ShieldCheck,
  Terminal,
  TrendingUp,
  Users,
} from "lucide-react";
import {
  VentrixLiveBadge,
  VentrixMetric,
  VentrixPanel,
  VentrixStatus,
  VentrixWordmark,
} from "@/components/ventrix";
import { appConfig } from "@/config/app";
import { BootstrapSetupBanner } from "@/modules/staff/components/bootstrap-setup-banner";

const ROUNDS = [
  {
    code: "01",
    title: "The Genesis",
    subtitle: "The Founder's Gauntlet",
    points: "20 PTS MAX",
    accent: "accent" as const,
    icon: Flame,
    description:
      "Eight timed crisis turns with deterministic, team-specific parameters and role-asymmetric intelligence. CEO locks decisions; executives co-sign under pressure.",
    metrics: ["8 Timed Turns", "4-Role Intel Fog", "Turn 8 Market Auction"],
  },
  {
    code: "02",
    title: "Build & Value",
    subtitle: "Venture Architecture & Valuation",
    points: "30 PTS MAX",
    accent: "strategic" as const,
    icon: Layers,
    description:
      "Surviving ventures define pre-money valuation, equity pool caps, minimum ticket size, MVP evidence, and pitch decks before independent judge panel scoring.",
    metrics: [
      "Post-Money Cap Table",
      "5-Axis 30-Pt Rubric",
      "Blind Judge Panel",
    ],
  },
  {
    code: "03",
    title: "The Equity Arena",
    subtitle: "Live Investment Exchange",
    points: "50 PTS MAX",
    accent: "positive" as const,
    icon: TrendingUp,
    description:
      "Finalists pitch live and trade Equity Credits (EC) in atomic slot-scoped negotiation windows. Portfolio multipliers and pitch execution decide the podium.",
    metrics: [
      "Atomic EC Escrow",
      "7-Min Pitch Slots",
      "0.75x–2.00x Multipliers",
    ],
  },
];

const ROLES = [
  {
    role: "CEO",
    title: "Chief Executive Officer",
    authority: "Binding Lock & Offer Authority",
    tone: "accent" as const,
    icon: ShieldCheck,
    summary:
      "Locks Round 1 strategic decisions and holds exclusive authority to accept or reject incoming Round 3 equity offers.",
  },
  {
    role: "CTO",
    title: "Chief Technology Officer",
    authority: "Systems & Security Telemetry",
    tone: "positive" as const,
    icon: Cpu,
    summary:
      "Receives private infrastructure, latency, and vulnerability diagnostics in Round 1 and co-signs critical technical pivots.",
  },
  {
    role: "CFO",
    title: "Chief Financial Officer",
    authority: "Burn, Runway & Cap-Table Intel",
    tone: "warning" as const,
    icon: BarChart3,
    summary:
      "Monitors hidden burn rates, capital efficiency, and term-sheet dilution risks across Gauntlet turns and Arena negotiations.",
  },
  {
    role: "CMO",
    title: "Chief Marketing Officer",
    authority: "Demand & Acquisition Signal",
    tone: "strategic" as const,
    icon: Users,
    summary:
      "Decodes user growth elasticity, enterprise anchor demand, and market sentiment shocks before competitors react.",
  },
];

const ECONOMICS = [
  {
    label: "Starting Runway",
    value: "1,000 EC",
    subtext: "Initial R1 venture liquidity",
    tone: "accent" as const,
  },
  {
    label: "Scoring Ceiling",
    value: "100.00",
    subtext: "R1 (20) + R2 (30) + R3 (50)",
    tone: "positive" as const,
  },
  {
    label: "Equity Pool Cap",
    value: "49.00%",
    subtext: "Max founder dilution limit",
    tone: "warning" as const,
  },
  {
    label: "State Authority",
    value: "PostgreSQL",
    subtext: "Atomic row-locked settlement",
    tone: "neutral" as const,
  },
];

export default function HomePage() {
  return (
    <div className="bg-background text-foreground min-h-screen">
      {/* Top Command Bar */}
      <header className="border-border/80 bg-background/90 sticky top-0 z-40 border-b backdrop-blur-md">
        <div className="mx-auto flex h-14 max-w-7xl items-center justify-between px-4 sm:px-6">
          <div className="flex items-center gap-4">
            <VentrixWordmark />
            <span className="border-border bg-surface-2 text-muted-foreground hidden rounded border px-2 py-0.5 font-mono text-[10px] tracking-[0.14em] uppercase sm:inline-flex">
              {appConfig.eventName} {"//"} Exchange v{appConfig.version}
            </span>
          </div>

          <div className="flex items-center gap-2.5">
            <VentrixLiveBadge label="SYSTEM READY" active />
            <Link
              href="/leaderboard"
              className="border-border bg-surface-1 text-muted-foreground hover:border-border-strong hover:text-foreground hidden items-center gap-1.5 rounded-md border px-3 py-1.5 text-xs font-medium transition-colors sm:inline-flex"
            >
              <Award className="h-3.5 w-3.5" />
              Standings
            </Link>
            <Link
              href="/join"
              className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex items-center gap-1.5 rounded-md px-3.5 py-1.5 text-xs font-semibold transition-colors"
            >
              Join Team
              <ArrowRight className="h-3.5 w-3.5" />
            </Link>
            <Link
              href="/login"
              className="border-border bg-surface-1 text-muted-foreground hover:border-border-strong hover:text-foreground inline-flex items-center gap-1.5 rounded-md border px-3 py-1.5 text-xs font-medium transition-colors"
            >
              Staff Login
            </Link>
          </div>
        </div>
      </header>

      {/* One-time First-Admin Setup Path (hidden automatically once ADMIN exists) */}
      <BootstrapSetupBanner />

      {/* Hero Section */}
      <section className="ventrix-grid-bg border-border relative overflow-hidden border-b">
        <div
          aria-hidden
          className="pointer-events-none absolute inset-x-0 top-0 h-64 bg-[radial-gradient(ellipse_60%_50%_at_50%_0%,rgba(34,211,238,0.12),transparent)]"
        />
        <div className="relative mx-auto max-w-7xl px-4 py-14 sm:px-6 sm:py-20">
          <div className="grid gap-10 lg:grid-cols-12 lg:items-center">
            <div className="space-y-6 lg:col-span-7">
              <div className="flex flex-wrap items-center gap-2">
                <VentrixStatus
                  label="REAL-TIME MULTIPLAYER EXCHANGE"
                  tone="accent"
                />
                <VentrixStatus
                  label="ZERO-TRUST SERVER AUTHORITY"
                  tone="neutral"
                />
              </div>

              <div className="space-y-3">
                <h1 className="text-foreground text-4xl font-semibold tracking-tight sm:text-5xl lg:text-6xl">
                  Build. Survive.
                  <br />
                  <span className="text-primary">Invest. Dominate.</span>
                </h1>
                <p className="text-muted-foreground max-w-2xl text-sm leading-relaxed sm:text-base">
                  <strong className="text-foreground font-semibold">
                    {appConfig.name}
                  </strong>{" "}
                  is the real-time competition terminal operating{" "}
                  <strong className="text-foreground font-semibold">
                    {appConfig.eventName}
                  </strong>
                  —combining asymmetric crisis simulation, venture valuation,
                  blind panel judging, and atomic equity trading in a single
                  high-integrity exchange.
                </p>
              </div>

              <div className="flex flex-wrap items-center gap-3 pt-1">
                <Link
                  href="/join"
                  className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex items-center gap-2 rounded-md px-5 py-2.5 text-sm font-semibold transition-colors"
                >
                  <Users className="h-4 w-4" />
                  Join as Participant
                </Link>
                <Link
                  href="/login"
                  className="border-border bg-surface-1 text-foreground hover:border-border-strong hover:bg-surface-2 inline-flex items-center gap-2 rounded-md border px-5 py-2.5 text-sm font-medium transition-colors"
                >
                  <Terminal className="h-4 w-4" />
                  Staff Login (Admin / Judge)
                </Link>
                <Link
                  href="/leaderboard"
                  className="border-border bg-surface-1 text-foreground hover:border-border-strong hover:bg-surface-2 inline-flex items-center gap-2 rounded-md border px-5 py-2.5 text-sm font-medium transition-colors"
                >
                  <BarChart3 className="h-4 w-4" />
                  View Public Standings
                </Link>
              </div>
            </div>

            {/* Right-side Terminal Telemetry Preview */}
            <div className="lg:col-span-5">
              <VentrixPanel
                title="EXCHANGE TELEMETRY"
                subtitle="Authoritative competition parameters"
                accentTop
                action={<VentrixStatus label="SYNCED" tone="positive" />}
              >
                <div className="grid grid-cols-2 gap-3">
                  {ECONOMICS.map((item) => (
                    <VentrixMetric
                      key={item.label}
                      label={item.label}
                      value={item.value}
                      subtext={item.subtext}
                      tone={item.tone}
                    />
                  ))}
                </div>
                <div className="border-border bg-surface-2/80 mt-3 flex items-center justify-between rounded-md border px-3 py-2 text-xs">
                  <span className="text-muted-foreground flex items-center gap-2">
                    <Lock className="text-primary h-3.5 w-3.5" />
                    Escrow &amp; Ledger Integrity
                  </span>
                  <span className="tabular-financial text-positive font-mono text-[11px] font-semibold">
                    SERIALIZED // FOR UPDATE
                  </span>
                </div>
              </VentrixPanel>
            </div>
          </div>
        </div>
      </section>

      {/* 3-Round Competition Funnel */}
      <section className="mx-auto max-w-7xl px-4 py-12 sm:px-6">
        <div className="mb-6 flex flex-wrap items-end justify-between gap-4">
          <div>
            <div className="text-primary font-mono text-[11px] font-semibold tracking-[0.14em] uppercase">
              COMPETITION ARCHITECTURE
            </div>
            <h2 className="text-foreground mt-1 text-2xl font-semibold tracking-tight">
              Three-Stage Elimination &amp; Capital Funnel
            </h2>
          </div>
          <span className="text-muted-foreground font-mono text-xs">
            LOBBY → GAUNTLET → BUILD → JUDGING → ARENA → RESULTS
          </span>
        </div>

        <div className="grid gap-4 lg:grid-cols-3">
          {ROUNDS.map((round) => {
            const Icon = round.icon;
            return (
              <VentrixPanel
                key={round.code}
                title={`${round.code} // ${round.title.toUpperCase()}`}
                subtitle={round.subtitle}
                action={
                  <VentrixStatus label={round.points} tone={round.accent} />
                }
              >
                <div className="space-y-4">
                  <div className="flex items-start gap-3">
                    <div className="border-border bg-surface-2 text-primary flex h-9 w-9 shrink-0 items-center justify-center rounded-md border">
                      <Icon className="h-4 w-4" />
                    </div>
                    <p className="text-muted-foreground text-xs leading-relaxed">
                      {round.description}
                    </p>
                  </div>
                  <div className="border-border flex flex-wrap gap-1.5 border-t pt-3">
                    {round.metrics.map((m) => (
                      <span
                        key={m}
                        className="border-border bg-surface-2 text-foreground rounded border px-2 py-0.5 font-mono text-[10px]"
                      >
                        {m}
                      </span>
                    ))}
                  </div>
                </div>
              </VentrixPanel>
            );
          })}
        </div>
      </section>

      {/* 4-Role Executive Matrix */}
      <section className="border-border bg-surface-1/40 border-t">
        <div className="mx-auto max-w-7xl px-4 py-12 sm:px-6">
          <div className="mb-6 flex flex-wrap items-end justify-between gap-4">
            <div>
              <div className="text-primary font-mono text-[11px] font-semibold tracking-[0.14em] uppercase">
                EXECUTIVE COMMAND MATRIX
              </div>
              <h2 className="text-foreground mt-1 text-2xl font-semibold tracking-tight">
                Four Distinct Roles. Asymmetric Information.
              </h2>
            </div>
            <span className="text-muted-foreground flex items-center gap-1.5 text-xs">
              <Activity className="text-primary h-3.5 w-3.5" />
              Unique per team, enforced at database level
            </span>
          </div>

          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {ROLES.map((item) => {
              const Icon = item.icon;
              return (
                <div
                  key={item.role}
                  className="border-border bg-surface-1 hover:border-border-strong flex flex-col justify-between rounded-lg border p-4 transition-colors"
                >
                  <div className="space-y-3">
                    <div className="flex items-center justify-between">
                      <span className="text-foreground font-mono text-lg font-bold tracking-tight">
                        {item.role}
                      </span>
                      <Icon className="text-primary h-4 w-4" />
                    </div>
                    <div>
                      <div className="text-foreground text-xs font-semibold">
                        {item.title}
                      </div>
                      <p className="text-muted-foreground mt-1.5 text-xs leading-relaxed">
                        {item.summary}
                      </p>
                    </div>
                  </div>
                  <div className="border-border mt-4 border-t pt-3">
                    <VentrixStatus label={item.authority} tone={item.tone} />
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* Footer */}
      <footer className="border-border border-t py-6">
        <div className="mx-auto flex max-w-7xl flex-col items-start justify-between gap-3 px-4 text-xs sm:flex-row sm:items-center sm:px-6">
          <div className="flex items-center gap-3">
            <VentrixWordmark compact />
            <span className="text-muted-foreground">
              {appConfig.name} v{appConfig.version} — Operating{" "}
              {appConfig.eventName}
            </span>
          </div>
          <div className="text-muted-foreground flex items-center gap-4 font-mono text-[11px]">
            <span>EC = VIRTUAL COMPETITION CREDITS</span>
            <Link href="/login" className="text-primary hover:underline">
              SIGN IN
            </Link>
            <Link
              href="/leaderboard"
              className="text-foreground hover:underline"
            >
              LEADERBOARD
            </Link>
          </div>
        </div>
      </footer>
    </div>
  );
}
