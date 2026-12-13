import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import {
  assertSystemRole,
  assertTeamMembership,
  assertTeamRole,
} from "@/modules/auth/server/policies";
import {
  SYSTEM_ROLES,
  TEAM_ROLES,
  UnauthenticatedError,
  type AuthContext,
  type SystemRole,
  type TeamRole,
} from "@/modules/auth/types";

function isSystemRole(value: string): value is SystemRole {
  return (SYSTEM_ROLES as readonly string[]).includes(value);
}

function isTeamRole(value: string | null): value is TeamRole {
  return value !== null && (TEAM_ROLES as readonly string[]).includes(value);
}

/**
 * Derives authoritative identity and role/team membership strictly from
 * the verified Supabase session (auth.uid()) and public.profiles.
 * Never accepts client-supplied user IDs or role claims.
 */
export async function requireUser(): Promise<AuthContext> {
  const supabase = await createServerSupabaseClient();
  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    throw new UnauthenticatedError();
  }

  const { data: profile, error: profileError } = await supabase
    .from("profiles")
    .select("id, full_name, system_role, team_id, team_role, is_active")
    .eq("id", user.id)
    .single();

  if (profileError || !profile || !isSystemRole(profile.system_role)) {
    throw new UnauthenticatedError("Authoritative user profile not found");
  }

  if (profile.is_active === false) {
    throw new UnauthenticatedError(
      "Account has been deactivated by an administrator."
    );
  }

  return {
    userId: user.id,
    email: user.email ?? null,
    profile: {
      id: profile.id,
      fullName: profile.full_name,
      systemRole: profile.system_role,
      teamId: profile.team_id,
      teamRole: isTeamRole(profile.team_role) ? profile.team_role : null,
    },
  };
}

export async function requireSystemRole(
  allowed: SystemRole | readonly SystemRole[]
): Promise<AuthContext> {
  const ctx = await requireUser();
  return assertSystemRole(ctx, allowed);
}

export async function requireTeamMembership() {
  const ctx = await requireUser();
  return assertTeamMembership(ctx);
}

export async function requireTeamRole(allowed: TeamRole | readonly TeamRole[]) {
  const ctx = await requireUser();
  return assertTeamRole(ctx, allowed);
}
