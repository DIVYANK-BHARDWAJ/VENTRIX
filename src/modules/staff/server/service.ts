import "server-only";
import { getServerEnv } from "@/lib/env.server";
import { createAdminSupabaseClient } from "@/lib/supabase/admin";
import {
  bootstrapAdminInputSchema,
  changeStaffRoleInputSchema,
  createStaffInputSchema,
  resetStaffPasswordInputSchema,
  toggleStaffStatusInputSchema,
} from "@/modules/staff/schemas/staff";
import type {
  BootstrapStatus,
  ProvisionedStaffResult,
  ResetPasswordResult,
  StaffAuditAction,
  StaffAuditEntry,
  StaffMember,
  StaffRole,
  StaffWorkspaceSnapshot,
} from "@/modules/staff/types";
import {
  generateSecureTemporaryPassword,
  mapStaffError,
  StaffServiceError,
  timingSafeSecretMatch,
} from "@/modules/staff/utils/helpers";

export async function getBootstrapStatus(): Promise<BootstrapStatus> {
  const serverEnv = getServerEnv();
  const admin = createAdminSupabaseClient();

  const { count, error } = await admin
    .from("profiles")
    .select("id", { count: "exact", head: true })
    .eq("system_role", "ADMIN")
    .eq("is_active", true);

  if (error) {
    throw new StaffServiceError("BOOTSTRAP_STATUS_ERROR", error.message);
  }

  return {
    completed: (count ?? 0) > 0,
    secretConfigured: Boolean(serverEnv.VENTRIX_BOOTSTRAP_ADMIN_SECRET),
  };
}

