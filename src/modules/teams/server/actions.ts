"use server";

import { redirect } from "next/navigation";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole } from "@/modules/auth/server/guards";
import {
  TEAM_ROLES,
  UnauthenticatedError,
  type TeamRole,
} from "@/modules/auth/types";
import {
  joinTeamSchema,
  teamCodeSchema,
} from "@/modules/teams/schemas/onboarding";
import type {
  JoinTeamResult,
  OnboardingErrorCode,
  RoleAvailability,
  TeamAvailabilityResult,
} from "@/modules/teams/types";
import {
  evaluateOnboardingState,
  mapOnboardingRpcError,
} from "@/modules/teams/utils/errors";

export type ActionResult<T> =
  | { readonly ok: true; readonly data: T }
  | {
      readonly ok: false;
      readonly code: OnboardingErrorCode;
      readonly message: string;
    };

function isAvailabilityPayload(value: unknown): value is {
  teamName: string;
  domain: string;
  roles: Record<TeamRole, RoleAvailability>;
} {
  if (!value || typeof value !== "object") return false;
  const obj = value as Record<string, unknown>;
  if (typeof obj.teamName !== "string" || typeof obj.domain !== "string") {
    return false;
  }
  if (!obj.roles || typeof obj.roles !== "object") return false;
  const roles = obj.roles as Record<string, unknown>;
  return TEAM_ROLES.every(
    (r) => roles[r] === "AVAILABLE" || roles[r] === "TAKEN"
  );
}

export async function checkTeamAvailabilityAction(
  rawTeamCode: string
): Promise<ActionResult<TeamAvailabilityResult>> {
  const parsed = teamCodeSchema.safeParse(rawTeamCode);
  if (!parsed.success) {
    return {
      ok: false,
      code: "TEAM_NOT_FOUND",
      message: parsed.error.issues[0]?.message ?? "Invalid team code.",
    };
  }

  try {
    await requireSystemRole("PARTICIPANT");
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      return mapOnboardingRpcError("UNAUTHENTICATED") as ActionResult<never>;
    }
    return mapOnboardingRpcError("NOT_PARTICIPANT") as ActionResult<never>;
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_team_role_availability", {
    p_team_code: parsed.data,
  });

  if (error) {
    const mapped = mapOnboardingRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  if (!isAvailabilityPayload(data)) {
    return {
      ok: false,
      code: "ONBOARDING_FAILED",
      message: "Unexpected team availability response.",
    };
  }

  return { ok: true, data };
}

export async function joinTeamAction(input: {
  teamCode: string;
  teamRole: string;
}): Promise<ActionResult<JoinTeamResult>> {
  const parsed = joinTeamSchema.safeParse(input);
  if (!parsed.success) {
    const firstIssue = parsed.error.issues[0];
    const isRoleIssue = firstIssue?.path[0] === "teamRole";
    return {
      ok: false,
      code: isRoleIssue ? "INVALID_TEAM_ROLE" : "TEAM_NOT_FOUND",
      message: firstIssue?.message ?? "Invalid onboarding input.",
    };
  }

  try {
    const ctx = await requireSystemRole("PARTICIPANT");
    const state = evaluateOnboardingState(ctx.profile);
    if (state.inconsistent) {
      return {
        ok: false,
        code: "INCONSISTENT_ONBOARDING_STATE",
        message:
          "Your team assignment is in an inconsistent state. Please contact an administrator.",
      };
    }
    if (state.onboarded) {
      return {
        ok: false,
        code: "ALREADY_ONBOARDED",
        message: "Your account has already joined a team and claimed a role.",
      };
    }
  } catch (err) {
    if (err instanceof UnauthenticatedError) {
      const mapped = mapOnboardingRpcError("UNAUTHENTICATED");
      return { ok: false, code: mapped.code, message: mapped.message };
    }
    const mapped = mapOnboardingRpcError("NOT_PARTICIPANT");
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("join_team_and_claim_role", {
    p_team_code: parsed.data.teamCode,
    p_team_role: parsed.data.teamRole,
  });

  if (error) {
    const mapped = mapOnboardingRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  const payload = data as Record<string, unknown> | null;
  if (
    !payload ||
    typeof payload.team_id !== "string" ||
    typeof payload.team_name !== "string" ||
    typeof payload.domain !== "string" ||
    typeof payload.team_role !== "string"
  ) {
    return {
      ok: false,
      code: "ONBOARDING_FAILED",
      message: "Unable to complete team onboarding. Please try again.",
    };
  }

  return {
    ok: true,
    data: {
      teamId: payload.team_id,
      teamName: payload.team_name,
      domain: payload.domain,
      teamRole: payload.team_role as TeamRole,
    },
  };
}

export async function logoutAction(): Promise<never> {
  const supabase = await createServerSupabaseClient();
  await supabase.auth.signOut();
  redirect("/login");
}
