import type { AuthProfile } from "@/modules/auth/types";
import type {
  OnboardingErrorCode,
  OnboardingState,
} from "@/modules/teams/types";

const ONBOARDING_ERROR_MESSAGES: Record<OnboardingErrorCode, string> = {
  UNAUTHENTICATED: "Please enter your team code and name to continue.",
  NOT_PARTICIPANT: "Staff accounts cannot join a competing team.",
  ALREADY_ONBOARDED:
    "Your session has already joined a team and claimed a role.",
  TEAM_NOT_FOUND: "No active team matched that team code.",
  TEAM_NOT_ELIGIBLE: "This team is no longer eligible for onboarding.",
  TEAM_CREATION_CLOSED:
    "Team creation is closed because Round 1 has already started.",
  INVALID_TEAM_NAME: "Team name must be between 2 and 80 valid characters.",
  TEAM_NAME_ALREADY_EXISTS:
    "A team with that name already exists. Choose a distinct team name or join the existing team with its code.",
  INVALID_TEAM_DOMAIN:
    "Select a valid startup domain (SaaS, FinTech, HealthTech, Marketplace, Consumer App, EdTech, ClimateTech, or Developer Tools).",
  DOMAIN_LOCKED:
    "Your startup domain is locked because Round 1 has already started.",
  CEO_ONLY_DOMAIN_CHANGE:
    "Only your team's CEO can change the startup domain before Round 1 begins.",
  TEAM_DOMAIN_REQUIRED:
    "Every active team must have a selected startup domain before Round 1 begins.",
  DISPLAY_NAME_REQUIRED:
    "Please enter your display name (at least 2 characters).",
  INVALID_TEAM_ROLE: "Select a valid executive role: CEO, CTO, CFO, or CMO.",
  ROLE_ALREADY_CLAIMED:
    "That executive role was just claimed by another teammate. Choose an available role.",
  TEAM_FULL: "All four executive roles on this team are already occupied.",
  INCONSISTENT_ONBOARDING_STATE:
    "Your team assignment is in an inconsistent state. Please contact an administrator.",
  ONBOARDING_FAILED: "Unable to complete team onboarding. Please try again.",
};

export function mapOnboardingRpcError(rawMessage?: string | null): {
  code: OnboardingErrorCode;
  message: string;
} {
  const normalized = (rawMessage ?? "").trim().toUpperCase();
  const knownCodes = Object.keys(
    ONBOARDING_ERROR_MESSAGES
  ) as OnboardingErrorCode[];

  for (const code of knownCodes) {
    if (normalized.includes(code)) {
      return { code, message: ONBOARDING_ERROR_MESSAGES[code] };
    }
  }

  return {
    code: "ONBOARDING_FAILED",
    message: ONBOARDING_ERROR_MESSAGES.ONBOARDING_FAILED,
  };
}

export function evaluateOnboardingState(profile: AuthProfile): OnboardingState {
  const hasTeam = profile.teamId !== null;
  const hasRole = profile.teamRole !== null;

  if (hasTeam && hasRole) {
    return {
      status: "JOINED",
      onboarded: true,
      inconsistent: false,
      teamId: profile.teamId,
      teamRole: profile.teamRole,
    };
  }

  if (hasTeam !== hasRole) {
    return {
      status: "NOT_JOINED",
      onboarded: false,
      inconsistent: true,
      teamId: profile.teamId,
      teamRole: profile.teamRole,
    };
  }

  return {
    status: "NOT_JOINED",
    onboarded: false,
    inconsistent: false,
    teamId: null,
    teamRole: null,
  };
}

export function getOnboardingRedirectTarget(
  currentRoute: "/team" | "/team/onboarding",
  state: OnboardingState
): "/team" | "/team/onboarding" | null {
  if (currentRoute === "/team" && !state.onboarded) {
    return "/team/onboarding";
  }
  if (currentRoute === "/team/onboarding" && state.onboarded) {
    return "/team";
  }
  return null;
}
