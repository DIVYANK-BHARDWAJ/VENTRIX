export type {
  OnboardingStatus,
  RoleAvailability,
  OnboardingErrorCode,
  OnboardingState,
  TeamAvailabilityResult,
  JoinTeamResult,
  ParticipantShellData,
} from "@/modules/teams/types";

export const MODULE_BOUNDARY = {
  id: "teams",
  name: "Team Management & Role Onboarding",
} as const;
