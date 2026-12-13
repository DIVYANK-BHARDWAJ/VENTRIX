"use server";

import { revalidatePath } from "next/cache";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";
import {
  bootstrapFirstAdmin,
  changeStaffRole,
  createStaffAccount,
  getStaffWorkspaceSnapshot,
  resetStaffPassword,
  toggleStaffActiveStatus,
} from "@/modules/staff/server/service";
import type {
  ProvisionedStaffResult,
  ResetPasswordResult,
  StaffRole,
  StaffWorkspaceSnapshot,
} from "@/modules/staff/types";
import { StaffServiceError } from "@/modules/staff/utils/helpers";

export type StaffActionResult<T> =
  | { readonly ok: true; readonly data: T }
  | { readonly ok: false; readonly code: string; readonly message: string };

function handleStaffActionError<T>(error: unknown): StaffActionResult<T> {
  if (error instanceof UnauthenticatedError) {
    return { ok: false, code: "UNAUTHENTICATED", message: error.message };
  }
  if (error instanceof ForbiddenError) {
    return { ok: false, code: "NOT_ADMIN", message: error.message };
  }
  if (error instanceof StaffServiceError) {
    return { ok: false, code: error.code, message: error.message };
  }
  return {
    ok: false,
    code: "STAFF_ACTION_FAILED",
    message: error instanceof Error ? error.message : "Unexpected staff error.",
  };
}

export async function bootstrapFirstAdminAction(
  rawInput: unknown
): Promise<
  StaffActionResult<{ userId: string; email: string; fullName: string }>
> {
  try {
    const result = await bootstrapFirstAdmin(rawInput);
    revalidatePath("/setup/bootstrap-admin");
    return { ok: true, data: result };
  } catch (error) {
    return handleStaffActionError(error);
  }
}

export async function getStaffWorkspaceAction(): Promise<
  StaffActionResult<StaffWorkspaceSnapshot>
> {
  try {
    const ctx = await requireSystemRole("ADMIN");
    const snapshot = await getStaffWorkspaceSnapshot(ctx.userId);
    return { ok: true, data: snapshot };
  } catch (error) {
    return handleStaffActionError(error);
  }
}

export async function createStaffUserAction(
  rawInput: unknown
): Promise<StaffActionResult<ProvisionedStaffResult>> {
  try {
    const ctx = await requireSystemRole("ADMIN");
    const result = await createStaffAccount(ctx.userId, rawInput);
    revalidatePath("/admin");
    revalidatePath("/admin/staff");
    return { ok: true, data: result };
  } catch (error) {
    return handleStaffActionError(error);
  }
}

export async function changeStaffRoleAction(
  rawInput: unknown
): Promise<StaffActionResult<{ userId: string; newRole: StaffRole }>> {
  try {
    const ctx = await requireSystemRole("ADMIN");
    const result = await changeStaffRole(ctx.userId, rawInput);
    revalidatePath("/admin");
    revalidatePath("/admin/staff");
    return { ok: true, data: result };
  } catch (error) {
    return handleStaffActionError(error);
  }
}

export async function toggleStaffStatusAction(
  rawInput: unknown
): Promise<StaffActionResult<{ userId: string; isActive: boolean }>> {
  try {
    const ctx = await requireSystemRole("ADMIN");
    const result = await toggleStaffActiveStatus(ctx.userId, rawInput);
    revalidatePath("/admin");
    revalidatePath("/admin/staff");
    return { ok: true, data: result };
  } catch (error) {
    return handleStaffActionError(error);
  }
}

export async function resetStaffPasswordAction(
  rawInput: unknown
): Promise<StaffActionResult<ResetPasswordResult>> {
  try {
    const ctx = await requireSystemRole("ADMIN");
    const result = await resetStaffPassword(ctx.userId, rawInput);
    revalidatePath("/admin/staff");
    return { ok: true, data: result };
  } catch (error) {
    return handleStaffActionError(error);
  }
}
