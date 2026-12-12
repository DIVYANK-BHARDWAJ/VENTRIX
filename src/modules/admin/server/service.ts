import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import type { AdminControlTowerSnapshot } from "@/modules/admin/types";
import {
  AdminControlError,
  mapAdminRpcError,
  parseAdminControlTowerSnapshot,
} from "@/modules/admin/utils/helpers";
import { requireSystemRole } from "@/modules/auth/server/guards";

export async function getAdminControlTowerSnapshot(): Promise<AdminControlTowerSnapshot> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc(
    "get_admin_control_tower_snapshot"
  );

  if (error) {
    const mapped = mapAdminRpcError(error.message);
    throw new AdminControlError(mapped.code, mapped.message);
  }

  return parseAdminControlTowerSnapshot(data);
}
