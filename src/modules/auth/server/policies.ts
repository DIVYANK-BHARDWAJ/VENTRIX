import {
  ForbiddenError,
  type AuthContext,
  type SystemRole,
  type TeamRole,
} from "@/modules/auth/types";

export function assertSystemRole(
  ctx: AuthContext,
  allowed: SystemRole | readonly SystemRole[]
): AuthContext {
  const roles = Array.isArray(allowed) ? allowed : [allowed];
  if (!roles.includes(ctx.profile.systemRole)) {
    throw new ForbiddenError(
      `Role ${ctx.profile.systemRole} is not permitted for this resource`
    );
  }
  return ctx;
}

export function assertTeamMembership(ctx: AuthContext): AuthContext & {
  readonly profile: AuthContext["profile"] & { readonly teamId: string };
} {
  if (!ctx.profile.teamId) {
    throw new ForbiddenError("Team membership is required");
  }
  return ctx as AuthContext & {
    readonly profile: AuthContext["profile"] & { readonly teamId: string };
  };
}

export function assertTeamRole(
  ctx: AuthContext,
  allowed: TeamRole | readonly TeamRole[]
): AuthContext & {
  readonly profile: AuthContext["profile"] & {
    readonly teamId: string;
    readonly teamRole: TeamRole;
  };
} {
  const memberCtx = assertTeamMembership(ctx);
  const roles = Array.isArray(allowed) ? allowed : [allowed];
  if (
    !memberCtx.profile.teamRole ||
    !roles.includes(memberCtx.profile.teamRole)
  ) {
    throw new ForbiddenError("Required team role not assigned");
  }
  return memberCtx as AuthContext & {
    readonly profile: AuthContext["profile"] & {
      readonly teamId: string;
      readonly teamRole: TeamRole;
    };
  };
}
