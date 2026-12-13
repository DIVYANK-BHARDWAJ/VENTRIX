"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { ArrowRight, ShieldAlert } from "lucide-react";

export function BootstrapSetupBanner() {
  const [needsSetup, setNeedsSetup] = useState(false);

  useEffect(() => {
    let active = true;
    fetch("/api/bootstrap-status", { cache: "no-store" })
      .then((res) => (res.ok ? res.json() : null))
      .then((data: { needsSetup?: boolean } | null) => {
        if (active && data?.needsSetup === true) {
          setNeedsSetup(true);
        }
      })
      .catch(() => {
        // Ignore in offline/unit-test environments
      });
    return () => {
      active = false;
    };
  }, []);

  if (!needsSetup) {
    return null;
  }

  return (
    <div className="border-warning/40 bg-warning/10 border-b">
      <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-3 px-4 py-2.5 text-xs sm:px-6">
        <div className="text-foreground flex items-center gap-2">
          <ShieldAlert className="text-warning h-4 w-4 shrink-0" />
          <span>
            <strong>First-Time Setup Required:</strong> No active administrator
            account exists yet.
          </span>
        </div>
        <Link
          href="/setup/bootstrap-admin"
          className="bg-warning text-background hover:bg-warning/90 inline-flex items-center gap-1.5 rounded-md px-3 py-1 font-semibold transition-colors"
        >
          Initialize First Admin
          <ArrowRight className="h-3.5 w-3.5" />
        </Link>
      </div>
    </div>
  );
}
