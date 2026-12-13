"use client";

import { useCallback, useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { CheckCircle2, Flame, Lock, ShieldAlert } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixEmptyState,
  VentrixErrorState,
  VentrixLiveBadge,
  VentrixMetric,
  VentrixPanel,
  VentrixProgress,
  VentrixStatus,
  VentrixTimer,
} from "@/components/ventrix";
import { useResilientReconcile } from "@/modules/realtime/client/use-resilient-reconcile";
import { RoundOneLeaderboard } from "@/modules/round-one/components/r1-leaderboard";
import { validateDecisionForScenario } from "@/modules/round-one/schemas/decision";
import {
  cosignR1DecisionAction,
  submitR1DecisionAction,
} from "@/modules/round-one/server/actions";
import type {
  CeoTurnIntel,
  RoundOneDebrief,
  RoundOneLeaderboardResponse,
  RoundOneTurnView,
  RoundOneVitals,
  SpecialistTurnIntel,
} from "@/modules/round-one/types";
import {
  computeRemainingMs,
  computeServerClockOffsetMs,
  computeSurvivalValuation,
  getQualificationLabel,
} from "@/modules/round-one/utils/helpers";

export function GauntletWorkspace({
  vitals,
  turnView,
  debrief,
  results,
}: Readonly<{
  vitals: RoundOneVitals;
  turnView: RoundOneTurnView | null;
  debrief: RoundOneDebrief | null;
  results?: RoundOneLeaderboardResponse | null;
}>) {
  const router = useRouter();
  const [serverOffsetMs] = useState(() =>
    computeServerClockOffsetMs(vitals.serverNow, Date.now())
  );

  const [nowMs, setNowMs] = useState(() => Date.now());
  const [selectedOption, setSelectedOption] = useState("");
  const [termChoice, setTermChoice] = useState<"ACCEPT" | "REJECT" | "">("");
  const [bidEc, setBidEc] = useState("0");
  const [allocations, setAllocations] = useState<Record<string, number>>({
    infra: 0,
    compliance: 0,
    growth: 0,
    reserve: 0,
  });
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleReconcile = useCallback(async () => {
    router.refresh();
    return true;
  }, [router]);

  useResilientReconcile({
    fallbackIntervalMs: 15_000,
    onReconcile: handleReconcile,
  });

  useEffect(() => {
    const id = setInterval(() => setNowMs(Date.now()), 500);
    return () => clearInterval(id);
  }, []);

  const { remainingMs, expired } = computeRemainingMs(
    turnView?.turnEndsAt ?? vitals.turnEndsAt,
    serverOffsetMs,
    nowMs
  );

  async function handleCeoLock(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!turnView) return;
    setError(null);

    const ceoIntel = turnView.intel as CeoTurnIntel;
    let rawDecision: Record<string, unknown> = {};
    if (turnView.scenarioType === "PLAYBOOK") {
      rawDecision = { option_id: selectedOption };
    } else if (turnView.scenarioType === "TERM_SHEET") {
      rawDecision = { choice: termChoice };
    } else if (turnView.scenarioType === "SLIDER") {
      rawDecision = { allocations };
    } else if (turnView.scenarioType === "AUCTION") {
      rawDecision = { bid_ec: Number(bidEc) };
    }

    const validated = validateDecisionForScenario(
      turnView.scenarioType,
      rawDecision,
      {
        budget: ceoIntel.budget,
        categories: ceoIntel.categories,
        maxBid: ceoIntel.max_bid_ec,
      }
    );

    if (!validated.ok) {
      setError(validated.message);
      return;
    }

    setSubmitting(true);
    try {
      const res = await submitR1DecisionAction(
        turnView.turnNumber,
        validated.data as Record<string, unknown>
      );
      if (!res.ok) {
        setError(res.message);
        return;
      }
      router.refresh();
    } finally {
      setSubmitting(false);
    }
  }

  async function handleCosign() {
    if (!turnView) return;
    setError(null);
    setSubmitting(true);
    try {
      const res = await cosignR1DecisionAction(turnView.turnNumber);
      if (!res.ok) {
        setError(res.message);
        return;
      }
      router.refresh();
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div className="space-y-6">
      {/* Vitals HUD */}
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <VentrixMetric
          label="Runway"
          value={`${vitals.runway} EC`}
          tone={vitals.runway <= 200 ? "negative" : "accent"}
        />
        <VentrixMetric
          label="Active Users"
          value={vitals.users.toLocaleString()}
          tone="neutral"
        />
        <div className="border-border bg-surface-1 flex flex-col justify-between gap-2 rounded-lg border px-4 py-3">
          <div className="flex items-center justify-between">
            <span className="text-muted-foreground font-mono text-[10px] font-medium tracking-[0.12em] uppercase">
              System Stability
            </span>
            <span className="tabular-financial font-mono text-lg font-semibold">
              {vitals.stability}%
            </span>
          </div>
          <VentrixProgress
            value={vitals.stability}
            max={100}
            tone={vitals.stability < 40 ? "negative" : "positive"}
          />
        </div>
        <div className="border-border bg-surface-1 flex flex-col justify-between gap-2 rounded-lg border px-4 py-3">
          <div className="flex items-center justify-between">
            <span className="text-muted-foreground font-mono text-[10px] font-medium tracking-[0.12em] uppercase">
              Founder Equity
            </span>
            <span className="tabular-financial text-primary font-mono text-lg font-semibold">
              {vitals.equity}%
            </span>
          </div>
          <VentrixProgress value={vitals.equity} max={100} tone="accent" />
        </div>
      </div>

      {!turnView ? (
        <VentrixPanel
          title="The Genesis — Waiting for Active Turn"
          subtitle={`Current Phase: ${vitals.phase}`}
          accentTop
          action={<VentrixStatus label="STANDBY" tone="warning" />}
        >
          <VentrixEmptyState
            title="Awaiting Next Gauntlet Turn"
            description="Waiting for Admin to launch the next Round 1 turn. Your executive vitals will synchronize automatically."
          />
        </VentrixPanel>
      ) : (
        <VentrixPanel
          title={turnView.title}
          subtitle={`Lock Status: ${turnView.submission.locked ? "CEO Locked" : "Pending CEO Lock"} | Co-Sign: ${turnView.submission.cosigned ? "Co-Signed" : "Awaiting Teammate"}`}
          accentTop
          action={
            <div className="flex flex-wrap items-center gap-2">
              <VentrixLiveBadge
                label={`TURN ${turnView.turnNumber} / 8`}
                active={!expired}
              />
              <VentrixStatus label={turnView.scenarioType} tone="strategic" />
              <VentrixStatus
                label={`Role: ${turnView.teamRole}`}
                tone="accent"
              />
              <VentrixTimer remainingMs={remainingMs} label="Time Remaining" />
            </div>
          }
        >
          <div className="space-y-5">
            {turnView.teamRole === "CEO" ? (
              <form onSubmit={handleCeoLock} className="space-y-5">
                {(() => {
                  const ceoIntel = turnView.intel as CeoTurnIntel;
                  const shared = ceoIntel.shared_case;
                  const paragraphs = ceoIntel.brief
                    .split(/\n\n+/)
                    .filter(Boolean);
                  return (
                    <div className="space-y-4">
                      {shared ? (
                        <div className="space-y-3">
                          <div className="flex flex-wrap items-center gap-2">
                            <VentrixStatus
                              label={`Archetype: ${shared.startup_archetype}`}
                              tone="accent"
                            />
                            <VentrixStatus
                              label={shared.timeline}
                              tone="neutral"
                            />
                          </div>
                          <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-4">
                            {shared.key_metrics.map((metric) => (
                              <div
                                key={metric}
                                className="border-border bg-surface-2 rounded-md border px-3 py-2 font-mono text-[11px] font-medium"
                              >
                                {metric}
                              </div>
                            ))}
                          </div>
                          <div className="grid gap-3 md:grid-cols-2">
                            <div className="border-border bg-surface-2/60 rounded-md border p-3 text-xs">
                              <span className="text-primary block font-mono text-[10px] font-semibold uppercase">
                                Market Context
                              </span>
                              <p className="text-muted-foreground mt-1 leading-relaxed">
                                {shared.market_context}
                              </p>
                            </div>
                            <div className="border-border bg-surface-2/60 rounded-md border p-3 text-xs">
                              <span className="text-warning block font-mono text-[10px] font-semibold uppercase">
                                External Pressure
                              </span>
                              <p className="text-muted-foreground mt-1 leading-relaxed">
                                {shared.external_pressure}
                              </p>
                            </div>
                          </div>
                        </div>
                      ) : null}

                      {shared?.case_sections ? (
                        <div className="grid gap-3 md:grid-cols-2">
                          <div className="border-border bg-surface-2/70 rounded-lg border p-3.5 text-xs leading-relaxed">
                            <span className="text-primary block font-mono text-[10px] font-semibold uppercase">
                              Company Situation
                            </span>
                            <p className="text-foreground mt-1">
                              {shared.case_sections.company_situation}
                            </p>
                          </div>
                          <div className="border-border bg-surface-2/70 rounded-lg border p-3.5 text-xs leading-relaxed">
                            <span className="text-primary block font-mono text-[10px] font-semibold uppercase">
                              Operating Signals
                            </span>
                            <p className="text-foreground mt-1">
                              {shared.case_sections.operating_signals}
                            </p>
                          </div>
                          <div className="border-border bg-surface-2/70 rounded-lg border p-3.5 text-xs leading-relaxed">
                            <span className="text-warning block font-mono text-[10px] font-semibold uppercase">
                              Competitive &amp; Board Pressure
                            </span>
                            <p className="text-foreground mt-1">
                              {shared.case_sections.competitive_pressure}{" "}
                              {shared.case_sections.board_pressure}
                            </p>
                          </div>
                          <div className="border-primary/30 bg-primary/5 rounded-lg border p-3.5 text-xs leading-relaxed">
                            <span className="text-primary block font-mono text-[10px] font-semibold uppercase">
                              Decision Required
                            </span>
                            <p className="text-foreground mt-1">
                              {shared.case_sections.decision_required}
                            </p>
                          </div>
                        </div>
                      ) : (
                        <div className="border-border bg-surface-2/70 flex items-start gap-3 rounded-lg border p-4">
                          <Flame className="text-primary mt-0.5 h-4 w-4 shrink-0" />
                          <div className="space-y-2.5 text-sm leading-relaxed">
                            {paragraphs.map((p, idx) => (
                              <p key={idx} className="text-foreground">
                                {p}
                              </p>
                            ))}
                          </div>
                        </div>
                      )}

                      {ceoIntel.role_intel ? (
                        <div className="border-primary/35 bg-primary/5 rounded-lg border p-3.5 text-xs leading-relaxed">
                          <span className="text-primary block font-mono text-[10px] font-semibold uppercase">
                            CEO Executive Intelligence
                          </span>
                          <p className="text-foreground mt-1">
                            {ceoIntel.role_intel}
                          </p>
                          {ceoIntel.role_facts &&
                          ceoIntel.role_facts.length > 0 ? (
                            <ul className="mt-2 grid gap-1.5 sm:grid-cols-2">
                              {ceoIntel.role_facts.map((fact) => (
                                <li
                                  key={fact}
                                  className="border-border bg-surface-1/80 rounded border px-2.5 py-1.5 font-mono text-[11px]"
                                >
                                  {fact}
                                </li>
                              ))}
                            </ul>
                          ) : null}
                        </div>
                      ) : null}
                    </div>
                  );
                })()}

                {turnView.scenarioType === "PLAYBOOK" ? (
                  <div className="grid gap-3 sm:grid-cols-2">
                    {(turnView.intel as CeoTurnIntel).options?.map((opt) => {
                      const active = selectedOption === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          disabled={turnView.submission.locked || expired}
                          onClick={() => setSelectedOption(opt.id)}
                          className={`flex flex-col items-start gap-1.5 rounded-lg border p-4 text-left transition-all ${
                            active
                              ? "border-primary bg-primary/10 ring-primary/30 ring-1"
                              : "border-border bg-surface-2 hover:border-border-strong hover:bg-surface-3"
                          } disabled:cursor-not-allowed disabled:opacity-60`}
                        >
                          <span className="text-foreground text-sm font-semibold">
                            {opt.label}
                          </span>
                          <span className="text-muted-foreground text-xs leading-relaxed">
                            {opt.summary}
                          </span>
                        </button>
                      );
                    })}
                  </div>
                ) : null}

                {turnView.scenarioType === "TERM_SHEET" ? (
                  <div className="flex flex-wrap gap-3">
                    {(["ACCEPT", "REJECT"] as const).map((choice) => {
                      const active = termChoice === choice;
                      return (
                        <Button
                          key={choice}
                          type="button"
                          variant={active ? "default" : "outline"}
                          disabled={turnView.submission.locked || expired}
                          onClick={() => setTermChoice(choice)}
                          className={
                            active
                              ? "bg-primary text-primary-foreground"
                              : "border-border bg-surface-2 hover:bg-surface-3"
                          }
                        >
                          {choice}
                        </Button>
                      );
                    })}
                  </div>
                ) : null}

                {turnView.scenarioType === "SLIDER" ? (
                  <div className="grid gap-3 sm:grid-cols-2">
                    {(
                      (turnView.intel as CeoTurnIntel).categories ?? [
                        "infra",
                        "compliance",
                        "growth",
                        "reserve",
                      ]
                    ).map((cat) => (
                      <div
                        key={cat}
                        className="border-border bg-surface-2 space-y-1.5 rounded-lg border p-3"
                      >
                        <label
                          htmlFor={`alloc-${cat}`}
                          className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase"
                        >
                          {cat} (EC)
                        </label>
                        <Input
                          id={`alloc-${cat}`}
                          type="number"
                          min={0}
                          disabled={turnView.submission.locked || expired}
                          value={allocations[cat] ?? 0}
                          onChange={(e) =>
                            setAllocations((prev) => ({
                              ...prev,
                              [cat]: Number(e.target.value || 0),
                            }))
                          }
                          className="tabular-financial bg-surface-1 border-border font-mono"
                        />
                      </div>
                    ))}
                  </div>
                ) : null}

                {turnView.scenarioType === "AUCTION" ? (
                  <div className="border-border bg-surface-2 max-w-xs space-y-1.5 rounded-lg border p-4">
                    <label
                      htmlFor="bid-ec"
                      className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase"
                    >
                      Secret Bid (EC)
                    </label>
                    <Input
                      id="bid-ec"
                      type="number"
                      min={0}
                      max={(turnView.intel as CeoTurnIntel).max_bid_ec ?? 500}
                      disabled={turnView.submission.locked || expired}
                      value={bidEc}
                      onChange={(e) => setBidEc(e.target.value)}
                      className="tabular-financial bg-surface-1 border-border font-mono text-base"
                    />
                  </div>
                ) : null}

                <div className="flex flex-wrap items-center gap-3">
                  <Button
                    type="submit"
                    disabled={
                      submitting || turnView.submission.locked || expired
                    }
                    className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
                  >
                    <Lock className="mr-2 h-4 w-4" />
                    {turnView.submission.locked
                      ? "Decision Locked"
                      : submitting
                        ? "Locking..."
                        : "Lock Decision"}
                  </Button>
                  {turnView.submission.locked ? (
                    <VentrixStatus
                      label={
                        turnView.submission.cosigned
                          ? "CO-SIGNED BY EXECUTIVE"
                          : "AWAITING TEAMMATE CO-SIGN"
                      }
                      tone={
                        turnView.submission.cosigned ? "positive" : "warning"
                      }
                    />
                  ) : null}
                </div>
              </form>
            ) : (
              <div className="space-y-4">
                {(() => {
                  const specIntel = turnView.intel as SpecialistTurnIntel;
                  const shared = specIntel.shared_case;
                  return (
                    <>
                      {shared ? (
                        <div className="border-border bg-surface-2/60 space-y-3 rounded-lg border p-4">
                          <div className="flex flex-wrap items-center justify-between gap-2">
                            <span className="text-primary font-mono text-[10px] font-semibold uppercase">
                              Shared Case Brief ({shared.startup_archetype})
                            </span>
                            <VentrixStatus
                              label={shared.timeline}
                              tone="neutral"
                            />
                          </div>
                          <div className="space-y-2 text-xs leading-relaxed">
                            {shared.case_summary
                              .split(/\n\n+/)
                              .filter(Boolean)
                              .map((p, idx) => (
                                <p key={idx} className="text-muted-foreground">
                                  {p}
                                </p>
                              ))}
                          </div>
                        </div>
                      ) : null}

                      <div className="border-strategic/35 bg-strategic/5 space-y-3 rounded-lg border p-4">
                        <div className="text-strategic flex items-center gap-2 font-mono text-[11px] font-semibold tracking-[0.12em] uppercase">
                          <ShieldAlert className="h-4 w-4" />
                          {turnView.teamRole} Classified Intelligence
                        </div>
                        <p className="text-foreground text-sm leading-relaxed">
                          {specIntel.clue}
                        </p>
                        {specIntel.role_facts &&
                        specIntel.role_facts.length > 0 ? (
                          <div className="grid gap-2 pt-1 sm:grid-cols-2">
                            {specIntel.role_facts.map((fact) => (
                              <div
                                key={fact}
                                className="border-strategic/30 bg-surface-1 rounded border px-2.5 py-1.5 font-mono text-[11px]"
                              >
                                {fact}
                              </div>
                            ))}
                          </div>
                        ) : null}
                      </div>
                    </>
                  );
                })()}
                <Button
                  type="button"
                  disabled={
                    submitting ||
                    !turnView.submission.locked ||
                    turnView.submission.cosigned ||
                    expired
                  }
                  onClick={handleCosign}
                  className="bg-primary text-primary-foreground hover:bg-primary/90 font-semibold"
                >
                  <CheckCircle2 className="mr-2 h-4 w-4" />
                  {turnView.submission.cosigned
                    ? "Co-Signed"
                    : !turnView.submission.locked
                      ? "Awaiting CEO Lock"
                      : "Co-Sign Decision"}
                </Button>
              </div>
            )}

            {error ? (
              <VentrixErrorState title="Action Rejected" message={error} />
            ) : null}
          </div>
        </VentrixPanel>
      )}

      {debrief && debrief.outcomeDeltas ? (
        <VentrixPanel
          title={debrief.title}
          subtitle={debrief.debriefSummary}
          action={
            <VentrixStatus
              label={`Turn ${debrief.turnNumber} Debrief`}
              tone="accent"
            />
          }
        >
          <div className="grid gap-3 sm:grid-cols-4">
            <VentrixMetric
              label="Runway Δ"
              value={`${debrief.outcomeDeltas.runway > 0 ? "+" : ""}${debrief.outcomeDeltas.runway} EC`}
              tone={debrief.outcomeDeltas.runway >= 0 ? "positive" : "negative"}
            />
            <VentrixMetric
              label="Users Δ"
              value={`${debrief.outcomeDeltas.users > 0 ? "+" : ""}${debrief.outcomeDeltas.users}`}
              tone={debrief.outcomeDeltas.users >= 0 ? "positive" : "negative"}
            />
            <VentrixMetric
              label="Stability Δ"
              value={`${debrief.outcomeDeltas.stability > 0 ? "+" : ""}${debrief.outcomeDeltas.stability}%`}
              tone={
                debrief.outcomeDeltas.stability >= 0 ? "positive" : "negative"
              }
            />
            <VentrixMetric
              label="Equity Δ"
              value={`${debrief.outcomeDeltas.equity > 0 ? "+" : ""}${debrief.outcomeDeltas.equity}%`}
              tone={debrief.outcomeDeltas.equity >= 0 ? "positive" : "negative"}
            />
          </div>
          {debrief.whatYouChose || debrief.whyItMattered ? (
            <div className="border-border mt-4 grid gap-2.5 border-t pt-3 text-xs sm:grid-cols-3">
              {debrief.whatYouChose ? (
                <div className="border-border bg-surface-2/60 rounded border p-2.5">
                  <span className="text-muted-foreground block font-mono text-[10px] font-semibold uppercase">
                    What You Chose
                  </span>
                  <p className="text-foreground mt-1 font-medium">
                    {debrief.whatYouChose}
                  </p>
                </div>
              ) : null}
              {debrief.whyItMattered ? (
                <div className="border-border bg-surface-2/60 rounded border p-2.5">
                  <span className="text-muted-foreground block font-mono text-[10px] font-semibold uppercase">
                    Why It Mattered
                  </span>
                  <p className="text-foreground mt-1">
                    {debrief.whyItMattered}
                  </p>
                </div>
              ) : null}
              {debrief.strategicConsequence ? (
                <div className="border-border bg-surface-2/60 rounded border p-2.5">
                  <span className="text-muted-foreground block font-mono text-[10px] font-semibold uppercase">
                    Strategic Consequence
                  </span>
                  <p className="text-foreground mt-1 font-mono">
                    {debrief.strategicConsequence}
                  </p>
                </div>
              ) : null}
            </div>
          ) : null}

          {debrief.newModifier ||
          (debrief.appliedModifiers && debrief.appliedModifiers.length > 0) ? (
            <div className="border-border mt-4 flex flex-wrap items-center gap-2 border-t pt-3 text-xs">
              {debrief.newModifier ? (
                <VentrixStatus
                  label={`New Modifier: ${debrief.newModifier}`}
                  tone="warning"
                />
              ) : null}
              {debrief.appliedModifiers?.map((mod) => (
                <VentrixStatus
                  key={mod}
                  label={`Applied: ${mod}`}
                  tone="strategic"
                />
              ))}
            </div>
          ) : null}
        </VentrixPanel>
      ) : null}

      {results?.finalized ? (
        <div className="space-y-6">
          <VentrixPanel
            title="Round 1 Final Outcome"
            subtitle="Official post-Gauntlet survival valuation and qualification status."
            accentTop
            action={
              <VentrixStatus
                label={getQualificationLabel(vitals.teamStatus)}
                tone={
                  vitals.teamStatus === "QUALIFIED_R2" ? "positive" : "negative"
                }
              />
            }
          >
            <VentrixMetric
              label="Implied Survival Valuation (VR1)"
              value={computeSurvivalValuation(
                vitals.runway,
                vitals.users,
                vitals.stability,
                vitals.equity
              ).toFixed(2)}
              tone="accent"
            />
          </VentrixPanel>
          <RoundOneLeaderboard results={results} />
        </div>
      ) : null}
    </div>
  );
}
