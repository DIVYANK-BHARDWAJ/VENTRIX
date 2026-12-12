"use client";

import { useCallback, useEffect, useRef, useState } from "react";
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
import {
  broadcastArenaHint,
  subscribeArenaBroadcast,
} from "@/modules/realtime/client/arena-channel";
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
      setArena(res.data.arena);
      setWallet(res.data.wallet);
      setOffers(res.data.offers);
      const t = Date.now();
      setSyncClientMs(t);
      setNowMs(t);
    }
  }, []);

  useEffect(() => {
    const unsubscribe = subscribeArenaBroadcast(() => {
      void reconcile();
    });
    const onFocus = () => void reconcile();
    const onOnline = () => void reconcile();
    const onVisibility = () => {
      if (document.visibilityState === "visible") {
        void reconcile();
      }
    };

    window.addEventListener("focus", onFocus);
    window.addEventListener("online", onOnline);
    document.addEventListener("visibilitychange", onVisibility);

    const reconcileTimer = setInterval(() => {
      void reconcile();
    }, 15000);

    const tickTimer = setInterval(() => {
      setNowMs(Date.now());
    }, 1000);

    return () => {
      unsubscribe();
      window.removeEventListener("focus", onFocus);
      window.removeEventListener("online", onOnline);
      document.removeEventListener("visibilitychange", onVisibility);
      clearInterval(reconcileTimer);
      clearInterval(tickTimer);
    };
  }, [reconcile]);

  if (wallet.teamStatus !== "QUALIFIED_R3") {
    return (
      <Card>
        <CardHeader>
          <div className="flex items-center justify-between gap-2">
            <Badge variant="outline">Round 3 — The Equity Arena</Badge>
            <Badge variant="destructive">{wallet.teamStatus}</Badge>
          </div>
          <CardTitle className="text-xl font-bold">
            Equity Arena Trading Locked
          </CardTitle>
          <CardDescription>
            Team {wallet.teamName} ({wallet.teamStatus}) is not a Round 3
            finalist (QUALIFIED_R3).
          </CardDescription>
        </CardHeader>
      </Card>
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
      {/* Top Bar: Current Pitch + Server-Authoritative Timer */}
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex flex-wrap items-center gap-2">
              <Badge variant="secondary">Live Equity Arena</Badge>
              <Badge variant="outline">
                Pitch Slot: {arena.pitchSequencePosition} /{" "}
                {arena.totalFinalists}
              </Badge>
              <Badge variant="outline">
                {getPitchStageLabel(arena.pitchStage)}
              </Badge>
            </div>
            <div className="flex items-center gap-2">
              <Badge
                variant={
                  arena.walletsFrozen
                    ? "destructive"
                    : isNegotiateOpen
                      ? "default"
                      : "secondary"
                }
              >
                {marketWindowLabel}
              </Badge>
              <span
                aria-label="Pitch countdown timer"
                className="bg-muted rounded-md px-3 py-1 font-mono text-base font-bold"
              >
                {formatCountdown(remainingSec)}
              </span>
            </div>
          </div>
          <CardTitle className="text-2xl font-bold">
            {currentPitch
              ? `On Stage: ${currentPitch.name} (${currentPitch.teamName})`
              : "Arena Stage Standby — Awaiting Next Pitch"}
          </CardTitle>
          <CardDescription>
            Server time: {arena.serverNow} &middot; Team {wallet.teamName} (
            {teamRole})
          </CardDescription>
        </CardHeader>
      </Card>

      {error ? (
        <p role="alert" className="text-destructive text-sm font-medium">
          {error}
        </p>
      ) : null}
      {statusMsg ? (
        <p
          role="status"
          className="text-sm font-medium text-emerald-600 dark:text-emerald-400"
        >
          {statusMsg}
        </p>
      ) : null}

      <div className="grid gap-6 lg:grid-cols-3">
        {/* Left/Center: Current Pitch Startup Detail */}
        <Card className="lg:col-span-2">
          <CardHeader>
            <CardTitle className="text-lg">
              {currentPitch
                ? isSelfPitching
                  ? "Founder Self-Pitch Mode — Your Startup Is Live"
                  : `Startup Dossier — ${currentPitch.name}`
                : "No Active Pitch on Stage"}
            </CardTitle>
            {currentPitch?.tagline ? (
              <CardDescription>{currentPitch.tagline}</CardDescription>
            ) : null}
          </CardHeader>
          <Separator />
          <CardContent className="space-y-4 pt-4 text-sm">
            {currentPitch ? (
              <>
                {isSelfPitching ? (
                  <p
                    role="status"
                    className="rounded-md border border-sky-500/40 bg-sky-500/10 p-3 font-medium"
                  >
                    Your team is currently pitching. Self-investment is blocked;
                    monitor incoming offers below.
                  </p>
                ) : null}
                <p className="text-muted-foreground">
                  {currentPitch.description}
                </p>
                <div className="grid gap-3 sm:grid-cols-3">
                  <div className="rounded-md border p-2.5">
                    <span className="text-muted-foreground block text-xs">
                      Post-Money Valuation
                    </span>
                    <span className="font-semibold">
                      {currentPitch.postMoneyVal.toFixed(2)} EC
                    </span>
                  </div>
                  <div className="rounded-md border p-2.5">
                    <span className="text-muted-foreground block text-xs">
                      Remaining Equity Pool
                    </span>
                    <span className="font-semibold">
                      {currentPitch.remainingEquityPct.toFixed(2)}% (of{" "}
                      {currentPitch.maxEquityPct.toFixed(2)}%)
                    </span>
                  </div>
                  <div className="rounded-md border p-2.5">
                    <span className="text-muted-foreground block text-xs">
                      Minimum Ticket
                    </span>
                    <span className="font-semibold">
                      {currentPitch.minInvestmentEc.toFixed(2)} EC
                    </span>
                  </div>
                </div>
                <div className="flex flex-wrap gap-4 text-xs">
                  {currentPitch.demoUrl ? (
                    <a
                      href={currentPitch.demoUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-primary font-medium underline"
                    >
                      Open MVP / Demo
                    </a>
                  ) : null}
                  {currentPitch.deckUrl ? (
                    <a
                      href={currentPitch.deckUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-primary font-medium underline"
                    >
                      Open Pitch Deck
                    </a>
                  ) : null}
                </div>
              </>
            ) : (
              <p className="text-muted-foreground">
                Waiting for the administrator to start or advance to the next
                finalist pitch.
              </p>
            )}
          </CardContent>
        </Card>

        {/* Right: Wallet / Market Panel */}
        <Card>
          <CardHeader>
            <CardTitle className="text-lg">Wallet &amp; Market State</CardTitle>
            <CardDescription>Authoritative PostgreSQL balances</CardDescription>
          </CardHeader>
          <Separator />
          <CardContent className="space-y-3 pt-4 text-sm">
            <div className="flex justify-between">
              <span className="text-muted-foreground">Available EC</span>
              <span className="font-bold">
                {wallet.availableEc.toFixed(2)} EC
              </span>
            </div>
            <div className="flex justify-between">
              <span className="text-muted-foreground">Reserved EC</span>
              <span className="font-bold">
                {wallet.reservedEc.toFixed(2)} EC
              </span>
            </div>
            <div className="flex justify-between">
              <span className="text-muted-foreground">Settled Outflow</span>
              <span className="font-semibold">
                {wallet.acceptedInvestmentsTotal.toFixed(2)} EC
              </span>
            </div>
            <div className="flex justify-between">
              <span className="text-muted-foreground">
                Own Remaining Equity
              </span>
              <span className="font-semibold">
                {wallet.ownRemainingEquityPct !== null
                  ? `${wallet.ownRemainingEquityPct.toFixed(2)}%`
                  : "N/A"}
              </span>
            </div>
            <Separator />
            <div className="flex justify-between text-xs">
              <span className="text-muted-foreground">Pending Outgoing</span>
              <span>{pendingOutgoingCount}</span>
            </div>
            <div className="flex justify-between text-xs">
              <span className="text-muted-foreground">Pending Incoming</span>
              <span>{pendingIncomingCount}</span>
            </div>
          </CardContent>
        </Card>
      </div>

      {/* Bottom: Investor Form + Offer Feeds */}
      <div className="grid gap-6 lg:grid-cols-2">
        <Card>
          <CardHeader>
            <CardTitle className="text-base">Place Investment Offer</CardTitle>
            <CardDescription>
              Reserves EC atomically from Available EC into Reserved EC.
            </CardDescription>
          </CardHeader>
          <Separator />
          <CardContent className="pt-4">
            {!currentPitch || isSelfPitching ? (
              <p className="text-muted-foreground text-sm">
                {isSelfPitching
                  ? "Self-investment is disabled while your startup is on stage."
                  : "No startup is currently on stage. Trading opens only during the active startup's NEGOTIATE window."}
              </p>
            ) : (
              <form onSubmit={handlePlaceOffer} className="space-y-3">
                <div className="rounded-md border p-2.5 text-sm">
                  <span className="text-muted-foreground block text-xs">
                    Current Tradable Startup
                  </span>
                  <span className="font-medium">
                    {currentPitch.name} ({currentPitch.teamName}) — Rem:{" "}
                    {currentPitch.remainingEquityPct}%, Min:{" "}
                    {currentPitch.minInvestmentEc} EC
                  </span>
                </div>
                <div className="grid gap-3 sm:grid-cols-2">
                  <div className="space-y-1">
                    <label
                      htmlFor="offer-amount"
                      className="text-sm font-medium"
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
                    />
                  </div>
                  <div className="space-y-1">
                    <label
                      htmlFor="offer-equity"
                      className="text-sm font-medium"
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
                    />
                  </div>
                </div>
                {impliedEquity !== null ? (
                  <p className="text-muted-foreground text-xs">
                    Implied proportional equity at post-money:{" "}
                    {impliedEquity.toFixed(2)}%
                  </p>
                ) : null}
                <div className="space-y-1">
                  <label
                    htmlFor="offer-rationale"
                    className="text-sm font-medium"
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
                  />
                </div>
                <Button type="submit" disabled={!isNegotiateOpen || busy}>
                  {busy
                    ? "Submitting..."
                    : isNegotiateOpen
                      ? "Place Offer"
                      : `Market Closed (${arena.pitchStage})`}
                </Button>
              </form>
            )}
          </CardContent>
        </Card>

        <div className="space-y-6">
          <Card>
            <CardHeader>
              <CardTitle className="text-base">
                Incoming Offers ({offers.incoming.length})
              </CardTitle>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-2 pt-4 text-sm">
              {offers.incoming.length === 0 ? (
                <p className="text-muted-foreground">No incoming offers yet.</p>
              ) : (
                offers.incoming.map((o) => (
                  <div
                    key={o.id}
                    className="flex flex-wrap items-center justify-between gap-2 rounded-md border p-2.5"
                  >
                    <div>
                      <p className="font-medium">
                        {o.investorTeamName ?? "Investor"}: {o.amountEc} EC for{" "}
                        {o.requestedEquityPct}%
                      </p>
                      <p className="text-muted-foreground text-xs">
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
                        >
                          Accept
                        </Button>
                        <Button
                          type="button"
                          size="sm"
                          variant="outline"
                          disabled={busy}
                          onClick={() => handleWithdrawOrReject(o.id)}
                        >
                          Reject
                        </Button>
                      </div>
                    ) : o.status === "PENDING" &&
                      isNegotiateOpen &&
                      o.targetStartupId === activeTargetId ? (
                      <span className="text-muted-foreground text-xs">
                        Read-only (CEO authority required)
                      </span>
                    ) : null}
                  </div>
                ))
              )}
            </CardContent>
          </Card>

          <Card>
            <CardHeader>
              <CardTitle className="text-base">
                Outgoing Offers ({offers.outgoing.length})
              </CardTitle>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-2 pt-4 text-sm">
              {offers.outgoing.length === 0 ? (
                <p className="text-muted-foreground">No outgoing offers yet.</p>
              ) : (
                offers.outgoing.map((o) => (
                  <div
                    key={o.id}
                    className="flex flex-wrap items-center justify-between gap-2 rounded-md border p-2.5"
                  >
                    <div>
                      <p className="font-medium">
                        {o.targetStartupName}: {o.amountEc} EC for{" "}
                        {o.requestedEquityPct}%
                      </p>
                      <p className="text-muted-foreground text-xs">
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
                      >
                        Withdraw
                      </Button>
                    ) : null}
                  </div>
                ))
              )}
            </CardContent>
          </Card>
        </div>
      </div>
    </div>
  );
}