export async function bootstrapFirstAdmin(rawInput: unknown): Promise<{
  userId: string;
  email: string;
  fullName: string;
}> {
  const parsed = bootstrapAdminInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    throw new StaffServiceError(
      "VALIDATION_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid bootstrap input."
    );
  }

  const serverEnv = getServerEnv();
  const expectedSecret = serverEnv.VENTRIX_BOOTSTRAP_ADMIN_SECRET;
  if (!expectedSecret) {
    const mapped = mapStaffError("BOOTSTRAP_SECRET_NOT_CONFIGURED");
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  if (!timingSafeSecretMatch(parsed.data.bootstrapSecret, expectedSecret)) {
    const mapped = mapStaffError("INVALID_BOOTSTRAP_SECRET");
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  const admin = createAdminSupabaseClient();

  // Fast pre-check before Auth creation (authoritative lock is inside PostgreSQL RPC)
  const { count, error: countError } = await admin
    .from("profiles")
    .select("id", { count: "exact", head: true })
    .eq("system_role", "ADMIN")
    .eq("is_active", true);

  if (countError) {
    throw new StaffServiceError("BOOTSTRAP_STATUS_ERROR", countError.message);
  }
  if ((count ?? 0) > 0) {
    const mapped = mapStaffError("BOOTSTRAP_ALREADY_COMPLETED");
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  const { data: created, error: createError } =
    await admin.auth.admin.createUser({
      email: parsed.data.email,
      password: parsed.data.password,
      email_confirm: true,
      user_metadata: {
        full_name: parsed.data.fullName,
      },
    });

  if (createError || !created.user) {
    const mapped = mapStaffError(createError?.message ?? "CREATE_USER_FAILED");
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  const createdUserId = created.user.id;

  const { error: claimError } = await admin.rpc("bootstrap_claim_first_admin", {
    p_user_id: createdUserId,
    p_full_name: parsed.data.fullName,
  });

  if (claimError) {
    // Compensate: remove orphan Auth user so failed/raced bootstrap leaves zero residue
    await admin.auth.admin.deleteUser(createdUserId);
    const mapped = mapStaffError(claimError.message);
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  return {
    userId: createdUserId,
    email: parsed.data.email,
    fullName: parsed.data.fullName,
  };
}

export async function getStaffWorkspaceSnapshot(
  currentUserId: string
): Promise<StaffWorkspaceSnapshot> {
  const admin = createAdminSupabaseClient();

  const [profilesRes, usersRes, auditRes] = await Promise.all([
    admin
      .from("profiles")
      .select("id, full_name, system_role, is_active, created_at")
      .in("system_role", ["ADMIN", "JUDGE"]),
    admin.auth.admin.listUsers({ page: 1, perPage: 1000 }),
    admin
      .from("staff_audit_logs")
      .select(
        "id, actor_user_id, target_user_id, action, old_role, new_role, created_at"
      )
      .order("created_at", { ascending: false })
      .limit(50),
  ]);

  if (profilesRes.error) {
    throw new StaffServiceError("STAFF_QUERY_ERROR", profilesRes.error.message);
  }
  if (usersRes.error) {
    throw new StaffServiceError(
      "STAFF_AUTH_QUERY_ERROR",
      usersRes.error.message
    );
  }

  const emailById = new Map<string, string>();
  const createdById = new Map<string, string>();
  for (const u of usersRes.data.users) {
    if (u.email) {
      emailById.set(u.id, u.email);
    }
    if (u.created_at) {
      createdById.set(u.id, u.created_at);
    }
  }

  const members: StaffMember[] = (profilesRes.data ?? [])
    .map((p) => ({
      userId: p.id,
      email: emailById.get(p.id) ?? "unknown@ventrix.local",
      fullName: p.full_name,
      systemRole: (p.system_role === "ADMIN" ? "ADMIN" : "JUDGE") as StaffRole,
      isActive: p.is_active,
      createdAt: createdById.get(p.id) ?? p.created_at,
    }))
    .sort((a, b) => {
      if (a.systemRole !== b.systemRole) {
        return a.systemRole === "ADMIN" ? -1 : 1;
      }
      const labelA = (a.fullName ?? a.email).toLowerCase();
      const labelB = (b.fullName ?? b.email).toLowerCase();
      return labelA.localeCompare(labelB);
    });

  const labelById = new Map<string, string>();
  for (const m of members) {
    labelById.set(
      m.userId,
      m.fullName ? `${m.fullName} (${m.email})` : m.email
    );
  }

  const auditLogs: StaffAuditEntry[] = (auditRes.data ?? []).map((row) => ({
    id: row.id,
    actorUserId: row.actor_user_id,
    actorLabel: row.actor_user_id
      ? (labelById.get(row.actor_user_id) ?? row.actor_user_id)
      : "System",
    targetUserId: row.target_user_id,
    targetLabel: labelById.get(row.target_user_id) ?? row.target_user_id,
    action: row.action as StaffAuditAction,
    oldRole: row.old_role,
    newRole: row.new_role,
    createdAt: row.created_at,
  }));

  const adminCount = members.filter((m) => m.systemRole === "ADMIN").length;
  const judgeCount = members.filter((m) => m.systemRole === "JUDGE").length;
  const activeAdminCount = members.filter(
    (m) => m.systemRole === "ADMIN" && m.isActive
  ).length;
  const activeJudgeCount = members.filter(
    (m) => m.systemRole === "JUDGE" && m.isActive
  ).length;

  return {
    adminCount,
    judgeCount,
    activeAdminCount,
    activeJudgeCount,
    currentUserId,
    members,
    auditLogs,
  };
}

export async function createStaffAccount(
  actorUserId: string,
  rawInput: unknown
): Promise<ProvisionedStaffResult> {
  const parsed = createStaffInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    throw new StaffServiceError(
      "VALIDATION_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid staff creation input."
    );
  }

  const tempPassword =
    parsed.data.temporaryPassword ?? generateSecureTemporaryPassword(16);

  const admin = createAdminSupabaseClient();

  const { data: created, error: createError } =
    await admin.auth.admin.createUser({
      email: parsed.data.email,
      password: tempPassword,
      email_confirm: true,
      user_metadata: {
        full_name: parsed.data.fullName,
      },
    });

  if (createError || !created.user) {
    const mapped = mapStaffError(createError?.message ?? "CREATE_USER_FAILED");
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  const targetUserId = created.user.id;

  const { error: roleError } = await admin.rpc("set_staff_system_role", {
    p_user_id: targetUserId,
    p_role: parsed.data.systemRole,
    p_actor_user_id: actorUserId,
  });

  if (roleError) {
    await admin.auth.admin.deleteUser(targetUserId);
    const mapped = mapStaffError(roleError.message);
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  return {
    userId: targetUserId,
    email: parsed.data.email,
    fullName: parsed.data.fullName,
    systemRole: parsed.data.systemRole,
    temporaryPassword: tempPassword,
  };
}

export async function changeStaffRole(
  actorUserId: string,
  rawInput: unknown
): Promise<{ userId: string; newRole: StaffRole }> {
  const parsed = changeStaffRoleInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    throw new StaffServiceError(
      "VALIDATION_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid role change input."
    );
  }

  const admin = createAdminSupabaseClient();
  const { error } = await admin.rpc("set_staff_system_role", {
    p_user_id: parsed.data.userId,
    p_role: parsed.data.newRole,
    p_actor_user_id: actorUserId,
  });

  if (error) {
    const mapped = mapStaffError(error.message);
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  return {
    userId: parsed.data.userId,
    newRole: parsed.data.newRole,
  };
}

export async function toggleStaffActiveStatus(
  actorUserId: string,
  rawInput: unknown
): Promise<{ userId: string; isActive: boolean }> {
  const parsed = toggleStaffStatusInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    throw new StaffServiceError(
      "VALIDATION_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid status update input."
    );
  }

  const admin = createAdminSupabaseClient();

  const { error: rpcError } = await admin.rpc("set_staff_active_status", {
    p_user_id: parsed.data.userId,
    p_is_active: parsed.data.isActive,
    p_actor_user_id: actorUserId,
  });

  if (rpcError) {
    const mapped = mapStaffError(rpcError.message);
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  const { error: banError } = await admin.auth.admin.updateUserById(
    parsed.data.userId,
    {
      ban_duration: parsed.data.isActive ? "none" : "876000h",
    }
  );

  if (banError) {
    // Compensate profile status if Auth ban/unban call failed
    await admin.rpc("set_staff_active_status", {
      p_user_id: parsed.data.userId,
      p_is_active: !parsed.data.isActive,
      p_actor_user_id: actorUserId,
    });
    const mapped = mapStaffError(banError.message);
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  return {
    userId: parsed.data.userId,
    isActive: parsed.data.isActive,
  };
}

export async function resetStaffPassword(
  actorUserId: string,
  rawInput: unknown
): Promise<ResetPasswordResult> {
  const parsed = resetStaffPasswordInputSchema.safeParse(rawInput);
  if (!parsed.success) {
    throw new StaffServiceError(
      "VALIDATION_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid password reset input."
    );
  }

  const admin = createAdminSupabaseClient();

  const { data: targetProfile, error: profileError } = await admin
    .from("profiles")
    .select("id, system_role")
    .eq("id", parsed.data.userId)
    .single();

  if (profileError || !targetProfile) {
    const mapped = mapStaffError("TARGET_USER_NOT_FOUND");
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  if (
    targetProfile.system_role !== "ADMIN" &&
    targetProfile.system_role !== "JUDGE"
  ) {
    throw new StaffServiceError(
      "NOT_STAFF_ACCOUNT",
      "Password reset via Staff & Access is restricted to ADMIN and JUDGE accounts."
    );
  }

  const nextPassword =
    parsed.data.temporaryPassword ?? generateSecureTemporaryPassword(16);

  const { data: updatedUser, error: updateError } =
    await admin.auth.admin.updateUserById(parsed.data.userId, {
      password: nextPassword,
    });

  if (updateError || !updatedUser.user) {
    const mapped = mapStaffError(
      updateError?.message ?? "PASSWORD_RESET_FAILED"
    );
    throw new StaffServiceError(mapped.code, mapped.message);
  }

  await admin.rpc("record_staff_audit_event", {
    p_actor_user_id: actorUserId,
    p_target_user_id: parsed.data.userId,
    p_action: "STAFF_PASSWORD_RESET",
    p_old_role: targetProfile.system_role,
    p_new_role: targetProfile.system_role,
    p_details: { method: "admin_temp_password" },
  });

  return {
    userId: parsed.data.userId,
    email: updatedUser.user.email ?? "unknown@ventrix.local",
    temporaryPassword: nextPassword,
  };
}
