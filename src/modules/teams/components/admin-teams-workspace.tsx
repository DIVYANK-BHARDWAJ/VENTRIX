"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import {
  AlertTriangle,
  ArrowRightLeft,
  Plus,
  RefreshCw,
  UserMinus,
  Users,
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
import { TEAM_ROLES, type TeamRole } from "@/modules/auth/types";
import {
  getStartupDomainLabel,
  STARTUP_DOMAINS,
} from "@/modules/teams/constants/domains";
import {
  adminCreateTeamAction,
  adminGetTeamsAndRostersAction,
  adminReassignParticipantRoleAction,
  adminReleaseParticipantRoleAction,
} from "@/modules/teams/server/admin-actions";
import type {
  AdminTeamManagementSnapshot,
  AdminTeamRoster,
} from "@/modules/teams/types";

type RecoveryDialog =
  | {
      readonly type: "RELEASE";
      readonly team: AdminTeamRoster;
      readonly role: TeamRole;
      readonly occupantName: string;
    }
  | {
      readonly type: "REASSIGN";
      readonly team: AdminTeamRoster;
      readonly fromRole: TeamRole;
      readonly occupantName: string;
      readonly toRole: TeamRole;
    };

export function AdminTeamsWorkspace({
  initialSnapshot,
  currentPhase,
}: Readonly<{
  initialSnapshot: AdminTeamManagementSnapshot;
  currentPhase: string;
}>) {
  const router = useRouter();
  const [snapshot, setSnapshot] =
    useState<AdminTeamManagementSnapshot>(initialSnapshot);
  const [teamName, setTeamName] = useState("");
  const [domain, setDomain] = useState<string>("SaaS");
  const [domainFilter, setDomainFilter] = useState<string>("ALL");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [recovery, setRecovery] = useState<RecoveryDialog | null>(null);
  const [confirmActiveEvent, setConfirmActiveEvent] = useState(false);

  const fullyStaffed = snapshot.teams.filter(
    (t) => t.claimedCount === 4
  ).length;
  const incomplete = snapshot.teams.length - fullyStaffed;
  const isLobby = currentPhase === "LOBBY";

  async function refresh() {
    const res = await adminGetTeamsAndRostersAction();
    if (res.ok) {
      setSnapshot(res.data);
    } else {
      setError(res.message);
    }
  }

  async function handleCreateTeam(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setError(null);
    setNotice(null);
    setBusy(true);

    try {
      const res = await adminCreateTeamAction({ name: teamName, domain });
      if (!res.ok) {
        setError(res.message);
        return;
      }
      setTeamName("");
      setDomain("");
      setNotice(
        `Created team "${res.data.name}" with secure code ${res.data.teamCode}.`
      );
      await refresh();
      router.refresh();
    } finally {
      setBusy(false);
    }
  }

  async function executeRecovery() {
    if (!recovery) return;
    setError(null);
    setNotice(null);
    setBusy(true);

    try {
      if (recovery.type === "RELEASE") {
        const res = await adminReleaseParticipantRoleAction({
          teamId: recovery.team.teamId,
          teamRole: recovery.role,
          confirmActiveEvent: !isLobby ? confirmActiveEvent : true,
        });
        if (!res.ok) {
          setError(res.message);
          return;
        }
        setNotice(
          `Released ${recovery.role} slot on ${recovery.team.name}. Historical submissions preserved.`
        );
      } else {
        const res = await adminReassignParticipantRoleAction({
          teamId: recovery.team.teamId,
          fromRole: recovery.fromRole,
          toRole: recovery.toRole,
          confirmActiveEvent: !isLobby ? confirmActiveEvent : true,
        });
        if (!res.ok) {
          setError(res.message);
          return;
        }
        setNotice(
          `Reassigned ${recovery.occupantName} on ${recovery.team.name} from ${recovery.fromRole} to ${recovery.toRole}.`
        );
      }

      setRecovery(null);
      setConfirmActiveEvent(false);
      await refresh();
      router.refresh();
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="space-y-6">
      <VentrixPanel
        title="Teams & Participant Access"
        subtitle="Provision competing teams, generate unpredictable team codes, inspect 4-role rosters, and recover lost participant seats."
        accentTop
        action={
          <div className="flex items-center gap-2">
            <VentrixStatus label={`Phase: ${currentPhase}`} tone="accent" />
            <Button
              type="button"
              size="sm"
              variant="outline"
              disabled={busy}
              onClick={() => void refresh()}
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
            label="Total Teams"
            value={snapshot.teams.length}
            tone="accent"
          />
          <VentrixMetric
            label="4/4 Ready"
            value={fullyStaffed}
            tone="positive"
          />
          <VentrixMetric
            label="Incomplete"
            value={incomplete}
            tone={incomplete > 0 ? "warning" : "positive"}
          />
          <VentrixMetric
            label="Audit Events"
            value={snapshot.auditLogs.length}
          />
        </div>
      </VentrixPanel>

      {error ? (
        <VentrixErrorState title="Team Operation Rejected" message={error} />
      ) : null}
      {notice ? <VentrixSuccessState message={notice} /> : null}

      {recovery ? (
        <div
          role="dialog"
          aria-label="Confirm Participant Role Recovery"
          className="border-warning/50 bg-warning/10 rounded-lg border p-4"
        >
          <div className="text-warning flex items-center gap-2 text-sm font-semibold">
            <AlertTriangle className="h-4 w-4" />
            Confirm Controlled Participant Role Recovery
          </div>
          <p className="text-foreground mt-1.5 text-xs leading-relaxed">
            {recovery.type === "RELEASE" ? (
              <>
                Release <strong>{recovery.role}</strong> (
                <strong>{recovery.occupantName}</strong>) on team{" "}
                <strong>{recovery.team.name}</strong>? A teammate can then claim
                this seat via <code>/join</code> using team code{" "}
                <strong className="font-mono">{recovery.team.teamCode}</strong>.
                Historical Round 1 submissions remain intact.
              </>
            ) : (
              <>
                Reassign <strong>{recovery.occupantName}</strong> on team{" "}
                <strong>{recovery.team.name}</strong> from{" "}
                <strong>{recovery.fromRole}</strong> to{" "}
                <strong>{recovery.toRole}</strong>?
              </>
            )}
          </p>

          {recovery.type === "REASSIGN" ? (
            <div className="mt-3 flex flex-wrap items-center gap-2">
              <span className="text-muted-foreground font-mono text-[11px] uppercase">
                Target Role:
              </span>
              {TEAM_ROLES.filter(
                (r) => r !== recovery.fromRole && !recovery.team.roles[r]
              ).map((r) => (
                <button
                  key={r}
                  type="button"
                  onClick={() => setRecovery({ ...recovery, toRole: r })}
                  className={`rounded border px-2.5 py-1 font-mono text-xs font-semibold ${
                    recovery.toRole === r
                      ? "border-primary bg-primary/15 text-primary"
                      : "border-border bg-surface-1 text-muted-foreground"
                  }`}
                >
                  {r}
                </button>
              ))}
            </div>
          ) : null}

          {!isLobby ? (
            <label className="text-foreground mt-3 flex items-center gap-2 text-xs font-medium">
              <input
                type="checkbox"
                checked={confirmActiveEvent}
                onChange={(e) => setConfirmActiveEvent(e.target.checked)}
              />
              I confirm modifying this participant seat during active phase{" "}
              <span className="font-mono">{currentPhase}</span>.
            </label>
          ) : null}

          <div className="mt-3 flex gap-2">
            <Button
              type="button"
              size="sm"
              variant="destructive"
              disabled={busy || (!isLobby && !confirmActiveEvent)}
              onClick={() => void executeRecovery()}
            >
              {busy ? "Applying..." : "Confirm Recovery"}
            </Button>
            <Button
              type="button"
              size="sm"
              variant="outline"
              disabled={busy}
              onClick={() => {
                setRecovery(null);
                setConfirmActiveEvent(false);
              }}
              className="border-border bg-surface-1"
            >
              Cancel
            </Button>
          </div>
        </div>
      ) : null}

      <div className="grid gap-6 lg:grid-cols-3">
        {/* Create Team */}
        <VentrixPanel
          title="Provision Team"
          subtitle="Generates a cryptographically random EQT-XXXXXX team code."
          action={<Users className="text-primary h-4 w-4" />}
        >
          <form onSubmit={handleCreateTeam} className="space-y-4">
            <div className="space-y-1.5">
              <label
                htmlFor="team-name-input"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Team Name
              </label>
              <Input
                id="team-name-input"
                value={teamName}
                onChange={(e) => setTeamName(e.target.value)}
                disabled={busy}
                placeholder="e.g. Apex Dynamics"
                required
                className="bg-surface-2 border-border"
              />
            </div>

            <div className="space-y-1.5">
              <label
                htmlFor="team-domain-input"
                className="text-muted-foreground font-mono text-[11px] font-semibold uppercase"
              >
                Startup Domain
              </label>
              <select
                id="team-domain-input"
                value={domain}
                onChange={(e) => setDomain(e.target.value)}
                disabled={busy}
                required
                className="border-border bg-surface-2 text-foreground h-9 w-full rounded-md border px-3 text-xs font-medium"
              >
                {STARTUP_DOMAINS.map((d) => (
                  <option key={d.code} value={d.label}>
                    {d.label} — {d.description}
                  </option>
                ))}
              </select>
            </div>

            <Button
              type="submit"
              disabled={busy}
              className="bg-primary text-primary-foreground hover:bg-primary/90 w-full font-semibold"
            >
              <Plus className="mr-2 h-4 w-4" />
              {busy ? "Creating Team..." : "Create Team & Generate Code"}
            </Button>
          </form>
        </VentrixPanel>

        {/* Teams & Rosters Table */}
        <VentrixPanel
          title={`Teams & Rosters (${snapshot.teams.length})`}
          subtitle="Participants join via /join with Team Code + Name + Role (zero email required)."
          className="lg:col-span-2"
          action={
            <select
              aria-label="Filter teams by domain"
              value={domainFilter}
              onChange={(e) => setDomainFilter(e.target.value)}
              className="border-border bg-surface-2 text-foreground h-7 rounded-md border px-2 text-xs font-medium"
            >
              <option value="ALL">All Domains</option>
              {STARTUP_DOMAINS.map((d) => (
                <option key={d.code} value={d.label}>
                  {d.label}
                </option>
              ))}
            </select>
          }
        >
          {snapshot.teams.length === 0 ? (
            <VentrixEmptyState
              title="No Teams Provisioned"
              description="Create competing teams here to generate their entry codes."
            />
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-border text-muted-foreground border-b font-mono text-[10px] tracking-[0.1em] uppercase">
                    <th className="py-2.5 pr-3">Team Name</th>
                    <th className="py-2.5 pr-3">Team Code</th>
                    <th className="py-2.5 pr-3">Domain</th>
                    <th className="py-2.5 pr-3">CEO</th>
                    <th className="py-2.5 pr-3">CTO</th>
                    <th className="py-2.5 pr-3">CFO</th>
                    <th className="py-2.5 pr-3">CMO</th>
                    <th className="py-2.5 text-right">Readiness</th>
                  </tr>
                </thead>
                <tbody className="divide-border/60 divide-y">
                  {snapshot.teams
                    .filter(
                      (t) =>
                        domainFilter === "ALL" ||
                        getStartupDomainLabel(t.domain) === domainFilter
                    )
                    .map((team) => {
                      const availableRoles = TEAM_ROLES.filter(
                        (r) => !team.roles[r]
                      );
                      const hasDomain = Boolean(team.domain?.trim());
                      return (
                        <tr
                          key={team.teamId}
                          className="hover:bg-surface-2/40 transition-colors"
                        >
                          <td className="py-2.5 pr-3">
                            <div className="text-foreground font-semibold">
                              {team.name}
                            </div>
                          </td>
                          <td className="py-2.5 pr-3 font-mono font-bold tracking-wider select-all">
                            {team.teamCode}
                          </td>
                          <td className="py-2.5 pr-3">
                            <span className="border-border bg-surface-2 text-foreground inline-block rounded border px-1.5 py-0.5 font-mono text-[10px] font-medium">
                              {getStartupDomainLabel(team.domain)}
                            </span>
                          </td>
                          {TEAM_ROLES.map((r) => {
                            const slot = team.roles[r];
                            return (
                              <td key={r} className="py-2.5 pr-3">
                                {slot ? (
                                  <div className="space-y-1">
                                    <div className="text-foreground font-medium">
                                      {slot.fullName}
                                    </div>
                                    <div className="flex gap-1">
                                      <button
                                        type="button"
                                        title={`Release ${r}`}
                                        onClick={() =>
                                          setRecovery({
                                            type: "RELEASE",
                                            team,
                                            role: r,
                                            occupantName: slot.fullName,
                                          })
                                        }
                                        className="text-muted-foreground hover:text-negative inline-flex items-center gap-0.5 font-mono text-[10px]"
                                      >
                                        <UserMinus className="h-2.5 w-2.5" />
                                        Release
                                      </button>
                                      {availableRoles.length > 0 ? (
                                        <button
                                          type="button"
                                          title={`Reassign ${r}`}
                                          onClick={() =>
                                            setRecovery({
                                              type: "REASSIGN",
                                              team,
                                              fromRole: r,
                                              occupantName: slot.fullName,
                                              toRole: availableRoles[0] ?? r,
                                            })
                                          }
                                          className="text-muted-foreground hover:text-primary inline-flex items-center gap-0.5 font-mono text-[10px]"
                                        >
                                          <ArrowRightLeft className="h-2.5 w-2.5" />
                                          Move
                                        </button>
                                      ) : null}
                                    </div>
                                  </div>
                                ) : (
                                  <span className="text-muted-foreground font-mono text-[10px]">
                                    OPEN
                                  </span>
                                )}
                              </td>
                            );
                          })}
                          <td className="py-2.5 text-right">
                            <VentrixStatus
                              label={
                                !hasDomain
                                  ? "NOT_READY (NO DOMAIN)"
                                  : team.claimedCount === 4
                                    ? "4/4 READY"
                                    : `${team.claimedCount}/4`
                              }
                              tone={
                                hasDomain && team.claimedCount === 4
                                  ? "positive"
                                  : "warning"
                              }
                            />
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

      {/* Team Access Audit Trail */}
      <VentrixPanel
        title="Team & Participant Access Audit Trail"
        subtitle="Immutable log of team provisioning and participant role recovery."
      >
        {snapshot.auditLogs.length === 0 ? (
          <VentrixEmptyState
            title="No Team Audit Events"
            description="Team creations and role recovery events will appear here."
          />
        ) : (
          <div className="space-y-2">
            {snapshot.auditLogs.map((evt) => (
              <div
                key={evt.id}
                className="border-border bg-surface-2 flex flex-wrap items-center justify-between gap-2 rounded-lg border px-3 py-2 text-xs"
              >
                <div className="flex items-center gap-2">
                  <VentrixStatus label={evt.action} tone="accent" />
                  <span className="text-foreground font-semibold">
                    {evt.teamName}
                  </span>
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
