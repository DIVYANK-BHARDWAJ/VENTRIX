"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { ExternalLink, Radio, TrendingUp, Wallet } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixEmptyState,
  VentrixErrorState,
  VentrixFinancialMetric,
  VentrixLiveBadge,
  VentrixPanel,
  VentrixProgress,
  VentrixStatus,
  VentrixSuccessState,
  VentrixWarningBanner,
} from "@/components/ventrix";
import { broadcastArenaHint } from "@/modules/realtime/client/arena-channel";
import {
  isFreshServerTimestamp,
  useResilientReconcile,
} from "@/modules/realtime/client/use-resilient-reconcile";
import { reconcileParticipantArenaAction } from "@/modules/round-three/server/actions";
import type { ArenaPitchState } from "@/modules/round-three/types";
import {
  computeRemainingSeconds,
  formatCountdown,
  getPitchStageLabel,
} from "@/modules/round-three/utils/helpers";
import { investmentOfferInputSchema } from "@/modules/trading/schemas/offer";
import {
  acceptInvestmentOfferAction,
  placeInvestmentOfferAction,
  withdrawOrRejectOfferAction,
} from "@/modules/trading/server/actions";
import type {
  RoundThreeOffersSnapshot,
  WalletSnapshot,
} from "@/modules/trading/types";
import { computeImpliedEquityPct } from "@/modules/trading/utils/helpers";

