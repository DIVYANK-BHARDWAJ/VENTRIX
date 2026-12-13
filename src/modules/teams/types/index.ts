import type { SystemRole, TeamRole } from "@/modules/auth/types";

export type OnboardingStatus = "NOT_JOINED" | "JOINED";

export type RoleAvailability = "AVAILABLE" | "TAKEN";

export type OnboardingErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_PARTICIPANT"
  | "ALREADY_ONBOARDED"
  | "TEAM_NOT_FOUND"
  | "TEAM_NOT_ELIGIBLE"
  | "TEAM_CREATION_CLOSED"
  | "INVALID_TEAM_NAME"
  | "TEAM_NAME_ALREADY_EXISTS"
  | "INVALID_TEAM_DOMAIN"
  | "DOMAIN_LOCKED"
  | "CEO_ONLY_DOMAIN_CHANGE"
  | "TEAM_DOMAIN_REQUIRED"
  | "DISPLAY_NAME_REQUIRED"
  | "INVALID_TEAM_ROLE"
  | "ROLE_ALREADY_CLAIMED"
  | "TEAM_FULL"
  | "INCONSISTENT_ONBOARDING_STATE"
  | "ONBOARDING_FAILED";

export interface OnboardingState {
  readonly status: OnboardingStatus;
  readonly onboarded: boolean;
  readonly inconsistent: boolean;
  readonly teamId: string | null;
  readonly teamRole: TeamRole | null;
}

export interface TeamAvailabilityResult {
  readonly teamName: string;
  readonly domain: string;
  readonly roles: Record<TeamRole, RoleAvailability>;
  readonly claimedNames?: Partial<Record<TeamRole, string>>;
}

export interface JoinTeamResult {
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly teamRole: TeamRole;
  readonly displayName?: string | null;
}

export interface CreateTeamResult {
  readonly teamId: string;
  readonly teamName: string;
  readonly teamCode: string;
  readonly domain: string;
  readonly teamRole: "CEO";
  readonly displayName: string;
}

export interface UpdateTeamDomainResult {
  readonly teamId: string;
  readonly domain: string;
  readonly scenariosRegenerated: boolean;
}

export interface ParticipantShellData {
  readonly userEmail: string | null;
  readonly fullName: string | null;
  readonly systemRole: SystemRole;
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly teamStatus: string;
  readonly teamRole: TeamRole;
  readonly currentPhase: string;
}

export interface TeamRosterSlot {
  readonly userId: string;
  readonly fullName: string;
}

export interface AdminTeamRoster {
  readonly teamId: string;
  readonly name: string;
  readonly teamCode: string;
  readonly domain: string;
  readonly status: string;
  readonly createdAt: string;
  readonly claimedCount: number;
  readonly roles: Record<TeamRole, TeamRosterSlot | null>;
}

export interface TeamAccessAuditEntry {
  readonly id: string;
  readonly action:
    | "TEAM_CREATED"
    | "TEAM_CREATED_BY_PARTICIPANT"
    | "ROLE_RELEASED"
    | "ROLE_REASSIGNED";
  readonly teamId: string;
  readonly teamName: string;
  readonly actorLabel: string;
  readonly details: Record<string, unknown>;
  readonly createdAt: string;
}

export interface AdminTeamManagementSnapshot {
  readonly teams: readonly AdminTeamRoster[];
  readonly auditLogs: readonly TeamAccessAuditEntry[];
}
