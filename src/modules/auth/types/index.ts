export const SYSTEM_ROLES = ["PARTICIPANT", "JUDGE", "ADMIN"] as const;
export type SystemRole = (typeof SYSTEM_ROLES)[number];

export const TEAM_ROLES = ["CEO", "CTO", "CFO", "CMO"] as const;
export type TeamRole = (typeof TEAM_ROLES)[number];

export interface AuthProfile {
  readonly id: string;
  readonly fullName: string | null;
  readonly systemRole: SystemRole;
  readonly teamId: string | null;
  readonly teamRole: TeamRole | null;
}

export interface AuthContext {
  readonly userId: string;
  readonly email: string | null;
  readonly profile: AuthProfile;
}

export class UnauthenticatedError extends Error {
  readonly code = "UNAUTHENTICATED" as const;
  constructor(message = "Authentication required") {
    super(message);
    this.name = "UnauthenticatedError";
  }
}

export class ForbiddenError extends Error {
  readonly code = "FORBIDDEN" as const;
  constructor(message = "Insufficient permissions") {
    super(message);
    this.name = "ForbiddenError";
  }
}
