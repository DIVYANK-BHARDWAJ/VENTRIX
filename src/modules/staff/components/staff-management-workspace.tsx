"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import {
  AlertTriangle,
  KeyRound,
  RefreshCw,
  ShieldCheck,
  UserCheck,
  UserPlus,
  UserX,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  VentrixEmptyState,
  VentrixErrorState,
  VentrixMetric,
  VentrixPanel,
  VentrixStatus,
  VentrixSuccessState,
} from "@/components/ventrix";
import {
  changeStaffRoleAction,
  createStaffUserAction,
  getStaffWorkspaceAction,
  resetStaffPasswordAction,
  toggleStaffStatusAction,
} from "@/modules/staff/server/actions";
import type {
  StaffMember,
  StaffRole,
  StaffWorkspaceSnapshot,
} from "@/modules/staff/types";

type PendingConfirmation =
  | {
      readonly type: "ROLE_CHANGE";
      readonly member: StaffMember;
      readonly nextRole: StaffRole;
    }
  | {
      readonly type: "STATUS_TOGGLE";
      readonly member: StaffMember;
      readonly nextActive: boolean;
    }
  | {
      readonly type: "RESET_PASSWORD";
      readonly member: StaffMember;
    };

export function StaffManagementWorkspace({
  initialSnapshot,
}: Readonly<{
  initialSnapshot: StaffWorkspaceSnapshot;
}>) {
  const router = useRouter();
  const [snapshot, setSnapshot] =
    useState<StaffWorkspaceSnapshot>(initialSnapshot);

  // Add Staff form
  const [fullName, setFullName] = useState("");
  const [email, setEmail] = useState("");
  const [role, setRole] = useState<StaffRole>("JUDGE");
  const [temporaryPassword, setTemporaryPassword] = useState("");

  // UI state
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [oneTimeCredential, setOneTimeCredential] = useState<{
    email: string;
    role?: string;
    temporaryPassword: string;
    label: string;
  } | null>(null);
  const [pendingConfirm, setPendingConfirm] =
    useState<PendingConfirmation | null>(null);

  async function refreshStaff() {
    const res = await getStaffWorkspaceAction();
    if (res.ok) {
      setSnapshot(res.data);
    } else {
      setError(res.message);
    }
  }

  async function handleCreateStaff(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setOneTimeCredential(null);
    setBusy(true);

    try {
      const res = await createStaffUserAction({
        fullName,
        email,
        systemRole: role,
        temporaryPassword,
      });

      if (!res.ok) {
        setError(res.message);
        return;
      }

      setFullName("");
      setEmail("");
      setTemporaryPassword("");
      setOneTimeCredential({
        email: res.data.email,
        role: res.data.systemRole,
        temporaryPassword: res.data.temporaryPassword,
        label: `Provisioned ${res.data.systemRole} account`,
      });
      setNotice(
        `Created ${res.data.systemRole} account for ${res.data.email}.`
      );
      await refreshStaff();
      router.refresh();
    } finally {
      setBusy(false);
    }
  }

  async function executeConfirmation() {
    if (!pendingConfirm) return;
    setError(null);
    setNotice(null);
    setOneTimeCredential(null);
    setBusy(true);

    try {
      if (pendingConfirm.type === "ROLE_CHANGE") {
        const res = await changeStaffRoleAction({
          userId: pendingConfirm.member.userId,
          newRole: pendingConfirm.nextRole,
        });
        if (!res.ok) {
          setError(res.message);
          return;
        }
        setNotice(
          `Updated ${pendingConfirm.member.email} from ${pendingConfirm.member.systemRole} to ${pendingConfirm.nextRole}.`
        );
      } else if (pendingConfirm.type === "STATUS_TOGGLE") {
        const res = await toggleStaffStatusAction({
          userId: pendingConfirm.member.userId,
          isActive: pendingConfirm.nextActive,
        });
        if (!res.ok) {
          setError(res.message);
          return;
        }
        setNotice(
          `${pendingConfirm.nextActive ? "Reactivated" : "Deactivated"} ${pendingConfirm.member.email}.`
        );
      } else if (pendingConfirm.type === "RESET_PASSWORD") {
        const res = await resetStaffPasswordAction({
          userId: pendingConfirm.member.userId,
        });
        if (!res.ok) {
          setError(res.message);
          return;
        }
        setOneTimeCredential({
          email: res.data.email,
          temporaryPassword: res.data.temporaryPassword,
          label: "Temporary password reset (shown once)",
        });
        setNotice(`Reset temporary password for ${res.data.email}.`);
      }

      setPendingConfirm(null);
      await refreshStaff();
      router.refresh();
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-6">
      {/* Header Summary */}
      <VentrixPanel
        title="Staff & Access Management"
        subtitle="Provision and govern VENTRIX ADMIN and JUDGE accounts without Supabase Studio."
        accentTop
        action={
          <div className="flex items-center gap-2">
            <VentrixStatus label="RBAC // SERVER-AUTHORITATIVE" tone="accent" />
            <Button
              type="button"
              size="sm"
              variant="outline"
              disabled={busy}
              onClick={() => void refreshStaff()}
              className="border-border bg-surface-2 hover:bg-surface-3 h-7 text-xs"
            >
              <RefreshCw className="mr-1.5 h-3 w-3" />
              Refresh
            </Button>
          </div>
        }
      >
        <div className="grid gap-3 sm:grid-cols-4">
          <VentrixMetric
            label="Active Admins"
            value={snapshot.activeAdminCount}
            subtext={`Total Admins: ${snapshot.adminCount}`}
            tone="accent"
          />
          <VentrixMetric
            label="Active Judges"
            value={snapshot.activeJudgeCount}
            subtext={`Total Judges: ${snapshot.judgeCount}`}
            tone="strategic"
          />
          <VentrixMetric
            label="Total Staff"
            value={snapshot.members.length}
            subtext="Team-isolated (team_id = NULL)"
          />
          <VentrixMetric
            label="Audit Events"
            value={snapshot.auditLogs.length}
            subtext="Immutable staff access log"
            tone="positive"
          />
        </div>
      </VentrixPanel>

      {error ? (
        <VentrixErrorState title="Staff Operation Rejected" message={error} />
      ) : null}
      {notice ? <VentrixSuccessState message={notice} /> : null}

      {oneTimeCredential ? (
        <div className="border-primary/50 bg-primary/10 rounded-lg border p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="text-foreground flex items-center gap-2 text-sm font-semibold">
              <KeyRound className="text-primary h-4 w-4" />
              {oneTimeCredential.label}
            </div>
            <Button
              type="button"
              size="sm"
              variant="outline"
              onClick={() => setOneTimeCredential(null)}
              className="border-border bg-surface-1 h-7 text-xs"
            >
              Dismiss Secret
            </Button>
          </div>
          <p className="text-muted-foreground mt-1 text-xs">
            Copy this temporary password now. Plaintext passwords are never
            stored and cannot be retrieved after dismissing this banner.
          </p>
          <div className="border-border bg-surface-1 mt-3 grid gap-2 rounded-md border p-3 font-mono text-xs sm:grid-cols-2">
            <div>
              <span className="text-muted-foreground">Account: </span>
              <span className="text-foreground font-semibold">
                {oneTimeCredential.email}
              </span>
            </div>
            <div>
              <span className="text-muted-foreground">
                Temporary Password:{" "}
              </span>
              <span className="text-primary font-bold select-all">
                {oneTimeCredential.temporaryPassword}
              </span>
            </div>
          </div>
        </div>
      ) : null}

      {pendingConfirm ? (
        <div
          role="dialog"
          aria-label="Confirm Staff Access Change"
          className="border-warning/50 bg-warning/10 rounded-lg border p-4"
        >
          <div className="text-warning flex items-center gap-2 text-sm font-semibold">
            <AlertTriangle className="h-4 w-4" />
            Confirm High-Impact Staff Action
          </div>
          <p className="text-foreground mt-1.5 text-xs leading-relaxed">
            {pendingConfirm.type === "ROLE_CHANGE" ? (
              <>
                Change role for{" "}
                <strong className="font-mono">
                  {pendingConfirm.member.email}
                </strong>{" "}
                from <strong>{pendingConfirm.member.systemRole}</strong> to{" "}
                <strong>{pendingConfirm.nextRole}</strong>?
              </>
            ) : pendingConfirm.type === "STATUS_TOGGLE" ? (
              <>
                {pendingConfirm.nextActive ? "Reactivate" : "Deactivate"} access
                for{" "}
                <strong className="font-mono">
                  {pendingConfirm.member.email}
                </strong>{" "}
                ({pendingConfirm.member.systemRole})?{" "}
                {!pendingConfirm.nextActive
                  ? "Historical judge scores and audit records will remain intact, but login and privileged access will be blocked."
                  : "Login and role permissions will be restored."}
              </>
            ) : (
              <>
                Generate a new temporary password for{" "}
                <strong className="font-mono">
                  {pendingConfirm.member.email}
                </strong>{" "}
                ({pendingConfirm.member.systemRole})? Their existing password
                will be immediately invalidated.
              </>
            )}
          </p>
          <div className="mt-3 flex gap-2">
            <Button
              type="button"
              size="sm"
              variant="destructive"
              disabled={busy}
              onClick={() => void executeConfirmation()}
            >
              {busy ? "Applying..." : "Confirm Change"}
            </Button>
            <Button
              type="button"
              size="sm"
              variant="outline"
              disabled={busy}
              onClick={() => setPendingConfirm(null)}
              className="border-border bg-surface-1"
            >
              Cancel
            </Button>
          </div>
        </div>
      ) : null}

      <div className="grid gap-6 lg:grid-cols-3">
        {/* Add Staff Panel */}
        <VentrixPanel
          title="Add Staff Account"
          subtitle="Provision a new ADMIN or JUDGE via server-side Supabase Admin API."
          action={<UserPlus className="text-primary h-4 w-4" />}
        >
          <form onSubmit={handleCreateStaff} className="space-y-4">
            <div className="space-y-1.5">
              <label
                htmlFor="staff-full-name"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Full Name
              </label>
              <Input
                id="staff-full-name"
                value={fullName}
                onChange={(e) => setFullName(e.target.value)}
                disabled={busy}
                placeholder="e.g. Judge Elena Vance"
                required
                className="bg-surface-2 border-border"
              />
            </div>

            <div className="space-y-1.5">
              <label
                htmlFor="staff-email"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Email Address
              </label>
              <Input
                id="staff-email"
                type="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                disabled={busy}
                placeholder="judge@ventrix.local"
                required
                className="bg-surface-2 border-border font-mono"
              />
            </div>

            <div className="space-y-1.5">
              <span className="text-muted-foreground block font-mono text-[11px] font-semibold uppercase">
                System Role
              </span>
              <div className="grid grid-cols-2 gap-2">
                {(["JUDGE", "ADMIN"] as const).map((r) => (
                  <button
                    key={r}
                    type="button"
                    aria-pressed={role === r}
                    disabled={busy}
                    onClick={() => setRole(r)}
                    className={`rounded-md border px-3 py-2 font-mono text-xs font-semibold transition-colors ${
                      role === r
                        ? "border-primary bg-primary/10 text-primary"
                        : "border-border bg-surface-2 text-muted-foreground hover:text-foreground"
                    }`}
                  >
                    {r}
                  </button>
                ))}
              </div>
            </div>

            <div className="space-y-1.5">
              <label
                htmlFor="staff-temp-password"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Temporary Password (Optional — Auto-generated if blank)
              </label>
              <Input
                id="staff-temp-password"
                type="password"
                value={temporaryPassword}
                onChange={(e) => setTemporaryPassword(e.target.value)}
                disabled={busy}
                placeholder="Leave blank to auto-generate 16-char secret"
                className="bg-surface-2 border-border font-mono"
              />
            </div>

            <Button
              type="submit"
              disabled={busy}
              className="bg-primary text-primary-foreground hover:bg-primary/90 w-full font-semibold"
            >
              <ShieldCheck className="mr-2 h-4 w-4" />
              {busy ? "Provisioning..." : `Create ${role}`}
            </Button>
          </form>
        </VentrixPanel>

        {/* Staff Directory Table */}
        <VentrixPanel
          title={`Staff Directory (${snapshot.members.length})`}
          subtitle="Admins are listed first, followed by Judges. Deactivation preserves all historical records."
          className="lg:col-span-2"
        >
          {snapshot.members.length === 0 ? (
            <VentrixEmptyState
              title="No Staff Accounts"
              description="Use the Add Staff form to create Judges or additional Admins."
            />
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-border text-muted-foreground border-b font-mono text-[10px] tracking-[0.1em] uppercase">
                    <th className="py-2.5 pr-3">Name</th>
                    <th className="py-2.5 pr-3">Email</th>
                    <th className="py-2.5 pr-3">Role</th>
                    <th className="py-2.5 pr-3">Status</th>
                    <th className="py-2.5 pr-3">Created</th>
                    <th className="py-2.5 text-right">Actions</th>
                  </tr>
                </thead>
                <tbody className="divide-border/60 divide-y">
                  {snapshot.members.map((m) => {
                    const isSelf = m.userId === snapshot.currentUserId;
                    const nextRole: StaffRole =
                      m.systemRole === "ADMIN" ? "JUDGE" : "ADMIN";

                    return (
                      <tr
                        key={m.userId}
                        className="hover:bg-surface-2/40 transition-colors"
                      >
                        <td className="py-2.5 pr-3">
                          <div className="text-foreground font-semibold">
                            {m.fullName ?? "Unnamed Staff"}
                          </div>
                          {isSelf ? (
                            <span className="text-primary font-mono text-[10px]">
                              CURRENT SESSION
                            </span>
                          ) : null}
                        </td>
                        <td className="text-muted-foreground py-2.5 pr-3 font-mono">
                          {m.email}
                        </td>
                        <td className="py-2.5 pr-3">
                          <VentrixStatus
                            label={m.systemRole}
                            tone={
                              m.systemRole === "ADMIN" ? "accent" : "strategic"
                            }
                          />
                        </td>
                        <td className="py-2.5 pr-3">
                          <VentrixStatus
                            label={m.isActive ? "ACTIVE" : "DEACTIVATED"}
                            tone={m.isActive ? "positive" : "negative"}
                          />
                        </td>
                        <td className="text-muted-foreground tabular-financial py-2.5 pr-3 font-mono text-[11px]">
                          {m.createdAt.slice(0, 10)}
                        </td>
                        <td className="py-2.5 text-right">
                          <div className="flex flex-wrap justify-end gap-1.5">
                            <Button
                              type="button"
                              size="sm"
                              variant="outline"
                              disabled={busy || isSelf}
                              title={
                                isSelf
                                  ? "Another ADMIN must change your role"
                                  : `Change role to ${nextRole}`
                              }
                              onClick={() =>
                                setPendingConfirm({
                                  type: "ROLE_CHANGE",
                                  member: m,
                                  nextRole,
                                })
                              }
                              className="border-border bg-surface-2 h-7 text-[11px]"
                            >
                              {m.systemRole === "ADMIN"
                                ? "Demote to Judge"
                                : "Promote to Admin"}
                            </Button>

                            <Button
                              type="button"
                              size="sm"
                              variant="outline"
                              disabled={busy || isSelf}
                              onClick={() =>
                                setPendingConfirm({
                                  type: "STATUS_TOGGLE",
                                  member: m,
                                  nextActive: !m.isActive,
                                })
                              }
                              className="border-border bg-surface-2 h-7 text-[11px]"
                            >
                              {m.isActive ? (
                                <>
                                  <UserX className="mr-1 h-3 w-3" />
                                  Deactivate
                                </>
                              ) : (
                                <>
                                  <UserCheck className="mr-1 h-3 w-3" />
                                  Reactivate
                                </>
                              )}
                            </Button>

                            <Button
                              type="button"
                              size="sm"
                              variant="outline"
                              disabled={busy}
                              onClick={() =>
                                setPendingConfirm({
                                  type: "RESET_PASSWORD",
                                  member: m,
                                })
                              }
                              className="border-border bg-surface-2 h-7 text-[11px]"
                            >
                              <KeyRound className="mr-1 h-3 w-3" />
                              Reset Password
                            </Button>
                          </div>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </VentrixPanel>
      </div>

      {/* Staff Audit Log */}
      <VentrixPanel
        title="Staff Access Audit Trail"
        subtitle="Immutable record of bootstrap, provisioning, role changes, deactivations, and password resets."
      >
        {snapshot.auditLogs.length === 0 ? (
          <VentrixEmptyState
            title="No Staff Audit Events"
            description="Staff provisioning and role mutations will appear here."
          />
        ) : (
          <div className="space-y-2">
            {snapshot.auditLogs.map((evt) => (
              <div
                key={evt.id}
                className="border-border bg-surface-2 flex flex-wrap items-center justify-between gap-2 rounded-lg border px-3 py-2 text-xs"
              >
                <div className="flex flex-wrap items-center gap-2">
                  <VentrixStatus label={evt.action} tone="accent" />
                  <span className="text-foreground font-semibold">
                    {evt.targetLabel}
                  </span>
                  {evt.oldRole || evt.newRole ? (
                    <span className="text-muted-foreground font-mono">
                      ({evt.oldRole ?? "NONE"} → {evt.newRole ?? "NONE"})
                    </span>
                  ) : null}
                </div>
                <div className="text-muted-foreground font-mono text-[11px]">
                  by {evt.actorLabel} · {evt.createdAt}
                </div>
              </div>
            ))}
          </div>
        )}
      </VentrixPanel>
    </div>
  );
}
