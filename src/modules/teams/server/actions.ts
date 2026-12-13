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
  createSelfServiceTeamSchema,
  joinTeamSchema,
  teamCodeSchema,
  updateTeamDomainSchema,
} from "@/modules/teams/schemas/onboarding";
import type {
  CreateTeamResult,
  JoinTeamResult,
  OnboardingErrorCode,
  TeamAvailabilityResult,
  UpdateTeamDomainResult,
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

function isAvailabilityPayload(
  value: unknown
): value is TeamAvailabilityResult {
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
  displayName?: string;
}): Promise<ActionResult<JoinTeamResult>> {
  const parsed = joinTeamSchema.safeParse(input);
  if (!parsed.success) {
    const firstIssue = parsed.error.issues[0];
    const path0 = firstIssue?.path[0];
    const code: OnboardingErrorCode =
      path0 === "teamRole"
        ? "INVALID_TEAM_ROLE"
        : path0 === "displayName"
          ? "DISPLAY_NAME_REQUIRED"
          : "TEAM_NOT_FOUND";
    return {
      ok: false,
      code,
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
        message: "Your session has already joined a team and claimed a role.",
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
    p_display_name: parsed.data.displayName,
  });

  if (error) {
    const mapped = mapOnboardingRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  const payload = data as Record<string, unknown> | null;
  const teamId = (payload?.teamId ?? payload?.team_id) as unknown;
  const teamName = (payload?.teamName ?? payload?.team_name) as unknown;
  const domain = payload?.domain as unknown;
  const teamRole = (payload?.teamRole ?? payload?.team_role) as unknown;
  const displayName = (payload?.displayName ?? null) as string | null;

  if (
    !payload ||
    typeof teamId !== "string" ||
    typeof teamName !== "string" ||
    typeof domain !== "string" ||
    typeof teamRole !== "string"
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
      teamId,
      teamName,
      domain,
      teamRole: teamRole as TeamRole,
      displayName,
    },
  };
}

export async function createTeamAction(
  rawInput: unknown
): Promise<ActionResult<CreateTeamResult>> {
  const parsed = createSelfServiceTeamSchema.safeParse(rawInput);
  if (!parsed.success) {
    const firstIssue = parsed.error.issues[0];
    const path0 = firstIssue?.path[0];
    return {
      ok: false,
      code:
        path0 === "displayName"
          ? "DISPLAY_NAME_REQUIRED"
          : path0 === "domain"
            ? "INVALID_TEAM_DOMAIN"
            : "INVALID_TEAM_NAME",
      message: firstIssue?.message ?? "Invalid team creation input.",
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
        message: "Your session already belongs to a team.",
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
  const { data, error } = await supabase.rpc("create_team_and_claim_ceo", {
    p_team_name: parsed.data.teamName,
    p_display_name: parsed.data.displayName,
    p_domain: parsed.data.domain,
  });

  if (error) {
    const mapped = mapOnboardingRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  const payload = data as Record<string, unknown> | null;
  if (
    !payload ||
    typeof payload.teamId !== "string" ||
    typeof payload.teamName !== "string" ||
    typeof payload.teamCode !== "string" ||
    typeof payload.domain !== "string" ||
    typeof payload.displayName !== "string"
  ) {
    return {
      ok: false,
      code: "ONBOARDING_FAILED",
      message: "Unable to create team. Please try again.",
    };
  }

  return {
    ok: true,
    data: {
      teamId: payload.teamId,
      teamName: payload.teamName,
      teamCode: payload.teamCode,
      domain: payload.domain,
      teamRole: "CEO",
      displayName: payload.displayName,
    },
  };
}

export async function updateTeamDomainAction(
  rawInput: unknown
): Promise<ActionResult<UpdateTeamDomainResult>> {
  const parsed = updateTeamDomainSchema.safeParse(rawInput);
  if (!parsed.success) {
    return {
      ok: false,
      code: "INVALID_TEAM_DOMAIN",
      message:
        parsed.error.issues[0]?.message ?? "Select a valid startup domain.",
    };
  }

  try {
    const ctx = await requireSystemRole("PARTICIPANT");
    const state = evaluateOnboardingState(ctx.profile);
    if (!state.onboarded || !state.teamId) {
      return {
        ok: false,
        code: "TEAM_NOT_FOUND",
        message: "Join or create a team before updating its domain.",
      };
    }
    if (ctx.profile.teamRole !== "CEO") {
      return {
        ok: false,
        code: "CEO_ONLY_DOMAIN_CHANGE",
        message:
          "Only your team's CEO can change the startup domain before Round 1 begins.",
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
  const { data, error } = await supabase.rpc("update_team_domain", {
    p_domain: parsed.data.domain,
  });

  if (error) {
    const mapped = mapOnboardingRpcError(error.message);
    return { ok: false, code: mapped.code, message: mapped.message };
  }

  const payload = data as Record<string, unknown> | null;
  if (
    !payload ||
    typeof payload.teamId !== "string" ||
    typeof payload.domain !== "string"
  ) {
    return {
      ok: false,
      code: "ONBOARDING_FAILED",
      message: "Unable to update team domain.",
    };
  }

  return {
    ok: true,
    data: {
      teamId: payload.teamId,
      domain: payload.domain,
      scenariosRegenerated: Boolean(payload.scenariosRegenerated),
    },
  };
}

export async function logoutAction(): Promise<never> {
  const supabase = await createServerSupabaseClient();
  await supabase.auth.signOut();
  redirect("/");
}
