"use client";

import { useState, type ReactNode } from "react";
import Link from "next/link";
import { Lock, Menu, X } from "lucide-react";
import { cn } from "@/lib/utils";
import { VentrixStatus, VentrixWordmark } from "@/components/ventrix";

export interface VentrixNavItem {
  readonly href: string;
  readonly label: string;
  readonly active?: boolean;
  readonly disabled?: boolean;
  readonly disabledReason?: string;
}

export function VentrixShell({
  navItems = [],
  phaseLabel,
  identityLabel,
  rightSlot,
  children,
}: Readonly<{
  navItems?: readonly VentrixNavItem[];
  phaseLabel?: string;
  identityLabel?: string;
  rightSlot?: ReactNode;
  children: ReactNode;
}>) {
  const [mobileOpen, setMobileOpen] = useState(false);

  return (
    <div className="bg-background text-foreground flex min-h-screen flex-col">
      <header className="bg-surface-1/95 border-border sticky top-0 z-30 border-b backdrop-blur-sm">
        <div className="mx-auto flex max-w-7xl items-center justify-between gap-3 px-4 py-2.5 sm:px-6">
          <div className="flex min-w-0 items-center gap-5">
            <Link href="/" className="focus-visible:outline-ring shrink-0">
              <VentrixWordmark />
            </Link>
            {navItems.length > 0 && (
              <nav
                aria-label="Primary Navigation"
                className="hidden flex-wrap items-center gap-1 md:flex"
              >
                {navItems.map((item) => {
                  if (item.disabled) {
                    return (
                      <span
                        key={item.href}
                        aria-disabled="true"
                        title={
                          item.disabledReason ?? "Unavailable in current phase"
                        }
                        className="text-muted-foreground/60 inline-flex cursor-not-allowed items-center gap-1 rounded-[6px] px-2.5 py-1.5 text-xs font-medium"
                      >
                        <Lock className="h-3 w-3 shrink-0" />
                        {item.label}
                      </span>
                    );
                  }
                  const active = item.active ?? false;
                  return (
                    <Link
                      key={item.href}
                      href={item.href}
                      aria-current={active ? "page" : undefined}
                      className={cn(
                        "rounded-[6px] px-2.5 py-1.5 text-xs font-medium transition-colors",
                        active
                          ? "bg-surface-3 text-cyan-300"
                          : "text-muted-foreground hover:bg-surface-2 hover:text-foreground"
                      )}
                    >
                      {item.label}
                    </Link>
                  );
                })}
              </nav>
            )}
          </div>

          <div className="hidden flex-wrap items-center gap-2 md:flex">
            {phaseLabel && <VentrixStatus label={phaseLabel} tone="accent" />}
            {identityLabel && (
              <VentrixStatus label={identityLabel} tone="neutral" />
            )}
            {rightSlot}
          </div>

          <button
            type="button"
            aria-label={
              mobileOpen ? "Close navigation menu" : "Open navigation menu"
            }
            aria-expanded={mobileOpen}
            onClick={() => setMobileOpen((prev) => !prev)}
            className="border-border bg-surface-2 text-foreground inline-flex h-8 w-8 items-center justify-center rounded-md border md:hidden"
          >
            {mobileOpen ? (
              <X className="h-4 w-4" />
            ) : (
              <Menu className="h-4 w-4" />
            )}
          </button>
        </div>

        {mobileOpen && (
          <div className="border-border bg-surface-1 border-t px-4 py-3 md:hidden">
            <div className="flex flex-wrap items-center gap-2 pb-3">
              {phaseLabel && <VentrixStatus label={phaseLabel} tone="accent" />}
              {identityLabel && (
                <VentrixStatus label={identityLabel} tone="neutral" />
              )}
            </div>
            {navItems.length > 0 && (
              <nav aria-label="Mobile Navigation" className="grid gap-1 pb-3">
                {navItems.map((item) => {
                  if (item.disabled) {
                    return (
                      <div
                        key={item.href}
                        aria-disabled="true"
                        className="text-muted-foreground/60 flex items-center justify-between rounded-md px-3 py-2 text-xs"
                      >
                        <span className="inline-flex items-center gap-1.5">
                          <Lock className="h-3 w-3" />
                          {item.label}
                        </span>
                        {item.disabledReason ? (
                          <span className="font-mono text-[10px]">
                            {item.disabledReason}
                          </span>
                        ) : null}
                      </div>
                    );
                  }
                  const active = item.active ?? false;
                  return (
                    <Link
                      key={item.href}
                      href={item.href}
                      onClick={() => setMobileOpen(false)}
                      aria-current={active ? "page" : undefined}
                      className={cn(
                        "rounded-md px-3 py-2 text-xs font-medium",
                        active
                          ? "bg-surface-3 text-cyan-300"
                          : "text-muted-foreground hover:bg-surface-2 hover:text-foreground"
                      )}
                    >
                      {item.label}
                    </Link>
                  );
                })}
              </nav>
            )}
            {rightSlot ? (
              <div className="border-border border-t pt-3">{rightSlot}</div>
            ) : null}
          </div>
        )}
      </header>
      <main className="mx-auto w-full max-w-7xl flex-1 px-4 py-6 sm:px-6">
        {children}
      </main>
    </div>
  );
}
