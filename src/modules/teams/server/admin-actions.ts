"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole } from "@/modules/auth/server/guards";
import {
  ForbiddenError,
  TEAM_ROLES,
  UnauthenticatedError,
  type TeamRole,
} from "@/modules/auth/types";
import type { AdminTeamManagementSnapshot } from "@/modules/teams/types";
import { startupDomainSchema } from "@/modules/teams/schemas/onboarding";

export type AdminTeamActionResult<T> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

const createTeamInputSchema = z
  .object({
    name: z
      .string()
      .trim()
      .min(2, "Team name must be at least 2 characters.")
      .max(80, "Team name cannot exceed 80 characters."),
    domain: startupDomainSchema,
  })
  .strict();

const releaseRoleInputSchema = z
  .object({
    teamId: z.string().uuid("Invalid team ID."),
    teamRole: z.enum(TEAM_ROLES),
    confirmActiveEvent: z.boolean().default(false),
  })
  .strict();

const reassignRoleInputSchema = z
  .object({
    teamId: z.string().uuid("Invalid team ID."),
    fromRole: z.enum(TEAM_ROLES),
    toRole: z.enum(TEAM_ROLES),
    confirmActiveEvent: z.boolean().default(false),
  })
  .strict();

function mapAdminTeamError(raw: string): { code: string; message: string } {
  const upper = raw.toUpperCase();
  if (upper.includes("INVALID_TEAM_DOMAIN")) {
    return {
      code: "INVALID_TEAM_DOMAIN",
      message:
        "Select a valid startup domain (SaaS, FinTech, HealthTech, Marketplace, Consumer App, EdTech, ClimateTech, or Developer Tools).",
    };
  }
  if (upper.includes("TEAM_NAME_ALREADY_EXISTS")) {
    return {
      code: "TEAM_NAME_ALREADY_EXISTS",
      message: "A team with this name already exists.",
    };
  }
  if (upper.includes("ACTIVE_EVENT_CONFIRMATION_REQUIRED")) {
    return {
      code: "ACTIVE_EVENT_CONFIRMATION_REQUIRED",
      message:
        "Active event in progress. Confirm active-event recovery before modifying this team slot.",
    };
  }
  if (upper.includes("RECOVERY_NOT_ALLOWED_IN_PHASE")) {
    return {
      code: "RECOVERY_NOT_ALLOWED_IN_PHASE",
      message:
        "Participant role recovery is locked during the current competition phase.",
    };
  }
  if (upper.includes("ROLE_ALREADY_CLAIMED")) {
    return {
      code: "ROLE_ALREADY_CLAIMED",
      message: "The target executive role is already occupied.",
    };
  }
  if (upper.includes("ROLE_NOT_CLAIMED")) {
    return {
      code: "ROLE_NOT_CLAIMED",
      message: "That executive role is currently unclaimed.",
    };
  }
  if (upper.includes("NOT_ADMIN")) {
    return { code: "NOT_ADMIN", message: "Administrator privileges required." };
  }
  if (upper.includes("UNAUTHENTICATED")) {
    return { code: "UNAUTHENTICATED", message: "Authentication required." };
  }
  return {
    code: "ADMIN_TEAM_ERROR",
    message: raw || "Unable to complete team management operation.",
  };
}

function handleAuthFailure<T>(err: unknown): AdminTeamActionResult<T> {
  if (err instanceof UnauthenticatedError) {
    return { ok: false, code: "UNAUTHENTICATED", message: err.message };
  }
  if (err instanceof ForbiddenError) {
    return { ok: false, code: "NOT_ADMIN", message: err.message };
  }
  return {
    ok: false,
    code: "ADMIN_TEAM_ERROR",
    message: err instanceof Error ? err.message : "Unexpected error.",
  };
}

export async function adminGetTeamsAndRostersSnapshot(): Promise<AdminTeamManagementSnapshot> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("admin_list_teams_and_rosters");
  if (error) {
    const mapped = mapAdminTeamError(error.message);
    throw new Error(mapped.message);
  }
  const payload = data as AdminTeamManagementSnapshot | null;
  return {
    teams: payload?.teams ?? [],
    auditLogs: payload?.auditLogs ?? [],
  };
}

export async function adminGetTeamsAndRostersAction(): Promise<
  AdminTeamActionResult<AdminTeamManagementSnapshot>
> {
  try {
    const snapshot = await adminGetTeamsAndRostersSnapshot();
    return { ok: true, data: snapshot };
  } catch (err) {
    return handleAuthFailure(err);
  }
}

export async function adminCreateTeamAction(rawInput: unknown): Promise<
  AdminTeamActionResult<{
    teamId: string;
    name: string;
    teamCode: string;
    domain: string;
  }>
> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    return handleAuthFailure(err);
  }

  const parsed = createTeamInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    return {
      ok: false,
      code: "VALIDATION_ERROR",
      message: parsed.error.issues[0]?.message ?? "Invalid team input.",
    };
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("admin_create_team", {
    p_name: parsed.data.name,
    p_domain: parsed.data.domain,
  });

  if (error) {
    const mapped = mapAdminTeamError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  const payload = data as {
    teamId: string;
    name: string;
    teamCode: string;
    domain: string;
  };
  revalidatePath("/admin");
  revalidatePath("/admin/teams");
  return { ok: true, data: payload };
}

export async function adminReleaseParticipantRoleAction(
  rawInput: unknown
): Promise<AdminTeamActionResult<{ teamId: string; releasedRole: TeamRole }>> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    return handleAuthFailure(err);
  }

  const parsed = releaseRoleInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    return {
      ok: false,
      code: "VALIDATION_ERROR",
      message: parsed.error.issues[0]?.message ?? "Invalid release input.",
    };
  }

  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("admin_release_participant_role", {
    p_team_id: parsed.data.teamId,
    p_team_role: parsed.data.teamRole,
    p_confirm_active_event: parsed.data.confirmActiveEvent,
  });

  if (error) {
    const mapped = mapAdminTeamError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/admin");
  revalidatePath("/admin/teams");
  return {
    ok: true,
    data: { teamId: parsed.data.teamId, releasedRole: parsed.data.teamRole },
  };
}

export async function adminReassignParticipantRoleAction(
  rawInput: unknown
): Promise<
  AdminTeamActionResult<{
    teamId: string;
    fromRole: TeamRole;
    toRole: TeamRole;
  }>
> {
  try {
    await requireSystemRole("ADMIN");
  } catch (err) {
    return handleAuthFailure(err);
  }

  const parsed = reassignRoleInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    return {
      ok: false,
      code: "VALIDATION_ERROR",
      message: parsed.error.issues[0]?.message ?? "Invalid reassign input.",
    };
  }

  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("admin_reassign_participant_role", {
    p_team_id: parsed.data.teamId,
    p_from_role: parsed.data.fromRole,
    p_to_role: parsed.data.toRole,
    p_confirm_active_event: parsed.data.confirmActiveEvent,
  });

  if (error) {
    const mapped = mapAdminTeamError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  revalidatePath("/admin");
  revalidatePath("/admin/teams");
  return {
    ok: true,
    data: {
      teamId: parsed.data.teamId,
      fromRole: parsed.data.fromRole,
      toRole: parsed.data.toRole,
    },
  };
}
