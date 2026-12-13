"use client";

import { useState } from "react";
import Link from "next/link";
import { KeyRound, ShieldCheck } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixErrorState,
  VentrixPanel,
  VentrixStatus,
  VentrixSuccessState,
  VentrixWarningBanner,
} from "@/components/ventrix";
import { bootstrapFirstAdminAction } from "@/modules/staff/server/actions";

export function BootstrapAdminForm({
  secretConfigured,
}: Readonly<{
  secretConfigured: boolean;
}>) {
  const [fullName, setFullName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [bootstrapSecret, setBootstrapSecret] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [createdEmail, setCreatedEmail] = useState<string | null>(null);

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);

    try {
      const res = await bootstrapFirstAdminAction({
        fullName,
        email,
        password,
        bootstrapSecret,
      });

      if (!res.ok) {
        setError(res.message);
        return;
      }

      setCreatedEmail(res.data.email);
      setPassword("");
      setBootstrapSecret("");
    } finally {
      setSubmitting(false);
    }
  }

  if (createdEmail) {
    return (
      <VentrixPanel
        title="First Administrator Provisioned"
        subtitle="Bootstrap is now permanently locked for this database."
        accentTop
        action={<VentrixStatus label="BOOTSTRAP CLOSED" tone="positive" />}
        className="w-full max-w-lg"
      >
        <div className="space-y-4">
          <VentrixSuccessState
            message={`Created authoritative ADMIN account for ${createdEmail}. Sign in to open the Admin Control Tower and provision additional staff.`}
          />
          <Link
            href="/login"
            className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex h-10 w-full items-center justify-center rounded-md text-sm font-semibold transition-colors"
          >
            Proceed to Sign In (/login)
          </Link>
        </div>
      </VentrixPanel>
    );
  }

  return (
    <VentrixPanel
      title="First-Admin Bootstrap Setup"
      subtitle="One-time initialization to create the initial VENTRIX organizer account."
      accentTop
      action={<VentrixStatus label="ZERO ADMINS DETECTED" tone="warning" />}
      className="w-full max-w-lg"
    >
      <div className="space-y-4">
        {!secretConfigured ? (
          <VentrixWarningBanner
            title="Bootstrap Secret Not Configured"
            message="Set VENTRIX_BOOTSTRAP_ADMIN_SECRET in the server environment before submitting this form."
          />
        ) : null}

        <form onSubmit={handleSubmit} className="space-y-4">
          <div className="space-y-1.5">
            <label
              htmlFor="bootstrap-full-name"
              className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
            >
              Full Name
            </label>
            <Input
              id="bootstrap-full-name"
              value={fullName}
              onChange={(e) => setFullName(e.target.value)}
              disabled={submitting || !secretConfigured}
              placeholder="e.g. Lead Organizer"
              required
              className="bg-surface-2 border-border"
            />
          </div>

          <div className="space-y-1.5">
            <label
              htmlFor="bootstrap-email"
              className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
            >
              Admin Email
            </label>
            <Input
              id="bootstrap-email"
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              disabled={submitting || !secretConfigured}
              placeholder="admin@ventrix.local"
              required
              className="bg-surface-2 border-border font-mono"
            />
          </div>

          <div className="space-y-1.5">
            <label
              htmlFor="bootstrap-password"
              className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
            >
              Password (Min 8 chars, letters + numbers)
            </label>
            <Input
              id="bootstrap-password"
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              disabled={submitting || !secretConfigured}
              placeholder="Create strong password"
              required
              className="bg-surface-2 border-border font-mono"
            />
          </div>

          <div className="space-y-1.5">
            <label
              htmlFor="bootstrap-secret"
              className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
            >
              Bootstrap Secret
            </label>
            <Input
              id="bootstrap-secret"
              type="password"
              value={bootstrapSecret}
              onChange={(e) => setBootstrapSecret(e.target.value)}
              disabled={submitting || !secretConfigured}
              placeholder="VENTRIX_BOOTSTRAP_ADMIN_SECRET"
              required
              className="bg-surface-2 border-border font-mono"
            />
          </div>

          {error ? (
            <VentrixErrorState title="Bootstrap Rejected" message={error} />
          ) : null}

          <Button
            type="submit"
            disabled={submitting || !secretConfigured}
            className="bg-primary text-primary-foreground hover:bg-primary/90 h-10 w-full font-semibold"
          >
            <ShieldCheck className="mr-2 h-4 w-4" />
            {submitting ? "Provisioning First Admin..." : "Create First Admin"}
          </Button>

          <div className="border-border bg-surface-2/60 text-muted-foreground flex items-start gap-2 rounded-md border px-3 py-2 text-[11px]">
            <KeyRound className="text-primary mt-0.5 h-3.5 w-3.5 shrink-0" />
            <span>
              This endpoint permanently locks itself as soon as one active ADMIN
              profile exists in PostgreSQL.
            </span>
          </div>
        </form>
      </div>
    </VentrixPanel>
  );
}
