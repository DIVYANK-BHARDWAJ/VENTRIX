import { z } from "zod";

export const roundTwoRubricSchema = z.object({
  teamId: z.string().uuid("Invalid team identifier."),
  prototype: z.coerce
    .number()
    .finite("Prototype score must be a valid number.")
    .min(0, "Prototype score must be between 0 and 10.")
    .max(10, "Prototype score must be between 0 and 10."),
  execution: z.coerce
    .number()
    .finite("Execution score must be a valid number.")
    .min(0, "Execution score must be between 0 and 5.")
    .max(5, "Execution score must be between 0 and 5."),
  business: z.coerce
    .number()
    .finite("Business score must be a valid number.")
    .min(0, "Business score must be between 0 and 5.")
    .max(5, "Business score must be between 0 and 5."),
  finance: z.coerce
    .number()
    .finite("Finance score must be a valid number.")
    .min(0, "Finance score must be between 0 and 5.")
    .max(5, "Finance score must be between 0 and 5."),
  pitch: z.coerce
    .number()
    .finite("Pitch score must be a valid number.")
    .min(0, "Pitch score must be between 0 and 5.")
    .max(5, "Pitch score must be between 0 and 5."),
});

export type RoundTwoRubricInput = z.infer<typeof roundTwoRubricSchema>;
