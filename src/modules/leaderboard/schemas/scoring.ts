import { z } from "zod";

export const submitRoundThreeScoreSchema = z.object({
  teamId: z.string().uuid("Invalid finalist team identifier."),
  pitchScore: z
    .number()
    .min(0, "Pitch score must be between 0 and 20.")
    .max(20, "Pitch score must be between 0 and 20."),
  performanceScore: z
    .number()
    .min(0, "Performance score must be between 0 and 10.")
    .max(10, "Performance score must be between 0 and 10."),
  dossierScore: z
    .number()
    .min(0, "Dossier score must be between 0 and 12.")
    .max(12, "Dossier score must be between 0 and 12."),
});

export const setAssessmentBandSchema = z.object({
  startupId: z.string().uuid("Invalid startup identifier."),
  assessmentBand: z.enum(["EXCEPTIONAL", "STRONG", "MEETS", "WEAK"]),
});

export type SubmitRoundThreeScoreInput = z.infer<
  typeof submitRoundThreeScoreSchema
>;
export type SetAssessmentBandInput = z.infer<typeof setAssessmentBandSchema>;
