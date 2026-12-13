import Link from "next/link";
import { connection } from "next/server";
import { Lock } from "lucide-react";
import {
  VentrixEmptyState,
  VentrixPanel,
  VentrixStatus,
} from "@/components/ventrix";
import { VentrixShell } from "@/components/ventrix/shell";
import { BootstrapAdminForm } from "@/modules/staff/components/bootstrap-admin-form";
import { getBootstrapStatus } from "@/modules/staff/server/service";

export const instant = false;

export default async function BootstrapAdminPage() {
  await connection();
  const status = await getBootstrapStatus();

  return (
    <VentrixShell
      phaseLabel="SYSTEM SETUP"
      identityLabel="BOOTSTRAP"
      rightSlot={
        <VentrixStatus
          label={status.completed ? "LOCKED" : "INITIALIZATION"}
          tone={status.completed ? "positive" : "warning"}
        />
      }
    >
      <div className="flex min-h-[70vh] items-center justify-center py-8">
        {status.completed ? (
          <VentrixPanel
            title="Bootstrap Already Completed"
            subtitle="BOOTSTRAP_ALREADY_COMPLETED — An active administrator already exists."
            accentTop
            action={<VentrixStatus label="LOCKED" tone="positive" />}
            className="w-full max-w-lg"
          >
            <div className="space-y-4">
              <VentrixEmptyState
                title="First-Admin Setup Permanently Closed"
                description="Additional administrators and judges must be provisioned by an existing ADMIN inside /admin/staff."
              />
              <div className="flex items-center justify-between gap-3">
                <span className="text-muted-foreground flex items-center gap-1.5 font-mono text-xs">
                  <Lock className="text-primary h-3.5 w-3.5" />
                  Code: BOOTSTRAP_ALREADY_COMPLETED
                </span>
                <Link
                  href="/login"
                  className="bg-primary text-primary-foreground hover:bg-primary/90 inline-flex items-center rounded-md px-4 py-2 text-xs font-semibold transition-colors"
                >
                  Go to Sign In
                </Link>
              </div>
            </div>
          </VentrixPanel>
        ) : (
          <BootstrapAdminForm secretConfigured={status.secretConfigured} />
        )}
      </div>
    </VentrixShell>
  );
}
