export {
  SYSTEM_ROLES,
  TEAM_ROLES,
  UnauthenticatedError,
  ForbiddenError,
  type SystemRole,
  type TeamRole,
  type AuthProfile,
  type AuthContext,
} from "@/modules/auth/types";

export const MODULE_BOUNDARY = {
  id: "auth",
  name: "Authentication & Authorization",
} as const;
