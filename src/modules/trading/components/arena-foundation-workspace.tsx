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

export function ArenaFoundationWorkspace({
  initialWallet,
  initialOffers,
  teamRole = "CEO",
}: Readonly<{
  initialWallet: WalletSnapshot;
  initialOffers: RoundThreeOffersSnapshot;
  teamRole?: string;
}>) {
  const router = useRouter();
  const [targetStartupId, setTargetStartupId] = useState(
    initialOffers.investableStartups[0]?.startupId ?? ""
  );
  const [amountEc, setAmountEc] = useState("100");
  const [requestedEquityPct, setRequestedEquityPct] = useState("5");
  const [rationaleText, setRationaleText] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);

  if (initialWallet.teamStatus !== "QUALIFIED_R3") {
    return (
      <Card>
        <CardHeader>
          <div className="flex items-center justify-between gap-2">
            <Badge variant="outline">Round 3 — The Equity Arena</Badge>
            <Badge variant="destructive">{initialWallet.teamStatus}</Badge>
          </div>
          <CardTitle className="text-xl font-bold">
            Equity Arena Trading Locked
          </CardTitle>
          <CardDescription>
            Team {initialWallet.teamName} ({initialWallet.teamStatus}) is not a
            Round 3 finalist (QUALIFIED_R3).
          </CardDescription>
        </CardHeader>
      </Card>
    );
  }

  const isArenaLive =
    initialWallet.phase === "R3_ARENA_LIVE" && !initialWallet.walletsFrozen;
  const selectedStartup = initialOffers.investableStartups.find(
    (s) => s.startupId === targetStartupId
  );
  const impliedEquity = selectedStartup
    ? computeImpliedEquityPct(Number(amountEc), selectedStartup.postMoneyVal)
    : null;

  async function handlePlaceOffer(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);
    setStatusMsg(null);

    const parsed = investmentOfferInputSchema.safeParse({
      targetStartupId,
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

    setBusy(true);
    try {
      const res = await placeInvestmentOfferAction({
        ...parsed.data,
        idempotencyKey: crypto.randomUUID(),
      });
      if (!res.ok) {
        setError(res.message);
        return;
      }
      setRationaleText("");
      setStatusMsg("Investment offer placed and EC reserved.");
      router.refresh();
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
        router.refresh();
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
        router.refresh();
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-6">
      <Card>
        <CardHeader>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Badge variant="secondary">
              Round 3 — Equity Arena Financial Foundation
            </Badge>
            <div className="flex items-center gap-2">
              <Badge variant="outline">Phase: {initialWallet.phase}</Badge>
              <Badge
                variant={
                  initialWallet.walletsFrozen ? "destructive" : "default"
                }
              >
                {initialWallet.walletsFrozen ? "FROZEN" : "ACTIVE"}
              </Badge>
            </div>
          </div>
          <CardTitle className="text-2xl font-bold">
            {initialWallet.teamName} — Wallet &amp; Equity Escrow
          </CardTitle>
          <CardDescription>
            Authoritative server time: {initialWallet.serverNow}
          </CardDescription>
        </CardHeader>
        <Separator />
        <CardContent className="grid gap-4 pt-6 sm:grid-cols-4">
          <div className="rounded-lg border p-3">
            <span className="text-muted-foreground text-xs uppercase">
              Available EC
            </span>
            <p className="mt-1 text-lg font-bold">
              {initialWallet.availableEc.toFixed(2)} EC
            </p>
          </div>
          <div className="rounded-lg border p-3">
            <span className="text-muted-foreground text-xs uppercase">
              Reserved EC
            </span>
            <p className="mt-1 text-lg font-bold">
              {initialWallet.reservedEc.toFixed(2)} EC
            </p>
          </div>
          <div className="rounded-lg border p-3">
            <span className="text-muted-foreground text-xs uppercase">
              Settled Outflow
            </span>
            <p className="mt-1 text-lg font-bold">
              {initialWallet.acceptedInvestmentsTotal.toFixed(2)} EC
            </p>
          </div>
          <div className="rounded-lg border p-3">
            <span className="text-muted-foreground text-xs uppercase">
              Own Remaining Equity
            </span>
            <p className="mt-1 text-lg font-bold">
              {initialWallet.ownRemainingEquityPct !== null
                ? `${initialWallet.ownRemainingEquityPct.toFixed(2)}%`
                : "N/A"}
            </p>
          </div>
        </CardContent>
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
            {initialOffers.investableStartups.length === 0 ? (
              <p className="text-muted-foreground text-sm">
                No other Round 3 startups available to invest in.
              </p>
            ) : (
              <form onSubmit={handlePlaceOffer} className="space-y-3">
                <div className="space-y-1">
                  <label
                    htmlFor="target-startup"
                    className="text-sm font-medium"
                  >
                    Target Startup
                  </label>
                  <select
                    id="target-startup"
                    value={targetStartupId}
                    onChange={(e) => setTargetStartupId(e.target.value)}
                    disabled={!isArenaLive || busy}
                    className="border-input bg-background flex h-9 w-full rounded-md border px-3 py-1 text-sm"
                  >
                    {initialOffers.investableStartups.map((s) => (
                      <option key={s.startupId} value={s.startupId}>
                        {s.name} ({s.teamName}) — Rem: {s.remainingEquityPct}%,
                        Min: {s.minInvestmentEc} EC
                      </option>
                    ))}
                  </select>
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
                      disabled={!isArenaLive || busy}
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
                      disabled={!isArenaLive || busy}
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
                    disabled={!isArenaLive || busy}
                    placeholder="Strategic thesis for this investment..."
                    required
                  />
                </div>
                <Button type="submit" disabled={!isArenaLive || busy}>
                  {busy ? "Submitting..." : "Place Offer"}
                </Button>
              </form>
            )}
          </CardContent>
        </Card>

        <div className="space-y-6">
          <Card>
            <CardHeader>
              <CardTitle className="text-base">
                Incoming Offers ({initialOffers.incoming.length})
              </CardTitle>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-2 pt-4 text-sm">
              {initialOffers.incoming.length === 0 ? (
                <p className="text-muted-foreground">No incoming offers yet.</p>
              ) : (
                initialOffers.incoming.map((o) => (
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
                        Status: {o.status}
                      </p>
                    </div>
                    {o.status === "PENDING" &&
                    isArenaLive &&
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
                    ) : o.status === "PENDING" && isArenaLive ? (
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
                Outgoing Offers ({initialOffers.outgoing.length})
              </CardTitle>
            </CardHeader>
            <Separator />
            <CardContent className="space-y-2 pt-4 text-sm">
              {initialOffers.outgoing.length === 0 ? (
                <p className="text-muted-foreground">No outgoing offers yet.</p>
              ) : (
                initialOffers.outgoing.map((o) => (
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
                        Status: {o.status}
                      </p>
                    </div>
                    {o.status === "PENDING" && isArenaLive ? (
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
