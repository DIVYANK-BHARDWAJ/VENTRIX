"use client";

import type { ReactNode } from "react";
import {
  AlertTriangle,
  CheckCircle2,
  Info,
  Radio,
  XCircle,
} from "lucide-react";
import { cn } from "@/lib/utils";

export function VentrixWordmark({
  compact = false,
}: Readonly<{ compact?: boolean }>) {
  return (
    <div className="flex items-center gap-2.5">
      <svg
        width="24"
        height="24"
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="shrink-0"
      >
        <rect
          x="1"
          y="1"
          width="22"
          height="22"
          rx="5"
          stroke="#22D3EE"
          strokeWidth="1.5"
          fill="#0F1318"
        />
        <path
          d="M6.5 7L12 17.5L17.5 7"
          stroke="#F1F5F9"
          strokeWidth="2"
          strokeLinecap="square"
          strokeLinejoin="miter"
        />
        <circle cx="12" cy="7" r="1.5" fill="#22D3EE" />
      </svg>
      <div className="flex items-baseline gap-2">
        <span className="text-foreground font-sans text-sm font-bold tracking-[0.14em]">
          VENTRIX
        </span>
        {!compact && (
          <span className="text-muted-foreground hidden font-mono text-[10px] tracking-[0.16em] uppercase sm:inline">
            EQUITY WARS
          </span>
        )}
      </div>
    </div>
  );
}

export function VentrixPanel({
  title,
  subtitle,
  action,
  children,
  className,
  accentTop = false,
}: Readonly<{
  title?: string;
  subtitle?: string;
  action?: ReactNode;
  children: ReactNode;
  className?: string;
  accentTop?: boolean;
}>) {
  return (
    <section
      className={cn(
        "bg-surface-1 border-border rounded-[10px] border",
        accentTop && "border-t-2 border-t-cyan-400/70",
        className
      )}
    >
      {(title || subtitle || action) && (
        <header className="border-border flex flex-wrap items-center justify-between gap-3 border-b px-4 py-3">
          <div className="min-w-0">
            {title && (
              <h2 className="text-foreground truncate text-sm font-semibold tracking-tight">
                {title}
              </h2>
            )}
            {subtitle && (
              <p className="text-muted-foreground mt-0.5 truncate text-xs">
                {subtitle}
              </p>
            )}
          </div>
          {action && <div className="shrink-0">{action}</div>}
        </header>
      )}
      <div className="p-4">{children}</div>
    </section>
  );
}

export function VentrixSection({
  label,
  title,
  right,
  children,
  className,
}: Readonly<{
  label?: string;
  title?: string;
  right?: ReactNode;
  children: ReactNode;
  className?: string;
}>) {
  return (
    <div className={cn("space-y-3", className)}>
      {(label || title || right) && (
        <div className="flex flex-wrap items-end justify-between gap-2">
          <div>
            {label && (
              <p className="font-mono text-[11px] font-medium tracking-[0.12em] text-cyan-400 uppercase">
                {label}
              </p>
            )}
            {title && (
              <h3 className="text-foreground text-base font-semibold tracking-tight">
                {title}
              </h3>
            )}
          </div>
          {right}
        </div>
      )}
      {children}
    </div>
  );
}

export type VentrixTone =
  "neutral" | "accent" | "positive" | "negative" | "warning" | "strategic";

const TONE_MAP: Record<VentrixTone, string> = {
  neutral: "border-border bg-surface-2 text-text-secondary",
  accent: "border-cyan-500/40 bg-cyan-500/10 text-cyan-300",
  positive: "border-emerald-500/40 bg-emerald-500/10 text-emerald-300",
  negative: "border-red-500/40 bg-red-500/10 text-red-300",
  warning: "border-amber-500/40 bg-amber-500/10 text-amber-300",
  strategic: "border-violet-500/40 bg-violet-500/10 text-violet-300",
};

export function VentrixStatus({
  label,
  tone = "neutral",
  className,
}: Readonly<{
  label: string;
  tone?: VentrixTone;
  className?: string;
}>) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1.5 rounded-[6px] border px-2 py-0.5 font-mono text-[11px] font-medium tracking-wider uppercase",
        TONE_MAP[tone],
        className
      )}
    >
      {label}
    </span>
  );
}

export function VentrixLiveBadge({
  label = "LIVE",
  active = true,
}: Readonly<{
  label?: string;
  active?: boolean;
}>) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1.5 rounded-[6px] border px-2.5 py-0.5 font-mono text-[11px] font-semibold tracking-widest uppercase",
        active
          ? "border-cyan-400/50 bg-cyan-500/15 text-cyan-300 shadow-[0_0_12px_rgba(34,211,238,0.18)]"
          : "border-border bg-surface-2 text-muted-foreground"
      )}
    >
      <Radio className={cn("h-3 w-3", active && "animate-pulse")} />
      {label}
    </span>
  );
}

export function VentrixMetric({
  label,
  value,
  subtext,
  tone = "neutral",
}: Readonly<{
  label: string;
  value: string | number;
  subtext?: string;
  tone?: VentrixTone;
}>) {
  const valueColor =
    tone === "positive"
      ? "text-emerald-400"
      : tone === "negative"
        ? "text-red-400"
        : tone === "warning"
          ? "text-amber-400"
          : tone === "accent"
            ? "text-cyan-300"
            : "text-foreground";

  return (
    <div className="bg-surface-2 border-border rounded-[8px] border px-3.5 py-2.5">
      <p className="text-muted-foreground font-mono text-[10px] tracking-[0.12em] uppercase">
        {label}
      </p>
      <p
        className={cn(
          "tabular-financial mt-1 text-lg font-semibold tracking-tight",
          valueColor
        )}
      >
        {value}
      </p>
      {subtext && (
        <p className="text-muted-foreground mt-0.5 text-[11px]">{subtext}</p>
      )}
    </div>
  );
}

