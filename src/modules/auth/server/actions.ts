"use server";

import { requireUser } from "@/modules/auth/server/guards";

export async function resolvePostLoginRedirectAction(): Promise<
  "/admin" | "/judge" | "/team" | "/join"
> {
  try {
    const ctx = await requireUser();
    if (ctx.profile.systemRole === "ADMIN") {
      return "/admin";
    }
    if (ctx.profile.systemRole === "JUDGE") {
      return "/judge";
    }
    if (ctx.profile.teamId && ctx.profile.teamRole) {
      return "/team";
    }
    return "/join";
  } catch {
    return "/login" as never;
  }
}
