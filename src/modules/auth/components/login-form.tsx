"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Lock, Terminal } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixErrorState,
  VentrixPanel,
  VentrixStatus,
} from "@/components/ventrix";
import { appConfig } from "@/config/app";
import { createBrowserSupabaseClient } from "@/lib/supabase/client";
import { resolvePostLoginRedirectAction } from "@/modules/auth/server/actions";

export function LoginForm() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    setLoading(true);

    try {
      const supabase = createBrowserSupabaseClient();
      const { error: signInError } = await supabase.auth.signInWithPassword({
        email: email.trim(),
        password,
      });

      if (signInError) {
        setError(signInError.message);
        return;
      }

      const target = await resolvePostLoginRedirectAction();
      router.refresh();
      router.push(target);
    } catch {
      setError("Authentication service is not configured in this environment.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <VentrixPanel
      title={`${appConfig.name} Staff Sign In`}
      subtitle={`Sign in with your ${appConfig.eventName} Admin or Judge credentials.`}
      accentTop
      action={<VentrixStatus label="ADMIN // JUDGE" tone="strategic" />}
      className="w-full max-w-md"
    >
      <form onSubmit={handleSubmit} className="space-y-4">
        <div className="space-y-1.5">
          <label
            htmlFor="email"
            className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase"
          >
            Email
          </label>
          <Input
            id="email"
            type="email"
            autoComplete="email"
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder="participant@ventrix.local"
            className="bg-surface-2 border-border focus-visible:border-primary h-10 font-mono text-sm"
          />
        </div>

        <div className="space-y-1.5">
          <label
            htmlFor="password"
            className="text-muted-foreground font-mono text-[11px] font-semibold tracking-[0.12em] uppercase"
          >
            Password
          </label>
          <Input
            id="password"
            type="password"
            autoComplete="current-password"
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="Enter password"
            className="bg-surface-2 border-border focus-visible:border-primary h-10 font-mono text-sm"
          />
        </div>

        {error ? (
          <VentrixErrorState title="Authentication Failed" message={error} />
        ) : null}

        <Button
          type="submit"
          className="bg-primary text-primary-foreground hover:bg-primary/90 h-10 w-full font-semibold"
          disabled={loading}
        >
          <Terminal className="mr-2 h-4 w-4" />
          {loading ? "Signing in..." : "Sign In"}
        </Button>

        <div className="border-border bg-surface-2/60 text-muted-foreground flex items-start gap-2 rounded-md border px-3 py-2.5 text-[11px] leading-relaxed">
          <Lock className="text-primary mt-0.5 h-3.5 w-3.5 shrink-0" />
          <span>
            Staff accounts (Admin &amp; Judge) use email and password. Competing
            team members do not need an email—use{" "}
            <Link
              href="/join"
              className="text-primary font-semibold hover:underline"
            >
              /join
            </Link>{" "}
            with your Team Code.
          </span>
        </div>
      </form>
    </VentrixPanel>
  );
}
