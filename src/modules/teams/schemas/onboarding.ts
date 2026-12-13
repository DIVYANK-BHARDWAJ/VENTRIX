import { z } from "zod";
import { TEAM_ROLES } from "@/modules/auth/types";
import { resolveStartupDomain } from "@/modules/teams/constants/domains";

const NO_CONTROL_CHARS = /^[^\u0000-\u001F\u007F]*$/;

export const startupDomainSchema = z
  .string()
  .trim()
  .min(1, "Select a startup domain")
  .transform((val, ctx) => {
    const profile = resolveStartupDomain(val);
    if (!profile) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message:
          "Select a valid startup domain (SaaS, FinTech, HealthTech, Marketplace, Consumer App, EdTech, ClimateTech, or Developer Tools)",
      });
      return z.NEVER;
    }
    return profile.label;
  });

export const teamCodeSchema = z
  .string()
  .trim()
  .min(2, "Team code must be at least 2 characters")
  .max(32, "Team code must be 32 characters or fewer");

export const displayNameSchema = z
  .string()
  .trim()
  .min(2, "Your name must be at least 2 characters")
  .max(100, "Your name cannot exceed 100 characters")
  .regex(NO_CONTROL_CHARS, "Your name contains invalid characters");

export const teamNameSchema = z
  .string()
  .trim()
  .min(2, "Team name must be at least 2 characters")
  .max(80, "Team name cannot exceed 80 characters")
  .regex(NO_CONTROL_CHARS, "Team name contains invalid characters");

export const createSelfServiceTeamSchema = z
  .object({
    teamName: teamNameSchema,
    displayName: displayNameSchema,
    domain: startupDomainSchema,
  })
  .strict();

export const updateTeamDomainSchema = z
  .object({
    domain: startupDomainSchema,
  })
  .strict();

export const joinTeamSchema = z.object({
  teamCode: teamCodeSchema,
  displayName: displayNameSchema.optional(),
  teamRole: z.enum(TEAM_ROLES, {
    error: "Select a valid executive role (CEO, CTO, CFO, or CMO)",
  }),
});

export type JoinTeamInput = z.infer<typeof joinTeamSchema>;
export type CreateSelfServiceTeamInput = z.infer<
  typeof createSelfServiceTeamSchema
>;
export type UpdateTeamDomainInput = z.infer<typeof updateTeamDomainSchema>;