export function VentrixFinancialMetric({
  label,
  amountEc,
  suffix = "EC",
  tone = "neutral",
}: Readonly<{
  label: string;
  amountEc: number;
  suffix?: string;
  tone?: VentrixTone;
}>) {
  return (
    <VentrixMetric
      label={label}
      value={`${amountEc.toFixed(2)} ${suffix}`}
      tone={tone}
    />
  );
}

export function VentrixTimer({
  label = "TIME REMAINING",
  remainingMs,
  urgentThresholdMs = 20_000,
}: Readonly<{
  label?: string;
  remainingMs: number;
  urgentThresholdMs?: number;
}>) {
  const safeMs = Math.max(0, remainingMs);
  const totalSec = Math.ceil(safeMs / 1000);
  const min = Math.floor(totalSec / 60);
  const sec = totalSec % 60;
  const formatted = `${String(min).padStart(2, "0")}:${String(sec).padStart(2, "0")}`;
  const isUrgent = safeMs > 0 && safeMs <= urgentThresholdMs;
  const isExpired = safeMs === 0;

  return (
    <div
      className={cn(
        "rounded-[8px] border px-3.5 py-2 transition-colors",
        isExpired
          ? "border-red-500/40 bg-red-500/10"
          : isUrgent
            ? "border-amber-500/50 bg-amber-500/10"
            : "border-border bg-surface-2"
      )}
    >
      <p className="text-muted-foreground font-mono text-[10px] tracking-[0.12em] uppercase">
        {label}
      </p>
      <p
        className={cn(
          "tabular-financial mt-0.5 w-[5.5ch] text-2xl font-bold tracking-tight",
          isExpired
            ? "text-red-400"
            : isUrgent
              ? "text-amber-300"
              : "text-cyan-300"
        )}
      >
        {formatted}
      </p>
    </div>
  );
}

export function VentrixProgress({
  value,
  max = 100,
  tone = "accent",
}: Readonly<{
  value: number;
  max?: number;
  tone?: VentrixTone;
}>) {
  const pct = max > 0 ? Math.min(100, Math.max(0, (value / max) * 100)) : 0;
  const barColor =
    tone === "positive"
      ? "bg-emerald-400"
      : tone === "negative"
        ? "bg-red-400"
        : tone === "warning"
          ? "bg-amber-400"
          : "bg-cyan-400";

  return (
    <div className="bg-surface-3 h-1.5 w-full overflow-hidden rounded-full">
      <div
        className={cn("h-full transition-all duration-300", barColor)}
        style={{ width: `${pct}%` }}
      />
    </div>
  );
}

export function VentrixEmptyState({
  title,
  description,
  action,
}: Readonly<{
  title: string;
  description: string;
  action?: ReactNode;
}>) {
  return (
    <div className="border-border bg-surface-2/50 flex flex-col items-center justify-center rounded-[10px] border border-dashed px-6 py-10 text-center">
      <Info className="text-muted-foreground mb-2 h-5 w-5" />
      <p className="text-foreground text-sm font-medium">{title}</p>
      <p className="text-muted-foreground mt-1 max-w-md text-xs">
        {description}
      </p>
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
}

export function VentrixErrorState({
  title = "Operation Blocked",
  message,
}: Readonly<{
  title?: string;
  message: string;
}>) {
  return (
    <div
      role="alert"
      className="flex items-start gap-2.5 rounded-[8px] border border-red-500/40 bg-red-500/10 px-3.5 py-2.5 text-xs text-red-200"
    >
      <XCircle className="mt-0.5 h-4 w-4 shrink-0 text-red-400" />
      <div>
        <p className="font-semibold text-red-300">{title}</p>
        <p className="mt-0.5 text-red-200/90">{message}</p>
      </div>
    </div>
  );
}

export function VentrixSuccessState({
  message,
}: Readonly<{ message: string }>) {
  return (
    <div className="flex items-center gap-2 rounded-[8px] border border-emerald-500/40 bg-emerald-500/10 px-3.5 py-2.5 text-xs text-emerald-200">
      <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-400" />
      <span>{message}</span>
    </div>
  );
}

export function VentrixWarningBanner({
  title,
  message,
}: Readonly<{
  title: string;
  message: string;
}>) {
  return (
    <div className="flex items-start gap-2.5 rounded-[8px] border border-amber-500/40 bg-amber-500/10 px-3.5 py-2.5 text-xs text-amber-200">
      <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0 text-amber-400" />
      <div>
        <p className="font-semibold text-amber-300">{title}</p>
        <p className="mt-0.5 text-amber-200/90">{message}</p>
      </div>
    </div>
  );
}

export function VentrixLoadingState({ rows = 3 }: Readonly<{ rows?: number }>) {
  return (
    <div className="space-y-3" aria-busy="true" aria-label="Loading">
      {Array.from({ length: rows }, (_, i) => (
        <div
          key={i}
          className="bg-surface-2 border-border h-14 animate-pulse rounded-[8px] border"
        />
      ))}
    </div>
  );
}
