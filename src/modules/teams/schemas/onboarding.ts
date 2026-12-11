import { z } from "zod";
import { TEAM_ROLES } from "@/modules/auth/types";

export const teamCodeSchema = z
  .string()
  .trim()
  .min(2, "Team code must be at least 2 characters")
  .max(32, "Team code must be 32 characters or fewer");

export const joinTeamSchema = z.object({
  teamCode: teamCodeSchema,
  teamRole: z.enum(TEAM_ROLES, {
    error: "Select a valid executive role (CEO, CTO, CFO, or CMO)",
  }),
});

export type JoinTeamInput = z.infer<typeof joinTeamSchema>;
