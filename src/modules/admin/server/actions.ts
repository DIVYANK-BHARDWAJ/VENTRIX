"use server";

import { getAdminControlTowerSnapshot } from "@/modules/admin/server/service";
import type { AdminControlTowerSnapshot } from "@/modules/admin/types";
import { AdminControlError } from "@/modules/admin/utils/helpers";
import { ForbiddenError, UnauthenticatedError } from "@/modules/auth/types";

export type AdminSnapshotActionResult =
  | {
      readonly ok: true;
      readonly snapshot: AdminControlTowerSnapshot;
    }
  | {
      readonly ok: false;
      readonly code: string;
      readonly message: string;
    };

export async function getAdminControlTowerSnapshotAction(): Promise<AdminSnapshotActionResult> {
  try {
    const snapshot = await getAdminControlTowerSnapshot();
    return { ok: true, snapshot };
  } catch (error) {
    if (error instanceof UnauthenticatedError) {
      return {
        ok: false,
        code: "UNAUTHENTICATED",
        message: "Authentication is required.",
      };
    }
    if (error instanceof ForbiddenError) {
      return {
        ok: false,
        code: "NOT_ADMIN",
        message: "Only administrators can access the Control Tower.",
      };
    }
    if (error instanceof AdminControlError) {
      return {
        ok: false,
        code: error.code,
        message: error.message,
      };
    }
    return {
      ok: false,
      code: "ADMIN_SNAPSHOT_FAILED",
      message: "Unable to refresh Control Tower snapshot.",
    };
  }
}
