import type { SystemRole, TeamRole } from "@/modules/auth/types";

export type OnboardingStatus = "NOT_JOINED" | "JOINED";

export type RoleAvailability = "AVAILABLE" | "TAKEN";

export type OnboardingErrorCode =
  | "UNAUTHENTICATED"
  | "NOT_PARTICIPANT"
  | "ALREADY_ONBOARDED"
  | "TEAM_NOT_FOUND"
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
}

export interface JoinTeamResult {
  readonly teamId: string;
  readonly teamName: string;
  readonly domain: string;
  readonly teamRole: TeamRole;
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