export function LiveArenaWorkspace({
  initialArena,
  initialWallet,
  initialOffers,
  teamRole = "CEO",
}: Readonly<{
  initialArena: ArenaPitchState;
  initialWallet: WalletSnapshot;
  initialOffers: RoundThreeOffersSnapshot;
  teamRole?: string;
}>) {
  const [arena, setArena] = useState<ArenaPitchState>(initialArena);
  const [wallet, setWallet] = useState<WalletSnapshot>(initialWallet);
  const [offers, setOffers] = useState<RoundThreeOffersSnapshot>(initialOffers);
  const [syncClientMs, setSyncClientMs] = useState<number>(() => Date.now());
  const [nowMs, setNowMs] = useState<number>(() => Date.now());

  const [amountEc, setAmountEc] = useState("100");
  const [requestedEquityPct, setRequestedEquityPct] = useState("5");
  const [rationaleText, setRationaleText] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);

  // Stable request key per logical offer attempt to guard against retries
  const pendingKeyRef = useRef<string | null>(null);

  const reconcile = useCallback(async () => {
    const res = await reconcileParticipantArenaAction();
    if (res.ok) {
      setArena((prev) =>
        isFreshServerTimestamp(res.data.arena.serverNow, prev.serverNow)
          ? res.data.arena
          : prev
      );
      setWallet(res.data.wallet);
      setOffers(res.data.offers);
      const t = Date.now();
      setSyncClientMs(t);
      setNowMs(t);
      return true;
    }
    return false;
  }, []);

  useResilientReconcile({
    fallbackIntervalMs: 15_000,
    onReconcile: reconcile,
  });

  useEffect(() => {
    const tickTimer = setInterval(() => {
      setNowMs(Date.now());
    }, 1000);
    return () => clearInterval(tickTimer);
  }, []);

  if (wallet.teamStatus !== "QUALIFIED_R3") {
    return (
      <VentrixPanel
        title="Equity Arena Trading Locked"
        subtitle={`Team ${wallet.teamName} (${wallet.teamStatus}) is not a Round 3 finalist (QUALIFIED_R3).`}
        accentTop
        action={
          <div className="flex items-center gap-2">
            <VentrixStatus label="Round 3 — The Equity Arena" tone="neutral" />
            <VentrixStatus label={wallet.teamStatus} tone="negative" />
          </div>
        }
      >
        <VentrixEmptyState
          title="Finalist Access Only"
          description="Trading wallets and live pitch orderbooks are restricted to QUALIFIED_R3 finalists."
        />
      </VentrixPanel>
    );
  }

  const isArenaLive = arena.phase === "R3_ARENA_LIVE" && !arena.walletsFrozen;
  const isNegotiateOpen =
    isArenaLive &&
    arena.pitchStage === "NEGOTIATE" &&
    arena.currentStartup !== null;
  const remainingSec = computeRemainingSeconds(
    arena.pitchEndsAt,
    arena.serverNow,
    syncClientMs,
    nowMs
  );
  const currentPitch = arena.currentStartup;
  const isSelfPitching =
    currentPitch !== null && currentPitch.teamId === wallet.teamId;

  const marketWindowLabel = arena.walletsFrozen
    ? "MARKET CLOSED"
    : arena.pitchStage === "PITCH"
      ? "PITCH LIVE"
      : arena.pitchStage === "QA"
        ? "Q&A LIVE"
        : arena.pitchStage === "NEGOTIATE"
          ? "MARKET OPEN"
          : arena.completedPitchStartupIds.length > 0
            ? "MARKET CLOSED / SLOT COMPLETE"
            : "MARKET CLOSED";

  const marketTone = arena.walletsFrozen
    ? ("negative" as const)
    : isNegotiateOpen
      ? ("positive" as const)
      : arena.pitchStage === "PITCH"
        ? ("accent" as const)
        : arena.pitchStage === "QA"
          ? ("strategic" as const)
          : ("neutral" as const);

  const activeTargetId = currentPitch?.startupId ?? "";
  const impliedEquity = currentPitch
    ? computeImpliedEquityPct(Number(amountEc), currentPitch.postMoneyVal)
    : null;

  const pendingOutgoingCount = offers.outgoing.filter(
    (o) => o.status === "PENDING"
  ).length;
  const pendingIncomingCount = offers.incoming.filter(
    (o) => o.status === "PENDING"
  ).length;

  const totalCapital =
    wallet.availableEc + wallet.reservedEc + wallet.acceptedInvestmentsTotal;

  async function handlePlaceOffer(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);
    setStatusMsg(null);

    const parsed = investmentOfferInputSchema.safeParse({
      targetStartupId: activeTargetId,
      amountEc,
      requestedEquityPct,
      rationaleText,
    });

    if (!parsed.success) {
      setError(
        parsed.error.issues[0]?.message ?? "Invalid investment offer input."
      );
      return;
    }

    if (!pendingKeyRef.current) {
      pendingKeyRef.current = crypto.randomUUID();
    }

    setBusy(true);
    try {
      const res = await placeInvestmentOfferAction({
        ...parsed.data,
        idempotencyKey: pendingKeyRef.current,
      });
      if (!res.ok) {
        setError(res.message);
        return;
      }
      pendingKeyRef.current = null;
      setRationaleText("");
      setStatusMsg("Investment offer placed and EC reserved.");
      await reconcile();
      await broadcastArenaHint("offer_changed");
    } finally {
      setBusy(false);
    }
  }

  async function handleAccept(offerId: string) {
    setError(null);
    setStatusMsg(null);
    setBusy(true);
    try {
      const res = await acceptInvestmentOfferAction(offerId);
      if (!res.ok) setError(res.message);
      else {
        setStatusMsg("Offer accepted and settled in ledger.");
        await reconcile();
        await broadcastArenaHint("offer_changed");
      }
    } finally {
      setBusy(false);
    }
  }

  async function handleWithdrawOrReject(offerId: string) {
    setError(null);
    setStatusMsg(null);
    setBusy(true);
    try {
      const res = await withdrawOrRejectOfferAction(offerId);
      if (!res.ok) setError(res.message);
      else {
        setStatusMsg("Offer updated and reserved EC refunded.");
        await reconcile();
        await broadcastArenaHint("offer_changed");
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-6">
      {/* Top Broadcast Bar */}
      <VentrixPanel
        title={
          currentPitch
            ? `On Stage: ${currentPitch.name} (${currentPitch.teamName})`
            : "Arena Stage Standby — Awaiting Next Pitch"
        }
        subtitle={`Server time: ${arena.serverNow} · Team ${wallet.teamName} (${teamRole})`}
        accentTop
        action={
          <div className="flex flex-wrap items-center gap-2">
            <VentrixLiveBadge label="LIVE EQUITY ARENA" active={isArenaLive} />
            <VentrixStatus
              label={`Pitch Slot: ${arena.pitchSequencePosition} / ${arena.totalFinalists}`}
              tone="neutral"
            />
            <VentrixStatus
              label={getPitchStageLabel(arena.pitchStage)}
              tone="accent"
            />
            <VentrixStatus label={marketWindowLabel} tone={marketTone} />
            <span
              aria-label="Pitch countdown timer"
              className={`tabular-financial rounded-md border px-3 py-1 font-mono text-base font-bold ${
                remainingSec <= 15 && remainingSec > 0
                  ? "border-negative/50 bg-negative/10 text-negative"
                  : "border-border bg-surface-2 text-foreground"
              }`}
            >
              {formatCountdown(remainingSec)}
            </span>
          </div>
        }
      >
        <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
          <span className="text-muted-foreground flex items-center gap-1.5">
            <Radio className="text-primary h-3.5 w-3.5" />
            Slot-scoped exchange: offers target only the active startup during
            its NEGOTIATE window.
          </span>
          <span className="text-muted-foreground font-mono">
            COMPLETED SLOTS: {arena.completedPitchStartupIds.length} /{" "}
            {arena.totalFinalists}
          </span>
        </div>
      </VentrixPanel>

      {error ? (
        <VentrixErrorState title="Order Execution Error" message={error} />
      ) : null}
      {statusMsg ? <VentrixSuccessState message={statusMsg} /> : null}

      <div className="grid gap-6 lg:grid-cols-3">
        {/* Left/Center: Current Pitch Startup Dossier */}
        <VentrixPanel
          title={
            currentPitch
              ? isSelfPitching
                ? "Founder Self-Pitch Mode — Your Startup Is Live"
                : `Startup Dossier — ${currentPitch.name}`
              : "No Active Pitch on Stage"
          }
          subtitle={currentPitch?.tagline ?? undefined}
          className="lg:col-span-2"
        >
          {currentPitch ? (
            <div className="space-y-4 text-sm">
              {isSelfPitching ? (
                <VentrixWarningBanner
                  title="Founder Stage Lock"
                  message="Your team is currently pitching. Self-investment is blocked; monitor incoming offers below."
                />
              ) : null}

              <p className="text-muted-foreground leading-relaxed">
                {currentPitch.description}
              </p>

              <div className="grid gap-3 sm:grid-cols-3">
                <VentrixFinancialMetric
                  label="Post-Money Valuation"
                  amountEc={currentPitch.postMoneyVal}
                  tone="accent"
                />
                <div className="border-border bg-surface-2 flex flex-col justify-between gap-2 rounded-lg border px-4 py-3">
                  <span className="text-muted-foreground font-mono text-[10px] font-medium tracking-[0.12em] uppercase">
                    Remaining Equity Pool
                  </span>
                  <div className="tabular-financial text-foreground font-mono text-base font-semibold">
                    {currentPitch.remainingEquityPct.toFixed(2)}%{" "}
                    <span className="text-muted-foreground text-xs">
                      (of {currentPitch.maxEquityPct.toFixed(2)}%)
                    </span>
                  </div>
                  <VentrixProgress
                    value={currentPitch.remainingEquityPct}
                    max={currentPitch.maxEquityPct || 1}
                    tone="positive"
                  />
                </div>
                <VentrixFinancialMetric
                  label="Minimum Ticket"
                  amountEc={currentPitch.minInvestmentEc}
                />
              </div>

              <div className="border-border flex flex-wrap gap-4 border-t pt-3 text-xs">
                {currentPitch.demoUrl ? (
                  <a
                    href={currentPitch.demoUrl}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-primary inline-flex items-center gap-1 font-medium hover:underline"
                  >
                    Open MVP / Demo
                    <ExternalLink className="h-3 w-3" />
                  </a>
                ) : null}
                {currentPitch.deckUrl ? (
                  <a
                    href={currentPitch.deckUrl}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-primary inline-flex items-center gap-1 font-medium hover:underline"
                  >
                    Open Pitch Deck
                    <ExternalLink className="h-3 w-3" />
                  </a>
                ) : null}
              </div>
            </div>
          ) : (
            <VentrixEmptyState
              title="Stage Standby"
              description="Waiting for the administrator to start or advance to the next finalist pitch."
            />
          )}
        </VentrixPanel>

        {/* Right: Wallet & Market State */}
        <VentrixPanel
          title="Wallet & Market State"
          subtitle="Authoritative PostgreSQL balances"
          action={<Wallet className="text-primary h-4 w-4" />}
        >
          <div className="space-y-3 text-sm">
            <div className="border-border flex items-center justify-between border-b pb-2">
              <span className="text-muted-foreground text-xs">
                Available EC
              </span>
              <span className="tabular-financial text-positive font-mono text-base font-bold">
                {wallet.availableEc.toFixed(2)} EC
              </span>
            </div>
            <div className="border-border flex items-center justify-between border-b pb-2">
              <span className="text-muted-foreground text-xs">Reserved EC</span>
              <span className="tabular-financial text-warning font-mono font-bold">
                {wallet.reservedEc.toFixed(2)} EC
              </span>
            </div>
            <div className="border-border flex items-center justify-between border-b pb-2">
              <span className="text-muted-foreground text-xs">
                Settled Outflow
              </span>
              <span className="tabular-financial font-mono font-semibold">
                {wallet.acceptedInvestmentsTotal.toFixed(2)} EC
              </span>
            </div>
            <div className="border-border flex items-center justify-between border-b pb-2">
              <span className="text-muted-foreground text-xs">
                Own Remaining Equity
              </span>
              <span className="tabular-financial text-primary font-mono font-semibold">
                {wallet.ownRemainingEquityPct !== null
                  ? `${wallet.ownRemainingEquityPct.toFixed(2)}%`
                  : "N/A"}
              </span>
            </div>

            {totalCapital > 0 ? (
              <div className="space-y-1.5 pt-1">
                <div className="text-muted-foreground flex justify-between font-mono text-[10px] uppercase">
                  <span>Capital Allocation</span>
                  <span>{totalCapital.toFixed(0)} EC</span>
                </div>
                <div className="bg-surface-3 flex h-2 w-full overflow-hidden rounded-full">
                  <div
                    className="bg-positive h-full"
                    style={{
                      width: `${(wallet.availableEc / totalCapital) * 100}%`,
                    }}
                  />
                  <div
                    className="bg-warning h-full"
                    style={{
                      width: `${(wallet.reservedEc / totalCapital) * 100}%`,
                    }}
                  />
                  <div
                    className="bg-primary h-full"
                    style={{
                      width: `${(wallet.acceptedInvestmentsTotal / totalCapital) * 100}%`,
                    }}
                  />
                </div>
              </div>
            ) : null}

            <div className="border-border grid grid-cols-2 gap-2 border-t pt-3 text-xs">
              <div className="border-border bg-surface-2 rounded border px-2.5 py-2">
                <span className="text-muted-foreground block text-[10px] uppercase">
                  Pending Outgoing
                </span>
                <span className="tabular-financial font-mono font-semibold">
                  {pendingOutgoingCount}
                </span>
              </div>
              <div className="border-border bg-surface-2 rounded border px-2.5 py-2">
                <span className="text-muted-foreground block text-[10px] uppercase">
                  Pending Incoming
                </span>
                <span className="tabular-financial font-mono font-semibold">
                  {pendingIncomingCount}
                </span>
              </div>
            </div>
          </div>
        </VentrixPanel>
      </div>

      {/* Bottom: Order Ticket + Orderbooks */}
      <div className="grid gap-6 lg:grid-cols-2">
        <VentrixPanel
          title="Place Investment Offer"
          subtitle="Reserves EC atomically from Available EC into Reserved EC."
          action={<TrendingUp className="text-primary h-4 w-4" />}
        >
          {!currentPitch || isSelfPitching ? (
            <VentrixEmptyState
              title={
                isSelfPitching ? "Self-Investment Disabled" : "Trading Closed"
              }
              description={
                isSelfPitching
                  ? "Self-investment is disabled while your startup is on stage."
                  : "No startup is currently on stage. Trading opens only during the active startup's NEGOTIATE window."
              }
            />
          ) : (
            <form onSubmit={handlePlaceOffer} className="space-y-4">
              <div className="border-border bg-surface-2 rounded-lg border p-3 text-xs">
                <span className="text-muted-foreground block font-mono text-[10px] uppercase">
                  Current Tradable Startup
                </span>
                <span className="text-foreground mt-1 block font-semibold">
                  {currentPitch.name} ({currentPitch.teamName}) — Rem:{" "}
                  {currentPitch.remainingEquityPct}%, Min:{" "}
                  {currentPitch.minInvestmentEc} EC
                </span>
              </div>
              <div className="grid gap-3 sm:grid-cols-2">
                <div className="space-y-1.5">
                  <label
                    htmlFor="offer-amount"
                    className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase"
                  >
                    Amount (EC)
                  </label>
                  <Input
                    id="offer-amount"
                    type="number"
                    step="0.01"
                    min="1"
                    value={amountEc}
                    onChange={(e) => setAmountEc(e.target.value)}
                    disabled={busy}
                    required
                    className="tabular-financial bg-surface-2 border-border font-mono"
                  />
                </div>
                <div className="space-y-1.5">
                  <label
                    htmlFor="offer-equity"
                    className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase"
                  >
                    Requested Equity (%)
                  </label>
                  <Input
                    id="offer-equity"
                    type="number"
                    step="0.01"
                    min="0.01"
                    max="49"
                    value={requestedEquityPct}
                    onChange={(e) => setRequestedEquityPct(e.target.value)}
                    disabled={busy}
                    required
                    className="tabular-financial bg-surface-2 border-border font-mono"
                  />
                </div>
              </div>
              {impliedEquity !== null ? (
                <p className="text-muted-foreground font-mono text-[11px]">
                  Implied proportional equity at post-money:{" "}
                  {impliedEquity.toFixed(2)}%
                </p>
              ) : null}
              <div className="space-y-1.5">
                <label
                  htmlFor="offer-rationale"
                  className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase"
                >
                  Investment Rationale (&ge; 15 chars)
                </label>
                <Input
                  id="offer-rationale"
                  value={rationaleText}
                  onChange={(e) => setRationaleText(e.target.value)}
                  disabled={busy}
                  placeholder="Strategic thesis for this investment..."
                  required
                  className="bg-surface-2 border-border"
                />
              </div>
              <Button
                type="submit"
                disabled={!isNegotiateOpen || busy}
                className="bg-primary text-primary-foreground hover:bg-primary/90 w-full font-semibold"
              >
                {busy
                  ? "Submitting..."
                  : isNegotiateOpen
                    ? "Place Offer"
                    : `Market Closed (${arena.pitchStage})`}
              </Button>
            </form>
          )}
        </VentrixPanel>

        <div className="space-y-6">
          <VentrixPanel
            title={`Incoming Offers (${offers.incoming.length})`}
            subtitle="Founder-side cap-table offers (CEO accepts or rejects)."
          >
            {offers.incoming.length === 0 ? (
              <p className="text-muted-foreground text-xs">
                No incoming offers yet.
              </p>
            ) : (
              <div className="space-y-2.5 text-sm">
                {offers.incoming.map((o) => (
                  <div
                    key={o.id}
                    className="border-border bg-surface-2 flex flex-wrap items-center justify-between gap-2 rounded-lg border p-3"
                  >
                    <div>
                      <p className="tabular-financial text-foreground font-mono text-xs font-semibold">
                        {o.investorTeamName ?? "Investor"}: {o.amountEc} EC for{" "}
                        {o.requestedEquityPct}%
                      </p>
                      <p className="text-muted-foreground mt-0.5 text-xs">
                        Status: {o.status} &middot; {o.rationaleText}
                      </p>
                    </div>
                    {o.status === "PENDING" &&
                    isNegotiateOpen &&
                    o.targetStartupId === activeTargetId &&
                    teamRole === "CEO" ? (
                      <div className="flex gap-2">
                        <Button
                          type="button"
                          size="sm"
                          disabled={busy}
                          onClick={() => handleAccept(o.id)}
                          className="bg-positive text-background hover:bg-positive/90 h-7 text-xs font-semibold"
                        >
                          Accept
                        </Button>
                        <Button
                          type="button"
                          size="sm"
                          variant="outline"
                          disabled={busy}
                          onClick={() => handleWithdrawOrReject(o.id)}
                          className="border-border bg-surface-1 hover:bg-surface-3 h-7 text-xs"
                        >
                          Reject
                        </Button>
                      </div>
                    ) : o.status === "PENDING" &&
                      isNegotiateOpen &&
                      o.targetStartupId === activeTargetId ? (
                      <VentrixStatus
                        label="Read-only (CEO authority required)"
                        tone="neutral"
                      />
                    ) : (
                      <VentrixStatus
                        label={o.status}
                        tone={
                          o.status === "ACCEPTED"
                            ? "positive"
                            : o.status === "PENDING"
                              ? "warning"
                              : "neutral"
                        }
                      />
                    )}
                  </div>
                ))}
              </div>
            )}
          </VentrixPanel>

          <VentrixPanel
            title={`Outgoing Offers (${offers.outgoing.length})`}
            subtitle="Investor-side pending and settled positions."
          >
            {offers.outgoing.length === 0 ? (
              <p className="text-muted-foreground text-xs">
                No outgoing offers yet.
              </p>
            ) : (
              <div className="space-y-2.5 text-sm">
                {offers.outgoing.map((o) => (
                  <div
                    key={o.id}
                    className="border-border bg-surface-2 flex flex-wrap items-center justify-between gap-2 rounded-lg border p-3"
                  >
                    <div>
                      <p className="tabular-financial text-foreground font-mono text-xs font-semibold">
                        {o.targetStartupName}: {o.amountEc} EC for{" "}
                        {o.requestedEquityPct}%
                      </p>
                      <p className="text-muted-foreground mt-0.5 text-xs">
                        Status: {o.status} &middot; {o.rationaleText}
                      </p>
                    </div>
                    {o.status === "PENDING" &&
                    isNegotiateOpen &&
                    o.targetStartupId === activeTargetId ? (
                      <Button
                        type="button"
                        size="sm"
                        variant="outline"
                        disabled={busy}
                        onClick={() => handleWithdrawOrReject(o.id)}
                        className="border-border bg-surface-1 hover:bg-surface-3 h-7 text-xs"
                      >
                        Withdraw
                      </Button>
                    ) : (
                      <VentrixStatus
                        label={o.status}
                        tone={
                          o.status === "ACCEPTED"
                            ? "positive"
                            : o.status === "PENDING"
                              ? "warning"
                              : "neutral"
                        }
                      />
                    )}
                  </div>
                ))}
              </div>
            )}
          </VentrixPanel>
        </div>
      </div>
    </div>
  );
}
